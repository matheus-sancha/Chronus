import 'dart:math' as math;

import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../studies/application/timing_model.dart';
import 'sampling_statistics.dart';

/// The aggregate Sampling Study report (DESIGN.md §11.6).
///
/// Deliberately has **no elapsed, no simultaneous, no unattributed and no
/// Gantt**: those measure one run, and summing or averaging them across passes
/// produces figures that describe nothing — §4's `elapsed = covered +
/// unattributed` holds within a pass and nowhere else. A single pass IS a time
/// study, so it keeps its own `TimeStudyReport`, reached from the pass list.
///
/// Pure functions over rows, like `time_study_report.dart` and
/// `sampling_statistics.dart`: the numbers have to be identical on screen, in
/// the PDF and in the spreadsheet, which means exactly one place computes them.

/// The timing of one pass, as the report consumes it.
class PassTiming {
  const PassTiming({required this.observation, required this.timingByOperation});

  final Observation observation;
  final Map<String, OperationTiming> timingByOperation;

  bool get isExcluded => observation.excludedAt != null;
  int get number => observation.sequenceIndex + 1;
}

/// Why a reading is not in the statistics.
enum ExcludedBy {
  /// This single reading was excluded (§11.3).
  reading,

  /// The whole pass was, so every reading in it is out.
  pass,
}

/// One operation's time in one pass — the cell of the readings matrix.
class Reading {
  const Reading({
    required this.passNumber,
    required this.observationId,
    required this.ms,
    required this.isManual,
    required this.excludedBy,
    required this.reason,
  });

  final int passNumber;
  final String observationId;

  /// Null when the operation was not timed in this pass at all — a hole, which
  /// §11.2 allows: an operation added at pass 4 simply has fewer readings.
  final int? ms;

  /// Typed rather than measured. Counts toward the statistics and is marked,
  /// exactly as §4 hatches unmeasured Gantt blocks (§11.4).
  final bool isManual;

  final ExcludedBy? excludedBy;

  /// Why it was excluded, when someone said.
  final String? reason;

  bool get isExcluded => excludedBy != null;

  /// Present, and counting toward the mean.
  bool get isIncluded => ms != null && excludedBy == null;
}

/// One operation across every pass.
class SamplingReportRow {
  SamplingReportRow({
    required this.operation,
    required this.subtype,
    required this.readings,
    required this.statistics,
    required this.sampleSize,
  });

  final StudyOperation operation;
  final OperationSubtype? subtype;

  /// One per pass, in pass order — including the passes that did not time this
  /// operation, so the matrix is rectangular and a hole is visible as a hole.
  final List<Reading> readings;

  /// Over the **included** readings only. Null when none are.
  final OperationStatistics? statistics;

  /// Null when there are no statistics to judge.
  final SampleSizeVerdict? sampleSize;

  int? get referenceStandardMs => operation.referenceStandardMs;

  int get includedCount => readings.where((r) => r.isIncluded).length;
  int get excludedCount => readings.where((r) => r.isExcluded).length;
  int get manualCount =>
      readings.where((r) => r.isIncluded && r.isManual).length;

  /// True when no pass ever produced a time for this operation. Reported as
  /// coverage rather than as a failure — incomplete and inadequate are
  /// different problems (§11.5).
  bool get isNeverTimed => readings.every((r) => r.ms == null);

  /// Reference standard ÷ mean. Null when either is missing or zero.
  double? get efficiency {
    final mean = statistics?.mean;
    final reference = referenceStandardMs;
    if (mean == null || mean <= 0 || reference == null) return null;
    return reference / mean;
  }

  /// Kept out of the study-level verdict (§11.2): an interruption timed once
  /// would otherwise pin the study at "not adequate" forever, for a row that is
  /// not part of the standard sequence.
  bool get countsTowardVerdict => !operation.isUnplanned && !isNeverTimed;
}

/// The study-level answer to "is this study done?".
enum AdequacyState {
  /// Every included operation has, in its own readings, the n its variability
  /// calls for.
  adequate,

  /// At least one is short of its own n, and [SamplingAdequacy.governing] is
  /// the one furthest short.
  notAdequate,

  /// An included operation has fewer than two readings, so there is no spread
  /// to extrapolate from and no number to be short of yet.
  notDeterminable,

  /// Nothing has been timed at all.
  nothingTimed,
}

/// Whether the study has enough passes, and which operation decides.
///
/// **The worst included operation governs** (§11.5). Each operation is judged
/// by its **own** included readings, not by the passes taken: a hole or an
/// excluded reading is a smaller n (§11.2, §11.3), so an operation added at
/// pass 5 of 8 can be short while the pass count looks ample. Passes are taken
/// through the whole sequence — you cannot add passes for one operation alone —
/// so the operation furthest short is the binding one, and naming it turns a
/// grade into an instruction.
class SamplingAdequacy {
  const SamplingAdequacy({
    required this.state,
    required this.governing,
    required this.passesTaken,
    required this.passesRequired,
    required this.shortfall,
    required this.neverTimed,
  });

