import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/application/sampling_report.dart';
import 'package:chronus/src/features/studies/application/timing_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The aggregate Sampling Study report. Every §11 decision that produces a
/// number is pinned here, because these are the figures a report hands to
/// someone who did not run the study.
void main() {
  StudyOperation op(
    String id,
    double order, {
    int? reference,
    bool unplanned = false,
    OperationCategory category = OperationCategory.productive,
    String? subtypeId,
  }) =>
      StudyOperation(
        id: id,
        studyId: 'study-1',
        orderIndex: order,
        name: 'Op $id',
        category: category,
        subtypeId: subtypeId,
        referenceStandardMs: reference,
        isUnplanned: unplanned,
        createdAt: DateTime(2026, 7, 27),
      );

  Observation observation(int index, {DateTime? excludedAt, String? reason}) =>
      Observation(
        id: 'obs-$index',
        studyId: 'study-1',
        sequenceIndex: index,
        performedAt: DateTime(2026, 7, 27),
        excludedAt: excludedAt,
        exclusionReason: reason,
        createdAt: DateTime(2026, 7, 27),
      );

  /// An operation's timing in one pass, expressed as a finished measurement.
  OperationTiming timed(
    int ms, {
    bool manual = false,
    DateTime? excludedAt,
    String? reason,
  }) =>
      OperationTiming(
        instance: OperationInstance(
          id: 'i',
          observationId: 'o',
          studyOperationId: 's',
          manualActualMs: manual ? ms : null,
          completedAt: DateTime(2026, 7, 27),
          excludedAt: excludedAt,
          exclusionReason: reason,
          createdAt: DateTime(2026, 7, 27),
        ),
        segments: manual
            ? const []
            : [
                OperationTimeSegment(
                  id: 'g',
                  operationInstanceId: 'i',
                  startAtMs: 0,
                  endAtMs: ms,
                  createdAt: DateTime(2026, 7, 27),
                ),
              ],
      );

  /// Builds a report over one operation measured once per pass.
  SamplingReport reportOf(
    List<OperationTiming?> perPass, {
    int? reference,
    double precision = 0.05,
    List<Observation>? observations,
    int? target,
  }) {
    final passes = [
      for (var i = 0; i < perPass.length; i++)
        PassTiming(
          observation: observations?[i] ?? observation(i),
          timingByOperation: perPass[i] == null ? {} : {'a': perPass[i]!},
        ),
    ];
    return buildSamplingReport(
      operations: [op('a', 1, reference: reference)],
      passes: passes,
      subtypeById: const {},
      confidenceLevel: 0.95,
      relativePrecision: precision,
      targetPasses: target,
      nowMs: 0,
    );
  }

  group('readings matrix', () {
    test('is rectangular — a pass that never timed an operation is a hole', () {
      // §11.2: an operation added at pass 3 has fewer readings, and the hole has
      // to be visible as a hole rather than shift the other readings along.
      final report = reportOf([timed(1000), null, timed(1200)]);
      final row = report.rows.single;

      expect(row.readings, hasLength(3));
      expect(row.readings.map((r) => r.ms), [1000, null, 1200]);
      expect(row.readings.map((r) => r.passNumber), [1, 2, 3]);
      expect(row.includedCount, 2);
      expect(row.statistics!.count, 2);
    });

    test('an operation no pass ever timed is coverage, not a zero', () {
      final report = reportOf([null, null]);
      final row = report.rows.single;

      expect(row.isNeverTimed, isTrue);
      expect(row.statistics, isNull); // not zeroes
      expect(row.sampleSize, isNull);
      expect(report.adequacy.neverTimed.map((o) => o.id), ['a']);
      // It cannot make the study inadequate — it makes it incomplete.
      expect(row.countsTowardVerdict, isFalse);
    });
  });

  group('exclusion', () {
    test('an excluded reading leaves the statistics but keeps its place', () {
      // §11.3: non-destructive. The reading is still in the matrix, still
      // reported, and only out of the mean.
      final report = reportOf([
        timed(1000),
        timed(9000, excludedAt: DateTime(2026, 7, 27), reason: 'wire feed jam'),
        timed(1100),
        timed(1050),
      ]);
      final row = report.rows.single;

      expect(row.readings, hasLength(4)); // still four
      expect(row.readings[1].isExcluded, isTrue);
      expect(row.readings[1].excludedBy, ExcludedBy.reading);
      expect(row.readings[1].reason, 'wire feed jam');
      expect(row.readings[1].ms, 9000); // the value is not erased

      expect(row.includedCount, 3);
      expect(row.excludedCount, 1);
      expect(row.statistics!.count, 3);
      expect(row.statistics!.mean, closeTo(1050, 0.001)); // 9000 is not in it
      expect(report.excludedReadingCount, 1);
    });

    test('excluding a pass excludes its readings, and says which it was', () {
      final report = reportOf(
        [timed(1000), timed(5000), timed(1100)],
        observations: [
          observation(0),
          observation(1,
              excludedAt: DateTime(2026, 7, 27), reason: 'line starved'),
          observation(2),
        ],
      );
      final row = report.rows.single;

      expect(row.readings[1].isExcluded, isTrue);
      // Which grain excluded it, so putting the pass back visibly returns the
      // reading rather than leaving the analyst wondering.
      expect(row.readings[1].excludedBy, ExcludedBy.pass);
      expect(row.readings[1].reason, 'line starved');
      expect(row.statistics!.count, 2);
      expect(report.excludedPassCount, 1);
      expect(report.includedPassCount, 2);
    });

    test('an excluded pass does not count toward the passes taken', () {
      final report = reportOf(
        [timed(1000), timed(1000), timed(1000)],
        observations: [
          observation(0),
          observation(1, excludedAt: DateTime(2026, 7, 27)),
          observation(2),
        ],
      );
      expect(report.adequacy.passesTaken, 2);
    });
  });

  group('manual overrides', () {
    test('count toward the statistics and are marked', () {
      // §11.4: they ARE the reported time, so excluding them would give a
      // transcribed paper study no statistics at all. Marked, as §4 hatches
      // unmeasured Gantt blocks.
      final report = reportOf([
        timed(1000),
        timed(1200, manual: true),
        timed(1100),
      ]);
      final row = report.rows.single;

      expect(row.statistics!.count, 3); // all three
      expect(row.statistics!.mean, closeTo(1100, 0.001));
      expect(row.readings[1].isManual, isTrue);
      expect(row.readings[0].isManual, isFalse);
      expect(row.manualCount, 1);
      expect(report.manualReadingCount, 1);
    });

    test('a fully transcribed paper study still has statistics', () {
      final report = reportOf([
        timed(1000, manual: true),
        timed(1200, manual: true),
        timed(1100, manual: true),
      ]);
      expect(report.rows.single.statistics!.count, 3);
      expect(report.manualReadingCount, 3);
    });
  });

  group('adequacy', () {
    test('the worst included operation governs, and is named', () {
      // Steady op needs few passes; erratic op needs many. The study is judged
      // by the erratic one, because passes are taken through the sequence.
      final passes = [
        for (var i = 0; i < 5; i++)
          PassTiming(
            observation: observation(i),
            timingByOperation: {
              'steady': timed(1000 + i), // almost no spread
              'erratic': timed(1000 + i * 400), // wide
            },
          ),
      ];
      final report = buildSamplingReport(
        operations: [op('steady', 1), op('erratic', 2)],
        passes: passes,
        subtypeById: const {},
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
        nowMs: 0,
      );

      expect(report.adequacy.governing!.operation.id, 'erratic');
      expect(report.adequacy.state, AdequacyState.notAdequate);
      expect(report.adequacy.passesTaken, 5);
      expect(report.adequacy.passesRequired, greaterThan(5));
      expect(report.adequacy.shortfall,
          report.adequacy.passesRequired! - 5);
    });

    test('an unplanned operation is kept out of the verdict', () {
      // §11.2: an interruption timed once would otherwise pin the study at
      // "not adequate" forever, for a row that is not part of the sequence.
      final passes = [
        for (var i = 0; i < 5; i++)
          PassTiming(
            observation: observation(i),
            timingByOperation: {
              'planned': timed(1000 + i),
              // Timed in one pass only, and wildly different — exactly what
              // would govern if it counted.
              if (i == 2) 'interruption': timed(90000),
            },
          ),
      ];
      final report = buildSamplingReport(
        operations: [op('planned', 1), op('interruption', 1.5, unplanned: true)],
        passes: passes,
        subtypeById: const {},
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
        nowMs: 0,
      );

      expect(report.adequacy.governing!.operation.id, 'planned');
      expect(report.adequacy.state, AdequacyState.adequate);
      // Still reported, just not judged.
      final unplannedRow =
          report.rows.firstWhere((r) => r.operation.id == 'interruption');
      expect(unplannedRow.statistics!.count, 1);
      expect(unplannedRow.countsTowardVerdict, isFalse);
    });

    test('one reading makes the study not determinable, not inadequate', () {
      // There is no spread to extrapolate from, so there is no number the
      // study could be short OF — a different thing from being short (§11.5).
      final report = reportOf([timed(1000)]);
      expect(report.adequacy.state, AdequacyState.notDeterminable);
      expect(report.adequacy.passesRequired, isNull);
      expect(report.adequacy.shortfall, 0);
    });

    test('a perfectly repeatable operation is adequate at one pass', () {
      final report = reportOf([timed(1000), timed(1000), timed(1000)]);
      expect(report.adequacy.state, AdequacyState.adequate);
      expect(report.adequacy.passesRequired, 1);
    });

    test('tighter precision asks for more passes', () {
      final readings = [timed(1000), timed(1100), timed(1050), timed(1080)];
      final loose = reportOf(readings, precision: 0.10);
      final tight = reportOf(readings, precision: 0.01);
      expect(tight.adequacy.passesRequired!,
          greaterThan(loose.adequacy.passesRequired!));
    });

    group('each operation is judged by its own n', () {
      // §11.2: a hole is a smaller n. Comparing an operation's requirement
      // with the number of passes instead of with its own readings would call
      // a study adequate while that operation's own row says it is not.

      /// Builds a two-operation study at ±10 %: A timed in every pass with a
      /// perfectly steady 10 s, and B timed in the passes [bReadings] covers.
      SamplingReport holeStudy(int passCount, Map<int, int> bReadings) {
        return buildSamplingReport(
          operations: [op('A', 1), op('B', 2)],
          passes: [
            for (var i = 0; i < passCount; i++)
              PassTiming(
                observation: observation(i),
                timingByOperation: {
                  'A': timed(10000),
                  if (bReadings[i] != null) 'B': timed(bReadings[i]!),
                },
              ),
          ],
          subtypeById: const {},
          confidenceLevel: 0.95,
          relativePrecision: 0.10,
          nowMs: 0,
        );
      }

      test('an operation timed in half the passes makes the study short', () {
        // 8 passes; B timed in passes 1 to 4 only. B needs 6 and has 4, so it
        // is 2 short — even though 8 passes were taken. By hand, E = 1 s and
        // s 0.816 s, the smallest n with n ≥ ⌈(t(n − 1)·0.816)²⌉:
        // n 5: t(4) 2.776 → 5.13, so 6 needed and 5 < 6;
        // n 6: t(5) 2.571 → 4.40, so 5 needed and 6 ≥ 5.
        final report = holeStudy(8, {0: 10000, 1: 11000, 2: 9000, 3: 10000});
        final b = report.rows.firstWhere((r) => r.operation.id == 'B');
        expect(b.includedCount, 4);
        expect(b.sampleSize!.required_, 6);

        expect(report.adequacy.state, AdequacyState.notAdequate);
        expect(report.adequacy.governing!.operation.id, 'B');
        expect(report.adequacy.passesTaken, 8);
        expect(report.adequacy.passesRequired, 6);
        expect(report.adequacy.shortfall, 2);
      });

      test('an excluded reading shortens that operation alone', () {
        // B timed in all 8, but 4 of its readings are struck out: the same
        // n = 4 as a hole, by the other road §11.3 gives.
        final report = buildSamplingReport(
          operations: [op('A', 1), op('B', 2)],
          passes: [
            for (var i = 0; i < 8; i++)
              PassTiming(
                observation: observation(i),
                timingByOperation: {
                  'A': timed(10000),
                  'B': i < 4
                      ? timed(const [10000, 11000, 9000, 10000][i])
                      : timed(30000, excludedAt: DateTime(2026, 7, 27)),
                },
              ),
          ],
          subtypeById: const {},
          confidenceLevel: 0.95,
          relativePrecision: 0.10,
          nowMs: 0,
        );
        expect(report.adequacy.state, AdequacyState.notAdequate);
        expect(report.adequacy.governing!.operation.id, 'B');
        expect(report.adequacy.shortfall, 2);
      });

      test('every operation at or above its own n is adequate', () {
        // B timed in 6 of 8 passes: 10, 11, 9, 10, 11, 9 s, s 0.894 s. It
        // needs 6 and has 6 — the boundary, which counts as enough. By hand:
        // n 5: t(4) 2.776 → 6.16, so 7 needed; n 6: t(5) 2.571 → 5.28, so 6.
        // A is steady and needs 1.
        final report = holeStudy(8, {
          0: 10000,
          1: 11000,
          2: 9000,
          3: 10000,
          4: 11000,
          5: 9000,
        });
        final b = report.rows.firstWhere((r) => r.operation.id == 'B');
        expect((b.sampleSize!.required_, b.includedCount), (6, 6));
        expect(report.adequacy.state, AdequacyState.adequate);
        expect(report.adequacy.shortfall, 0);
      });

      test('on a tied shortfall the earlier operation in sequence governs', () {
        // Same readings, so the same n and the same shortfall: listed late
        // first, to show the sequence decides and not the input order.
        const b = [10000, 11000, 9000, 10000];
        final report = buildSamplingReport(
          operations: [op('late', 3), op('early', 2)],
          passes: [
            for (var i = 0; i < 8; i++)
              PassTiming(
                observation: observation(i),
                timingByOperation: {
                  if (i < 4) 'early': timed(b[i]),
                  if (i < 4) 'late': timed(b[i]),
                },
              ),
          ],
          subtypeById: const {},
          confidenceLevel: 0.95,
          relativePrecision: 0.10,
          nowMs: 0,
        );
        expect(report.adequacy.state, AdequacyState.notAdequate);
        expect(report.adequacy.governing!.operation.id, 'early');
        expect(report.adequacy.shortfall, 2);
      });

      test('the largest shortfall governs, not the largest requirement', () {
        // X needs 6 and has 6 (short by 0); Y needs 4 and has 3 (short by 1).
        // The old rule named X, the bigger number, and called it adequate.
        //
        // By hand, E = 10 % of a 10 s mean = 1 s, the smallest n with
        // n ≥ ⌈(t(n − 1)·s)²⌉:
        // X: 10, 11, 9, 10, 11, 9 s → s 0.894 s; n 5: t(4) 2.776 → 7 needed;
        //    n 6: t(5) 2.571 → ⌈5.28⌉ = 6, met.
        // Y: 9.485, 10, 10.515 s → s 0.515 s; n 3: t(2) 4.303 → 5 needed;
        //    n 4: t(3) 3.182 → ⌈2.69⌉ = 3, met.
        const x = [10000, 11000, 9000, 10000, 11000, 9000];
        const y = [9485, 10000, 10515];
        final report = buildSamplingReport(
          operations: [op('X', 1), op('Y', 2)],
          passes: [
            for (var i = 0; i < 6; i++)
              PassTiming(
                observation: observation(i),
                timingByOperation: {
                  'X': timed(x[i]),
                  if (i < 3) 'Y': timed(y[i]),
                },
              ),
          ],
          subtypeById: const {},
          confidenceLevel: 0.95,
          relativePrecision: 0.10,
          nowMs: 0,
        );
        final xRow = report.rows.firstWhere((r) => r.operation.id == 'X');
        final yRow = report.rows.firstWhere((r) => r.operation.id == 'Y');
        expect((xRow.sampleSize!.required_, xRow.includedCount), (6, 6));
        expect((yRow.sampleSize!.required_, yRow.includedCount), (4, 3));

        expect(report.adequacy.state, AdequacyState.notAdequate);
        expect(report.adequacy.governing!.operation.id, 'Y');
        expect(report.adequacy.passesRequired, 4);
        expect(report.adequacy.shortfall, 1);
      });
    });

    test('a study with nothing timed says so rather than dividing by zero', () {
      final report = reportOf([null, null]);
      expect(report.adequacy.state, AdequacyState.nothingTimed);
      expect(report.adequacy.governing, isNull);
    });
  });

  group('roll-ups run on means', () {
    test('work content is a representative pass, not a total across passes', () {
      // Three passes of ~1000 ms is 1000 ms of work content, not 3000.
      final report = reportOf([timed(1000), timed(1100), timed(900)]);
      expect(report.meanWorkContentMs, closeTo(1000, 0.001));
      expect(
        report.workContentByCategory[OperationCategory.productive],
        closeTo(1000, 0.001),
      );
    });

    test('efficiency compares the reference against the mean', () {
      final report = reportOf([timed(1000), timed(1200)], reference: 1100);
      // mean 1100, reference 1100 → exactly met.
      expect(report.efficiency, closeTo(1.0, 0.001));
      expect(report.rows.single.efficiency, closeTo(1.0, 0.001));
    });

    test('waste is ranked by mean time, heaviest first', () {
      final subtypes = {
        'waiting': OperationSubtype(
          id: 'waiting',
          category: OperationCategory.unproductive,
          name: 'Waiting',
          isBuiltIn: true,
          createdAt: DateTime(2026, 7, 27),
        ),
        'motion': OperationSubtype(
          id: 'motion',
          category: OperationCategory.unproductive,
          name: 'Motion',
          isBuiltIn: true,
          createdAt: DateTime(2026, 7, 27),
        ),
      };
      final passes = [
        for (var i = 0; i < 2; i++)
          PassTiming(
            observation: observation(i),
            timingByOperation: {'w': timed(400), 'm': timed(900)},
          ),
      ];
      final report = buildSamplingReport(
        operations: [
          op('w', 1,
              category: OperationCategory.unproductive, subtypeId: 'waiting'),
          op('m', 2,
              category: OperationCategory.unproductive, subtypeId: 'motion'),
        ],
        passes: passes,
        subtypeById: subtypes,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
        nowMs: 0,
      );

      expect(report.wastePareto.map((b) => b.subtype?.name), ['Motion', 'Waiting']);
      expect(report.wastePareto.first.ms, closeTo(900, 0.001));
    });
  });

  // §11.12: a target the analyst sets, shown beside the verdict rather than
  // replacing it — so reaching it never by itself makes a study adequate.
  group('target number of passes', () {
    test('no target is no target: nothing about the report changes', () {
      final report = reportOf([timed(10000), timed(10000)]);
      expect(report.target, isNull);
      expect(report.targetIsBelowNeed, isFalse);
    });

    test('counts included passes only: 3 of 5', () {
      // Four passes, one excluded: three count toward the target, as they do
      // toward "passes taken".
      final report = reportOf(
        [timed(10000), timed(10100), timed(9900), timed(30000)],
        observations: [
          observation(0),
          observation(1),
          observation(2),
          observation(3, excludedAt: DateTime(2026, 7, 27)),
        ],
        target: 5,
      );
      expect(report.target!.passes, 5);
      expect(report.target!.taken, 3);
      expect(report.target!.isReached, isFalse);
      expect(report.targetIsBelowNeed, isFalse);
    });

    test('reached and not adequate: both stand, and the target is too low', () {
      // Mean 10 s, s 3.16 s at ±5 %: far more than five passes are needed.
      final report = reportOf(
        [timed(10000), timed(14000), timed(6000), timed(12000), timed(8000)],
        target: 5,
      );
      expect(report.target!.taken, 5);
      expect(report.target!.isReached, isTrue);
      // Reaching the target does not touch the verdict.
      expect(report.adequacy.state, AdequacyState.notAdequate);
      expect(report.adequacy.governing!.operation.id, 'a');
      expect(report.adequacy.passesRequired, greaterThan(5));
      expect(report.targetIsBelowNeed, isTrue);
    });

    test('reached and adequate: the target is not below anything', () {
      final report = reportOf(
        [timed(10000), timed(10000), timed(10000)],
        target: 3,
      );
      expect(report.target!.isReached, isTrue);
      expect(report.adequacy.state, AdequacyState.adequate);
      expect(report.targetIsBelowNeed, isFalse);
    });

    test('short through a hole, not through the target, says nothing of it', () {
      // 8 passes against a target of 6. B was timed in four of them and needs
      // 6 (the hole study in "adequacy" works the 6 out by hand), so the study
      // is short — but 6 passes would be enough had B been timed in each. The
      // target is not what is too low, and the report must not say it is.
      final report = buildSamplingReport(
        operations: [op('A', 1), op('B', 2)],
        passes: [
          for (var i = 0; i < 8; i++)
            PassTiming(
              observation: observation(i),
              timingByOperation: {
                'A': timed(10000),
                if (i < 4) 'B': timed(const [10000, 11000, 9000, 10000][i]),
              },
            ),
        ],
        subtypeById: const {},
        confidenceLevel: 0.95,
        relativePrecision: 0.10,
        targetPasses: 6,
        nowMs: 0,
      );
      expect(report.target!.isReached, isTrue);
      expect(report.adequacy.state, AdequacyState.notAdequate);
      expect(report.adequacy.passesRequired, 6);
      expect(report.targetIsBelowNeed, isFalse);
    });
  });

  test('rows come out in planned-sequence order, whatever order they went in',
      () {
    final report = buildSamplingReport(
      operations: [op('c', 3), op('a', 1), op('b', 2)],
      passes: [
        PassTiming(
          observation: observation(0),
          timingByOperation: {'a': timed(100), 'b': timed(200), 'c': timed(300)},
        ),
      ],
      subtypeById: const {},
      confidenceLevel: 0.95,
      relativePrecision: 0.05,
      nowMs: 0,
    );
    expect(report.rows.map((r) => r.operation.id), ['a', 'b', 'c']);
  });
}
