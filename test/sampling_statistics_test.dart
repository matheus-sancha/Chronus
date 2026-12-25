import 'package:chronus/src/features/analysis/application/sampling_statistics.dart';
import 'package:flutter_test/flutter_test.dart';

/// These numbers are the deliverable of a Sampling Study, and an engineer will
/// check them against a handbook. So the tests pin actual values rather than
/// asserting vague properties.
void main() {
  group('operation statistics', () {
    test('mean, min, max and range over the measured passes', () {
      final s = statisticsFor([10000, 12000, 11000, 13000])!;
      expect(s.count, 4);
      expect(s.mean, 11500);
      expect(s.min, 10000);
      expect(s.max, 13000);
      expect(s.range, 3000);
    });

    test('standard deviation divides by n-1, not n', () {
      // 2, 4, 4, 4, 5, 5, 7, 9 has population sd 2 and sample sd 2.13809…
      // These passes are a sample of an ongoing process, never all of it.
      final s = statisticsFor([2, 4, 4, 4, 5, 5, 7, 9])!;
      expect(s.mean, 5);
      expect(s.standardDeviation, closeTo(2.13809, 0.00001));
    });

    test('one pass has no deviation, which is not the same as zero', () {
      final s = statisticsFor([12000])!;
      expect(s.count, 1);
      expect(s.mean, 12000);
      expect(s.range, 0);
      // Null, not 0: with one measurement spread is undefined, and reporting 0
      // would claim perfect consistency from a single observation.
      expect(s.standardDeviation, isNull);
      expect(s.coefficientOfVariation, isNull);
    });

    test('identical passes really do have zero deviation', () {
      final s = statisticsFor([9000, 9000, 9000])!;
      expect(s.standardDeviation, 0);
      expect(s.coefficientOfVariation, 0);
    });

    test('coefficient of variation is spread relative to the mean', () {
      final s = statisticsFor([9000, 11000])!;
      // sd = 1414.21…, mean = 10000
      expect(s.coefficientOfVariation, closeTo(0.14142, 0.00001));
    });

    test('an operation never timed has no statistics at all', () {
      // Distinct from an operation measured as zero.
      expect(statisticsFor(const []), isNull);
    });
  });

  group("Student's t table", () {
    test('matches the printed two-sided values', () {
      // The rows an analyst is most likely to look up.
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 1), 12.706);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 5), 2.571);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 11), 2.201);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 30), 2.042);
      expect(studentT(confidenceLevel: 0.90, degreesOfFreedom: 9), 1.833);
      expect(studentT(confidenceLevel: 0.99, degreesOfFreedom: 4), 4.604);
    });

    test('past the table each tabulated row is used as printed', () {
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 40), 2.021);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 60), 2.000);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 120), 1.980);
      // The normal limit — 1,96 at 95 %, as every textbook has it.
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 5000), 1.960);
    });

    test('between tabulated rows it takes the next lower df, as a reader would',
        () {
      // The lower row has the larger t, so n errs high rather than low — the
      // conservative reading of a printed table.
      const t30 = {90: 1.697, 95: 2.042, 99: 2.750};
      const t40 = {90: 1.684, 95: 2.021, 99: 2.704};
      const t60 = {90: 1.671, 95: 2.000, 99: 2.660};
      const z = {90: 1.645, 95: 1.960, 99: 2.576};
      for (final percent in [90, 95, 99]) {
        double t(int df) =>
            studentT(confidenceLevel: percent / 100, degreesOfFreedom: df);
        expect(t(35), t30[percent], reason: 'df 35 at $percent %');
        expect(t(50), t40[percent], reason: 'df 50 at $percent %');
        expect(t(39), t30[percent], reason: 'df 39 at $percent %');
        expect(t(59), t40[percent], reason: 'df 59 at $percent %');
        expect(t(119), t60[percent], reason: 'df 119 at $percent %');
        expect(t(121), z[percent], reason: 'df 121 at $percent %');
      }
    });

    test('an unsupported confidence snaps to the nearest tabulated one', () {
      // A hand-edited or migrated study cannot produce a lookup with no table.
      expect(nearestConfidencePercent(0.94), 95);
      expect(nearestConfidencePercent(0.91), 90);
      expect(nearestConfidencePercent(0.999), 99);
      expect(studentT(confidenceLevel: 0.94, degreesOfFreedom: 5), 2.571);
    });

    test('degrees of freedom below one are clamped rather than throwing', () {
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: 0), 12.706);
      expect(studentT(confidenceLevel: 0.95, degreesOfFreedom: -3), 12.706);
    });
  });

  group('required passes', () {
    test('a consistent operation is already adequate', () {
      // sd 1414 on a mean of 10 000 is 14 % variation; at ±5 % that needs more.
      final verdict = requiredPasses(
        statistics: statisticsFor([9000, 11000])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      expect(verdict.isAdequate, isFalse);
      expect(verdict.have, 2);
      expect(verdict.required_, greaterThan(2));
    });

    test('the worked case: the smallest n that meets the formula, 5', () {
      // 95 %, ±30 %, readings 10, 12, 8 s: x̄ 10 s, s 2 s, E·x̄ 3 s. By hand:
      // n 4: t(3) 3.182 → (3.182·2/3)² = 4.50, so 5 needed and 4 < 5.
      // n 5: t(4) 2.776 → (2.776·2/3)² = 3.43, so 4 needed and 5 ≥ 4.
      final verdict = requiredPasses(
        statistics: statisticsFor([10000, 12000, 8000])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.30,
      );
      expect(verdict.required_, 5);
      expect(verdict.tValue, 2.776);
      expect(verdict.degreesOfFreedom, 4);
    });

    test('the answer depends on s and x̄, not on how many passes exist', () {
      // Each set has x̄ 10 s and s 2 s exactly. The old iteration started
      // from the pass count and answered 9, 5 and 9.
      const readings = {
        3: [10000, 12000, 8000],
        5: [12000, 8000, 12000, 8000, 10000],
        8: [13000, 7000, 12000, 8000, 11000, 9000, 10000, 10000],
      };
      for (final MapEntry(key: passes, value: times) in readings.entries) {
        final stats = statisticsFor(times)!;
        expect(stats.count, passes);
        expect((stats.mean, stats.standardDeviation), (10000, 2000));
        final verdict = requiredPasses(
          statistics: stats,
          confidenceLevel: 0.95,
          relativePrecision: 0.30,
        );
        expect((verdict.required_, verdict.tValue, verdict.degreesOfFreedom),
            (5, 2.776, 4),
            reason: 'from $passes passes');
      }
    });

    test('the reported n meets the formula with its t, and n − 1 does not', () {
      final stats = statisticsFor([10000, 12000, 11000, 13000, 11500])!;
      final verdict = requiredPasses(
        statistics: stats,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      final n = verdict.required_!;

      // The whole reason t and df are surfaced: an analyst puts them back into
      // n ≥ (t·s/(E·x̄))² and sees this n is enough, while one fewer, with its
      // own t, is not.
      final tolerance = 0.05 * stats.mean;
      double needed(double t) {
        final root = t * stats.standardDeviation! / tolerance;
        return root * root;
      }

      expect(verdict.degreesOfFreedom, n - 1);
      expect(needed(verdict.tValue!), lessThanOrEqualTo(n));
      final tFewer =
          studentT(confidenceLevel: 0.95, degreesOfFreedom: n - 2);
      expect(needed(tFewer), greaterThan(n - 1));
    });

    test('Student\'s t asks for at least as many passes as z would', () {
      final stats = statisticsFor([10000, 12000, 11000, 13000, 11500])!;
      final verdict = requiredPasses(
        statistics: stats,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      // The z answer, for comparison: 1,96 rather than a t of ~2,1-2,3.
      final tolerance = 0.05 * stats.mean;
      final zAnswer = (1.960 * stats.standardDeviation! / tolerance);
      expect(verdict.required_,
          greaterThanOrEqualTo((zAnswer * zAnswer).ceil()));
    });

    test('a perfectly repeatable operation needs one pass, not zero', () {
      final verdict = requiredPasses(
        statistics: statisticsFor([9000, 9000, 9000])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      // The formula would give 0, which reads as "no passes required" instead of
      // "this one is settled".
      expect(verdict.required_, 1);
      expect(verdict.isAdequate, isTrue);
      expect(verdict.tValue, isNotNull);
    });

    test('one pass cannot say how many are needed, and says why', () {
      final verdict = requiredPasses(
        statistics: statisticsFor([12000])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      expect(verdict.unavailable, SampleSizeUnavailable.tooFewPasses);
      expect(verdict.required_, isNull);
      expect(verdict.isAdequate, isFalse);
      expect(verdict.have, 1);
    });

    test('a zero mean is reported as such rather than dividing by it', () {
      final verdict = requiredPasses(
        statistics: statisticsFor([0, 0])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      // sd is 0 here too, but a zero mean has no relative precision to speak of,
      // so that check has to come first.
      expect(verdict.unavailable, SampleSizeUnavailable.zeroMean);
    });

    test('looser precision needs fewer passes, tighter needs more', () {
      final stats = statisticsFor([10000, 12000, 11000, 13000])!;
      int need(double precision) => requiredPasses(
            statistics: stats,
            confidenceLevel: 0.95,
            relativePrecision: precision,
          ).required_!;

      expect(need(0.10), lessThan(need(0.05)));
      expect(need(0.05), lessThan(need(0.02)));
    });

    test('higher confidence needs more passes', () {
      final stats = statisticsFor([10000, 12000, 11000, 13000])!;
      int need(double confidence) => requiredPasses(
            statistics: stats,
            confidenceLevel: confidence,
            relativePrecision: 0.05,
          ).required_!;

      expect(need(0.90), lessThan(need(0.95)));
      expect(need(0.95), lessThan(need(0.99)));
    });

    test('a wildly variable operation is answered past the table', () {
      // Huge spread drives n past df 120, where t is the normal limit: the
      // search has to end there with the formula's own value. By hand, 99 %,
      // ±2 %, readings 1, 90, 5, 120 s: x̄ 54 s, s² = 10 862 000 000 / 3 ms²
      // (s ≈ 60.17 s), E·x̄ 1.08 s. With z 2.576:
      // (2.576·s/1080)² = 6.635776 · 3104.138 = 20 598.37, so 20 599.
      final verdict = requiredPasses(
        statistics: statisticsFor([1000, 90000, 5000, 120000])!,
        confidenceLevel: 0.99,
        relativePrecision: 0.02,
      );
      expect((verdict.required_, verdict.tValue, verdict.degreesOfFreedom),
          (20599, 2.576, 20598));
      expect(verdict.isAdequate, isFalse);
    });

    test('just past the table the answer is 122, never 121', () {
      // 95 %, ±5 %, readings 10, 12.8, 7.2 s: x̄ 10 s, s 2.8 s, E·x̄ 0.5 s, so
      // s/(E·x̄) is 5.6. By hand:
      // n 121: t(120) 1.980 → (1.980·5.6)² = 122.94, so 123 needed and 121 < 123.
      // z 1.960 → (1.960·5.6)² = 120.47, so 121 would do — but 121 passes is
      // df 120, whose t is 1.980, not z. The first n that z applies to is 122.
      final verdict = requiredPasses(
        statistics: statisticsFor([10000, 12800, 7200])!,
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
      );
      expect((verdict.required_, verdict.tValue, verdict.degreesOfFreedom),
          (122, 1.960, 121));
    });
  });
}