  final AdequacyState state;

  /// The operation whose requirement is the binding one, named so the analyst
  /// knows what to go and re-time.
  final SamplingReportRow? governing;

  /// Passes that count — excluded ones are not among them. Context, not the
  /// verdict's yardstick: an operation's n can be smaller than this.
  final int passesTaken;

  /// What the governing operation asks for. Null unless [state] is
  /// [AdequacyState.adequate] or [AdequacyState.notAdequate].
  final int? passesRequired;

  /// Passes still needed for the governing operation: its required n minus its
  /// own included readings. Zero unless [state] is [AdequacyState.notAdequate].
  final int shortfall;

  /// Operations no pass ever timed. Coverage, not failure.
  final List<StudyOperation> neverTimed;

  bool get isAdequate => state == AdequacyState.adequate;
}

/// The analyst's target number of passes, beside the passes taken
/// (DESIGN.md §11.12).
///
/// A plan, never a verdict: reaching it says nothing about whether the study
/// is adequate. That stays [SamplingAdequacy]'s answer, shown beside it.
class PassTarget {
  const PassTarget({required this.passes, required this.taken});

  /// How many passes the analyst set out to take.
  final int passes;

  /// Included passes — the same count as [SamplingAdequacy.passesTaken], so
  /// "3 of 5" and "3 passes taken" can never disagree.
  final int taken;

  bool get isReached => taken >= passes;
}

/// The assembled Sampling Study report.
class SamplingReport {
  SamplingReport({
    required this.rows,
    required this.passes,
    required this.adequacy,
    required this.confidenceLevel,
    required this.relativePrecision,
    required this.target,
    required this.meanWorkContentMs,
    required this.workContentByCategory,
    required this.wastePareto,
    required this.efficiency,
  });

  final List<SamplingReportRow> rows;

  /// Every pass, in order — the columns of the readings matrix. Excluded passes
  /// are here too: they are shown struck out rather than dropped, so the reader
  /// can see that a pass was taken and what happened to it.
  final List<PassTiming> passes;

  final SamplingAdequacy adequacy;
  final double confidenceLevel;
  final double relativePrecision;

  /// Null when the study has no target, and then nothing else here changes.
  final PassTarget? target;

  /// The target has been reached, the study is still not adequate, and the
  /// target itself is below what the governing operation calls for (§11.12).
  ///
  /// Only then: a study can also be short through a hole or an excluded
  /// reading (§11.5) with a target that would have been enough, and saying the
  /// target is too low there would send the analyst the wrong way.
  bool get targetIsBelowNeed {
    final t = target;
    return t != null &&
        t.isReached &&
        adequacy.state == AdequacyState.notAdequate &&
        adequacy.passesRequired! > t.passes;
  }

  /// Σ of the per-operation means — the work content of a representative pass.
  /// Not an elapsed time, and deliberately not called one.
  final double meanWorkContentMs;

  final Map<OperationCategory, double> workContentByCategory;
  final List<SamplingWasteParetoBar> wastePareto;

  /// Σ reference ÷ Σ mean, over operations having both (§3.6).
  final double? efficiency;

  int get includedPassCount => passes.where((p) => !p.isExcluded).length;
  int get excludedPassCount => passes.where((p) => p.isExcluded).length;

  /// Total readings left out, at either grain — the report always states this
  /// beside the statistics rather than quietly shrinking n (§11.3).
  int get excludedReadingCount =>
      rows.fold(0, (sum, row) => sum + row.excludedCount);

  int get manualReadingCount =>
      rows.fold(0, (sum, row) => sum + row.manualCount);
}

/// One ranked bar of the waste Pareto, on mean times.
class SamplingWasteParetoBar {
  const SamplingWasteParetoBar({required this.subtype, required this.ms});
  final OperationSubtype? subtype; // null = unproductive with no subtype
  final double ms;
}

