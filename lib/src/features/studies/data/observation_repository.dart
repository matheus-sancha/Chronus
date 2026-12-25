import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/database/database.dart';
import '../../diagnostics/application/diagnostics.dart';

/// One test, with enough about it to draw a row in the test list without a
/// second query per test.
///
/// [timedOperations] out of [totalOperations] is what tells the analyst a test
/// came out short — the operation the shift interrupted, which is exactly the
/// test they will want to look at before excluding it.
class TestSummary {
  const TestSummary({
    required this.observation,
    required this.timedOperations,
    required this.totalOperations,
  });

  final Observation observation;
  final int timedOperations;
  final int totalOperations;

  String get id => observation.id;

  /// What the analyst calls it. `sequenceIndex` is 0-based and never renumbered
  /// (DESIGN.md §11.3), so this can leave gaps — deliberately.
  int get number => observation.sequenceIndex + 1;

  bool get isExcluded => observation.excludedAt != null;

  /// True when nothing was ever measured or typed in this test, which is the
  /// only condition under which it may be deleted rather than excluded.
  bool get isEmpty => timedOperations == 0;

  bool get isComplete =>
      totalOperations > 0 && timedOperations == totalOperations;
}

/// Data access for the tests of a study (DESIGN.md §11.1, §11.3).
///
/// Separate from [TimingRepository] on purpose: that one is the stopwatch and
/// works *inside* one test, this one manages the set of them. Nothing here
/// touches a segment.
class ObservationRepository {
  ObservationRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  /// Every test of a study, in sequence order, each with its completeness.
  ///
  /// A single stream rather than one query per row: the list is rebuilt whenever
  /// any timing changes, and a per-row query would mean N+1 of them on every
  /// keystroke of a run.
  Stream<List<TestSummary>> watchTests(String studyId) {
    final query = _db.select(_db.observations)
      ..where((t) => t.studyId.equals(studyId))
      ..orderBy([(t) => OrderingTerm.asc(t.sequenceIndex)]);

    return query.watch().asyncMap((tests) async {
      final total = await (_db.selectOnly(_db.studyOperations)
            ..addColumns([_db.studyOperations.id.count()])
            ..where(_db.studyOperations.studyId.equals(studyId)))
          .map((r) => r.read(_db.studyOperations.id.count()) ?? 0)
          .getSingle();

      // One sweep over every instance of the study, bucketed in memory — cheaper
      // and simpler than a grouped join, at these row counts.
      final instances = await (_db.select(_db.operationInstances)
            ..where((t) => t.observationId.isIn(tests.map((p) => p.id))))
          .get();
      final segments = await _segmentedInstanceIds(studyId);

      final timedByTest = <String, int>{};
      for (final instance in instances) {
        // "Timed" means it carries a real time — a measured segment or a typed
        // override. An instance can exist with neither: adding a note or a photo
        // to an operation creates one.
        final timed = instance.manualActualMs != null ||
            segments.contains(instance.id);
        if (timed) {
          timedByTest[instance.observationId] =
              (timedByTest[instance.observationId] ?? 0) + 1;
        }
      }

      return [
        for (final test in tests)
          TestSummary(
            observation: test,
            timedOperations: timedByTest[test.id] ?? 0,
            totalOperations: total,
          ),
      ];
    });
  }

  Stream<Observation> watchById(String id) {
    return (_db.select(_db.observations)..where((t) => t.id.equals(id)))
        .watchSingle();
  }

  /// Opens the next test of a study.
  ///
  /// The index comes from the study's own counter, **not from
  /// `MAX(sequenceIndex) + 1`** — that would hand a deleted test's number
  /// straight back to the next one, and numbers are never reused (DESIGN.md
  /// §11.3). Reading and bumping the counter in one transaction is also what
  /// keeps two rapid presses from producing the same index, which the
  /// `{studyId, sequenceIndex}` unique key would reject.
  Future<Observation> addTest(String studyId) async {
    final test = await _db.transaction(() async {
      final study = await (_db.select(_db.studies)
            ..where((t) => t.id.equals(studyId)))
          .getSingle();
      final now = DateTime.now();
      final created = await _db.into(_db.observations).insertReturning(
            ObservationsCompanion.insert(
              id: _uuid.v4(),
              studyId: studyId,
              sequenceIndex: study.nextPassIndex,
              performedAt: now,
              createdAt: now,
            ),
          );
      await (_db.update(_db.studies)..where((t) => t.id.equals(studyId)))
          .write(StudiesCompanion(
              nextPassIndex: Value(study.nextPassIndex + 1)));
      return created;
    });
    Diag.event('test.add', 'test=${test.sequenceIndex + 1}');
    return test;
  }

  /// Takes a test out of the statistics, or puts it back.
  ///
  /// Non-destructive and reversible (DESIGN.md §11.3): the measurements stay, the
  /// test keeps its own report and its rows in the Segments sheet, and only the
  /// aggregate ignores it. [reason] is stored beside the flag because "the line
  /// was starved" is the difference between a discarded test and a suspicious
  /// one — and the analyst reading the report in a month is usually the one who
  /// needs telling.
  Future<void> setExcluded(String id, {required bool excluded, String? reason}) {
    final trimmed = reason?.trim();
    return (_db.update(_db.observations)..where((t) => t.id.equals(id)))
        .write(ObservationsCompanion(
      excludedAt: Value(excluded ? DateTime.now() : null),
      exclusionReason: Value(
          excluded && trimmed != null && trimmed.isNotEmpty ? trimmed : null),
    ));
  }

  /// Deletes a test that never measured anything — one opened by mistake.
  ///
  /// Returns false and does nothing if the test holds any time, or if it is the
  /// study's only test. A test with measurements is **excluded, not deleted**
  /// (§11.3), and the invariant that a study always has at least one test (§11.1)
  /// is what lets everything downstream drop its null branch. The guard lives
  /// here rather than in the UI so neither can be bypassed by a second caller.
  Future<bool> deleteIfEmpty(String id) async {
    return _db.transaction(() async {
      final test = await (_db.select(_db.observations)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (test == null) return false;

      final siblings = await (_db.select(_db.observations)
            ..where((t) => t.studyId.equals(test.studyId)))
          .get();
      if (siblings.length <= 1) return false;

      final segmented = await _segmentedInstanceIds(test.studyId);
      final instances = await (_db.select(_db.operationInstances)
            ..where((t) => t.observationId.equals(id)))
          .get();
      final holdsTime = instances.any((i) =>
          i.manualActualMs != null || segmented.contains(i.id));
      if (holdsTime) return false;

      await (_db.delete(_db.observations)..where((t) => t.id.equals(id))).go();
      Diag.event('test.delete', 'test=${test.sequenceIndex + 1}');
      return true;
    });
  }

  /// Ids of every operation instance in the study that has at least one segment.
  Future<Set<String>> _segmentedInstanceIds(String studyId) async {
    final seg = _db.operationTimeSegments;
    final inst = _db.operationInstances;
    final obs = _db.observations;
    final rows = await (_db.select(seg).join([
      innerJoin(inst, inst.id.equalsExp(seg.operationInstanceId)),
      innerJoin(obs, obs.id.equalsExp(inst.observationId)),
    ])
          ..where(obs.studyId.equals(studyId)))
        .get();
    return rows.map((r) => r.readTable(inst).id).toSet();
  }
}
