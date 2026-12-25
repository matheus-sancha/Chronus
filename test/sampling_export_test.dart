import 'dart:convert';
import 'dart:io';

import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/application/sampling_report.dart';
import 'package:chronus/src/features/analysis/application/time_study_report.dart';
import 'package:chronus/src/features/export/application/export_payload.dart';
import 'package:chronus/src/features/export/data/pdf_export.dart';
import 'package:chronus/src/features/export/data/xlsx_export.dart';
import 'package:chronus/src/features/studies/application/timing_model.dart';
import 'package:chronus/src/l10n/generated/app_localizations_en.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _l10n = AppLocalizationsEn();

/// The `excel` package writes a whole double as an `IntCellValue`, so a cast to
/// one or the other is a coin toss on the value. Same helper as `export_test`.
num? _number(Data? cell) => switch (cell?.value) {
      DoubleCellValue(:final value) => value,
      IntCellValue(:final value) => value,
      _ => null,
    };

/// The Sampling Study artifacts (DESIGN.md §11.7).
///
/// The load-bearing test is the last one: filter `Observations` to the included
/// rows, average them, and you must land on the mean the app reports. That is
/// §5's "recompute it downstream" guarantee, extended from the reported overlap
/// to the reported mean.
void main() {
  setUpAll(() => initializeDateFormatting('en'));

  StudyOperation op(String id, double order, {int? reference}) =>
      StudyOperation(
        id: id,
        studyId: 's',
        orderIndex: order,
        name: 'Op $id',
        category: OperationCategory.productive,
        referenceStandardMs: reference,
        isUnplanned: false,
        createdAt: DateTime(2026),
      );

  Observation obs(int index, {DateTime? excludedAt, String? reason}) =>
      Observation(
        id: 'obs-$index',
        studyId: 's',
        sequenceIndex: index,
        performedAt: DateTime(2026, 7, 27, 8, index),
        excludedAt: excludedAt,
        exclusionReason: reason,
        createdAt: DateTime(2026),
      );

  /// One measured reading, as a finished operation with a real segment.
  OperationTiming reading(
    String opId,
    int startMs,
    int ms, {
    bool manual = false,
    DateTime? excludedAt,
    String? reason,
  }) =>
      OperationTiming(
        instance: OperationInstance(
          id: 'i-$opId-$startMs',
          observationId: 'o',
          studyOperationId: opId,
          manualActualMs: manual ? ms : null,
          completedAt: DateTime(2026),
          excludedAt: excludedAt,
          exclusionReason: reason,
          createdAt: DateTime(2026),
        ),
        segments: manual
            ? const []
            : [
                OperationTimeSegment(
                  id: 'g-$opId-$startMs',
                  operationInstanceId: 'i-$opId-$startMs',
                  startAtMs: startMs,
                  endAtMs: startMs + ms,
                  createdAt: DateTime(2026),
                ),
              ],
      );

  Study study({int? targetTests}) => Study(
        id: 's',
        projectId: 'p',
        type: StudyType.samplingStudy,
        name: 'Bracket weld',
        performedAt: DateTime(2026, 7, 27, 8),
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
        nextPassIndex: 4,
        targetPasses: targetTests,
        analyst: 'M. Sancha',
        machineWorkstation: 'CNC-2',
        notes: 'Repeat study.',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  /// Three tests of one operation: 10 s, 12 s (excluded), 11 s.
  /// Included mean is therefore 10.5 s, not 11.
  SamplingExportPayload payload({int? target}) {
    final operations = [op('P', 1, reference: 9000)];
    final tests = <({Observation observation, OperationTiming timing})>[
      (observation: obs(0), timing: reading('P', 0, 10000)),
      (
        observation: obs(1),
        timing: reading('P', 100000, 12000,
            excludedAt: DateTime(2026), reason: 'wire feed jam')
      ),
      (observation: obs(2), timing: reading('P', 200000, 11000, manual: true)),
    ];

    final report = buildSamplingReport(
      operations: operations,
      tests: [
        for (final p in tests)
          TestTiming(
            observation: p.observation,
            timingByOperation: {'P': p.timing},
          ),
      ],
      subtypeById: const {},
      confidenceLevel: 0.95,
      relativePrecision: 0.05,
      targetTests: target,
      nowMs: 0,
    );

    return SamplingExportPayload(
      study: study(targetTests: target),
      report: report,
      tests: [
        for (final p in tests)
          TestExport(
            observation: p.observation,
            report: buildTimeStudyReport(
              operations: operations,
              timing: {'P': p.timing},
              subtypeById: const {},
              segments: p.timing.segments,
            ),
          ),
      ],
      photosByStudyOperationId: const {},
    );
  }

  Excel decode({int? target}) => Excel.decodeBytes(
      buildSamplingXlsx(payload(target: target), _l10n, localeName: 'en'));

  /// Summary as label → value, from its first two columns.
  Map<String, String?> summaryOf(Excel excel) => {
        for (final row in excel['Summary'].rows)
          if (row.isNotEmpty && row.first?.value != null)
            row.first!.value.toString():
                row.length > 1 ? row[1]?.value.toString() : null,
      };

  group('XLSX', () {
    test('ships exactly the four flat sheets', () {
      // Not sheets per test: ten tests would be twenty-two of them, and a
      // formula written against one would need rewriting for the rest (§11.7).
      expect(decode().tables.keys.toSet(),
          {'Summary', 'Statistics', 'Observations', 'Segments'});
    });

    test('Observations is one row per test × operation, with its flags', () {
      final rows = decode()['Observations'].rows;
      expect(rows.length, 4); // header + three readings

      // test | operation | seconds | excluded | manual | reason
      expect(rows[1][0]?.value.toString(), '1');
      expect(_number(rows[1][2]), 10);
      expect(rows[1][3]?.value.toString(), '0');
      expect(rows[1][4]?.value.toString(), '0');

      expect(rows[2][0]?.value.toString(), '2');
      expect(_number(rows[2][2]), 12);
      expect(rows[2][3]?.value.toString(), '1'); // excluded
      expect(rows[2][5]?.value.toString(), 'wire feed jam');

      expect(rows[3][0]?.value.toString(), '3');
      expect(rows[3][4]?.value.toString(), '1'); // manual
    });

    test('the mean can be recomputed from the sheet and matches the report',
        () {
      // §5's guarantee, extended to the mean: filter to Excluded = 0, average,
      // and land on our number. This is the reason the flags ship at all.
      final rows = decode()['Observations'].rows.skip(1);
      final included = [
        for (final row in rows)
          if (row[3]?.value.toString() == '0') _number(row[2])!,
      ];
      final recomputed =
          included.reduce((a, b) => a + b) / included.length;

      final reported = payload().report.rows.single.statistics!.mean / 1000;
      expect(included, hasLength(2)); // the jam is out
      expect(recomputed, closeTo(reported, 1e-9));
      expect(recomputed, closeTo(10.5, 1e-9)); // not 11
    });

    test('Segments carries a Test column and only measured intervals', () {
      final rows = decode()['Segments'].rows;
      // Test 3 was typed, not measured — fabricated time is not a segment (§5),
      // so it contributes no row even though it counts toward the mean.
      expect(rows.length, 3); // header + tests 1 and 2
      expect(rows[1][0]?.value.toString(), '1');
      expect(rows[2][0]?.value.toString(), '2');
      expect(rows[1][1]?.value.toString(), 'Op P');
      expect(_number(rows[1][5]), 10);
    });

    test('the test number column is headed "Tests"', () {
      // The concept was "pass" until issue #18; the sheet names stay as they
      // were, and only the header changed (DESIGN.md §11.1).
      for (final sheet in ['Observations', 'Segments']) {
        expect(decode()[sheet].rows.first.first?.value.toString(), 'Tests',
            reason: sheet);
      }
    });

    test('an excluded test still contributes its segments', () {
      // Exclusion is a statement about the average, not about whether the
      // measurement happened.
      final testNumbers = decode()['Segments']
          .rows
          .skip(1)
          .map((r) => r[0]?.value.toString())
          .toList();
      expect(testNumbers, contains('2'));
    });

    test('Statistics carries t and df so a hand check can reproduce n', () {
      final rows = decode()['Statistics'].rows;
      expect(rows.length, 2); // header + one operation

      final header = rows.first.map((c) => c?.value.toString()).toList();
      expect(header, contains('t'));
      expect(header, contains('df'));

      final tIndex = header.indexOf('t');
      expect(_number(rows[1][tIndex]), greaterThan(1));
    });

    test('Summary carries the criteria as numbers and names the verdict', () {
      final flat = [
        for (final row in decode()['Summary'].rows)
          for (final cell in row)
            if (cell?.value != null) cell!.value.toString(),
      ];
      expect(flat, contains('Bracket weld'));
      expect(flat, contains('M. Sancha'));
      // Fractions, not "95%" text: an analyst re-deriving n needs a number.
      expect(flat, contains('0.95'));
      expect(flat, contains('0.05'));
      // The operation the verdict hangs on travels into the artifact.
      expect(flat, contains('Op P'));
    });

    test('Summary states the verdict, judged by each operation\'s own n', () {
      // 8 tests; B timed in the first 4 only, at ±10 %. B needs 6 and has 4,
      // so the study is 2 short though 8 tests were taken (§11.5, §11.2).
      const bMs = [10000, 11000, 9000, 10000];
      final operations = [op('A', 1), op('B', 2)];
      final tests = [
        for (var i = 0; i < 8; i++)
          TestTiming(
            observation: obs(i),
            timingByOperation: {
              'A': reading('A', i * 100000, 10000),
              if (i < 4) 'B': reading('B', i * 100000 + 20000, bMs[i]),
            },
          ),
      ];
      final report = buildSamplingReport(
        operations: operations,
        tests: tests,
        subtypeById: const {},
        confidenceLevel: 0.95,
        relativePrecision: 0.10,
        nowMs: 0,
      );
      final bytes = buildSamplingXlsx(
        SamplingExportPayload(
          study: study(),
          report: report,
          tests: [
            for (final p in tests)
              TestExport(
                observation: p.observation,
                report: buildTimeStudyReport(
                  operations: operations,
                  timing: p.timingByOperation,
                  subtypeById: const {},
                  segments: [
                    for (final t in p.timingByOperation.values) ...t.segments,
                  ],
                ),
              ),
          ],
          photosByStudyOperationId: const {},
        ),
        _l10n,
        localeName: 'en',
      );

      // Label → value, from the first two columns.
      final summary = {
        for (final row in Excel.decodeBytes(bytes)['Summary'].rows)
          if (row.isNotEmpty && row.first?.value != null)
            row.first!.value.toString():
                row.length > 1 ? row[1]?.value.toString() : null,
      };
      expect(summary['Verdict'], 'Not adequate — 2 more tests');
      expect(summary['Tests'], '8');
      expect(summary['Needed'], '6');
      final governedBy =
          summary.entries.firstWhere((e) => e.key.startsWith('Governed by'));
      expect(governedBy.value, 'Op B');
    });
  });

  // §11.12. The fixture has three tests taken; its operation has two
  // included readings (10 s and 11 s, at ±5 %) and needs far more, so a target
  // of 3 is reached and too low, and a target of 5 is 3 of 5.
  group('XLSX target', () {
    test('a study with no target has no target row', () {
      final summary = summaryOf(decode());
      expect(summary.containsKey('Target number of tests'), isFalse);
      expect(summary.containsKey('Target reached'), isFalse);
    });

    test('Summary carries the target as a number beside the tests', () {
      final summary = summaryOf(decode(target: 5));
      expect(summary['Target number of tests'], '5');
      expect(summary['Tests'], '3');
      // Not reached, so nothing is said about it being too low.
      expect(summary.containsKey('Target reached'), isFalse);
    });

    test('Summary says when the target is reached and too low', () {
      final summary = summaryOf(decode(target: 3));
      expect(summary['Target number of tests'], '3');
      expect(summary['Verdict'], 'Not adequate — 8 more tests');
      expect(summary['Target reached'],
          'The target of 3 is below the 10 tests Op P calls for');
    });
  });

  group('PDF', () {
    test('produces a PDF with the test appendix included', () async {
      final bytes = await buildSamplingPdf(payload(), _l10n, localeName: 'en');
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      // Three tests of appendix plus the aggregate sections make this
      // comfortably larger than an empty document.
      expect(bytes.length, greaterThan(2000));
    });

    test('the appendix speaks of tests', () async {
      final text = _pdfText(
          await buildSamplingPdf(payload(), _l10n, localeName: 'en'));
      expect(text, contains('Tests in detail'));
      expect(text, contains('Test 1'));
      expect(text, isNot(contains('Pass')));
    });

    test('builds even when nothing was measured at all', () async {
      // A study opened, tests created, nothing timed: the exporter must not
      // divide by zero or index an empty Pareto.
      final empty = SamplingExportPayload(
        study: study(),
        report: buildSamplingReport(
          operations: [op('P', 1)],
          tests: [
            TestTiming(observation: obs(0), timingByOperation: const {}),
          ],
          subtypeById: const {},
          confidenceLevel: 0.95,
          relativePrecision: 0.05,
          nowMs: 0,
        ),
        tests: const [],
        photosByStudyOperationId: const {},
      );
      final bytes = await buildSamplingPdf(empty, _l10n, localeName: 'en');
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    test('the summary shows the target, and that it is too low', () async {
      final text =
          _pdfText(await buildSamplingPdf(payload(target: 3), _l10n,
              localeName: 'en'));
      expect(text, contains('Target: 3 of 3 tests · Target reached'));
      expect(text, contains('Not adequate - 8 more tests'));
      expect(text, contains('The target of 3 is below the 10 tests Op P'));
    });

    test('3 of 5, not yet reached', () async {
      final text = _pdfText(
          await buildSamplingPdf(payload(target: 5), _l10n, localeName: 'en'));
      expect(text, contains('Target: 3 of 5 tests'));
      expect(text, isNot(contains('Target reached')));
    });

    test('a study with no target says nothing of one', () async {
      final text = _pdfText(
          await buildSamplingPdf(payload(), _l10n, localeName: 'en'));
      expect(text, contains('tests taken')); // the text is readable at all
      expect(text, isNot(contains('Target')));
    });
  });
}

/// The text a PDF draws, from its inflated content streams. `pdf` draws each
/// word as its own `[(word)]TJ` run, so they are joined back up with spaces.
String _pdfText(List<int> bytes) {
  final raw = latin1.decode(bytes);
  final out = StringBuffer();
  for (final m in RegExp(r'stream\r?\n').allMatches(raw)) {
    final end = raw.indexOf('endstream', m.end);
    if (end < 0) continue;
    try {
      final inflated = latin1.decode(
          zlib.decode(bytes.sublist(m.end, end).toList()));
      for (final t
          in RegExp(r'\[\(((?:\\.|[^\\)])*)\)\]TJ').allMatches(inflated)) {
        out.write(t.group(1));
        out.write(' ');
      }
    } on FormatException {
      // Not a deflated stream (an image, say); nothing to read.
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ');
}