SamplingReport buildSamplingReport({
  required List<StudyOperation> operations,
  required List<PassTiming> passes,
  required Map<String, OperationSubtype> subtypeById,
  required double confidenceLevel,
  required double relativePrecision,
  int? targetPasses,
  int? nowMs,
}) {
  final ordered = [...operations]
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  final orderedPasses = [...passes]
    ..sort((a, b) => a.observation.sequenceIndex
        .compareTo(b.observation.sequenceIndex));
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

  final rows = <SamplingReportRow>[];
  final workByCategory = <OperationCategory, double>{};
  final wasteBySubtype = <String?, double>{};
  var meanWorkContent = 0.0;
  var referenceSum = 0.0;
  var meanSumWithReference = 0.0;

  for (final op in ordered) {
    final readings = <Reading>[];
    for (final pass in orderedPasses) {
      final timing = pass.timingByOperation[op.id];
      final instance = timing?.instance;
      final ms = timing?.actualMs(now);
      readings.add(Reading(
        passNumber: pass.number,
        observationId: pass.observation.id,
        ms: ms,
        isManual: instance?.manualActualMs != null,
        // A reading in an excluded pass is out whether or not it was itself
        // flagged; reporting which of the two it was lets the analyst put the
        // pass back and see the reading return.
        excludedBy: ms == null
            ? null
            : instance?.excludedAt != null
                ? ExcludedBy.reading
                : pass.isExcluded
                    ? ExcludedBy.pass
                    : null,
        reason: instance?.excludedAt != null
            ? instance?.exclusionReason
            : pass.isExcluded
                ? pass.observation.exclusionReason
                : null,
      ));
    }

    final included = [
      for (final r in readings)
        if (r.isIncluded) r.ms!,
    ];
    final statistics = statisticsFor(included);
    final sampleSize = statistics == null
        ? null
        : requiredPasses(
            statistics: statistics,
            confidenceLevel: confidenceLevel,
            relativePrecision: relativePrecision,
          );

    final row = SamplingReportRow(
      operation: op,
      subtype: op.subtypeId != null ? subtypeById[op.subtypeId] : null,
      readings: readings,
      statistics: statistics,
      sampleSize: sampleSize,
    );
    rows.add(row);

    // Roll-ups run on the MEAN, so they describe a representative pass rather
    // than the total across however many passes happen to have been taken.
    final mean = statistics?.mean;
    if (mean != null) {
      meanWorkContent += mean;
      workByCategory[op.category] = (workByCategory[op.category] ?? 0) + mean;
      if (op.category == OperationCategory.unproductive) {
        wasteBySubtype[op.subtypeId] = (wasteBySubtype[op.subtypeId] ?? 0) + mean;
      }
      final reference = op.referenceStandardMs;
      if (reference != null) {
        referenceSum += reference;
        meanSumWithReference += mean;
      }
    }
  }

  final pareto = wasteBySubtype.entries
      .map((e) =>
          SamplingWasteParetoBar(subtype: subtypeById[e.key], ms: e.value))
      .toList()
    ..sort((a, b) => b.ms.compareTo(a.ms));

  final adequacy = _adequacy(rows, orderedPasses);
  return SamplingReport(
    rows: rows,
    passes: orderedPasses,
    adequacy: adequacy,
    confidenceLevel: confidenceLevel,
    relativePrecision: relativePrecision,
    target: targetPasses == null
        ? null
        : PassTarget(passes: targetPasses, taken: adequacy.passesTaken),
    meanWorkContentMs: meanWorkContent,
    workContentByCategory: workByCategory,
    wastePareto: pareto,
    efficiency:
        meanSumWithReference > 0 ? referenceSum / meanSumWithReference : null,
  );
}

SamplingAdequacy _adequacy(
    List<SamplingReportRow> rows, List<PassTiming> passes) {
  final neverTimed = [
    for (final row in rows)
      if (row.isNeverTimed) row.operation,
  ];
  final judged = rows.where((r) => r.countsTowardVerdict).toList();
  final passesTaken = passes.where((p) => !p.isExcluded).length;

  if (judged.isEmpty) {
    return SamplingAdequacy(
      state: AdequacyState.nothingTimed,
      governing: null,
      passesTaken: passesTaken,
      passesRequired: null,
      shortfall: 0,
      neverTimed: neverTimed,
    );
  }

  // A single included operation with fewer than two readings makes the whole
  // study not-yet-determinable rather than inadequate: there is no spread to
  // extrapolate from, so there is no number it could be short of.
  final undecidable = judged.where((r) => r.sampleSize?.required_ == null);
  if (undecidable.isNotEmpty) {
    return SamplingAdequacy(
      state: AdequacyState.notDeterminable,
      governing: undecidable.first,
      passesTaken: passesTaken,
      passesRequired: null,
      shortfall: 0,
      neverTimed: neverTimed,
    );
  }

  // Each operation against its OWN n (§11.5): a hole or an excluded reading
  // leaves it fewer readings than there are passes (§11.2).
  int shortOf(SamplingReportRow r) =>
      math.max(0, r.sampleSize!.required_! - r.includedCount);

  // The worst one binds: the one furthest short, or — when none is short — the
  // one asking for most, which is the "needed" figure the verdict states.
  // `reduce` rather than a sort so the FIRST operation in sequence order wins a
  // tie — the earlier row is the one an analyst scanning the table finds first,
  // and either answer is equally correct.
  final short = judged.where((r) => shortOf(r) > 0).toList();
  final governing = short.isNotEmpty
      ? short.reduce((a, b) => shortOf(b) > shortOf(a) ? b : a)
      : judged.reduce((a, b) =>
          b.sampleSize!.required_! > a.sampleSize!.required_! ? b : a);

  return SamplingAdequacy(
    state: short.isEmpty ? AdequacyState.adequate : AdequacyState.notAdequate,
    governing: governing,
    passesTaken: passesTaken,
    passesRequired: governing.sampleSize!.required_!,
    shortfall: shortOf(governing),
    neverTimed: neverTimed,
  );
}
