import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/application/comparison_providers.dart';
import 'package:chronus/src/features/analysis/application/cross_study_comparison.dart';
import 'package:chronus/src/features/analysis/presentation/comparison_screen.dart';
import 'package:chronus/src/features/projects/application/projects_providers.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// The comparison table on screen (DESIGN.md §11.9): long names wrap rather
/// than being cut, short ones keep the table as compact as it was.
void main() {
  setUpAll(() => initializeDateFormatting('en'));

  const longStudy =
      'Second-shift line balancing study after the fixture change on cell four';
  const longOperation =
      'Load the housing into the fixture, clamp both sides and check the seating';
  const shortOperation = 'Deburr';

  Study study(String id, String name, DateTime when) => Study(
    id: id,
    projectId: 'p',
    type: StudyType.samplingStudy,
    name: name,
    performedAt: when,
    confidenceLevel: 0.95,
    relativePrecision: 0.05,
    nextPassIndex: 1,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  ComparisonCell cell(String studyId, double ms) => ComparisonCell(
    studyId: studyId,
    meanMs: ms,
    occurrences: 1,
    readingCount: 6,
    efficiency: null,
  );

  ComparisonRow row(String id, String name, List<Study> studies) =>
      ComparisonRow(
        catalogOperationId: id,
        name: name,
        referenceStandardMs: null,
        cells: [for (final s in studies) cell(s.id, 12000)],
      );

  Future<void> pumpComparison(
    WidgetTester tester, {
    required List<Study> studies,
    required List<ComparisonRow> rows,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final comparison = CrossStudyComparison(
      studies: studies,
      rows: rows,
      unmatched: const [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          comparisonCandidatesProvider.overrideWith(
            (ref, id) => Stream.value(studies),
          ),
          crossStudyComparisonProvider.overrideWith(
            (ref, key) async => comparison,
          ),
          projectByIdProvider.overrideWith(
            (ref, id) => Stream.value(
              Project(
                id: 'p',
                name: 'Housing line',
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: ChronusTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ComparisonScreen(projectId: 'p'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inTable(Finder finder) =>
      find.descendant(of: find.byType(DataTable), matching: finder);

  /// The cell box DataTable builds around a cell's content: its height is the
  /// row's.
  double cellHeight(WidgetTester tester, String text) => tester
      .getSize(
        find
            .ancestor(
              of: inTable(find.text(text)),
              matching: find.byType(Container),
            )
            .first,
      )
      .height;

  /// True when the paragraph shows every line it has — not cut by maxLines,
  /// and not squeezed into a box shorter than its text.
  void expectWhole(WidgetTester tester, Finder text) {
    for (final element in text.evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(paragraph.size.width),
        ),
      );
    }
  }

  testWidgets('long operation and study names wrap instead of being cut', (
    tester,
  ) async {
    final studies = [
      study('a', longStudy, DateTime(2026, 3)),
      study('b', 'March rerun', DateTime(2026, 6)),
    ];
    await pumpComparison(
      tester,
      studies: studies,
      rows: [
        row('op1', longOperation, studies),
        row('op2', shortOperation, studies),
      ],
    );

    expect(tester.takeException(), isNull);

    // Nothing on the screen cuts either name with an ellipsis — the table
    // header, the table row and the trend below it.
    for (final name in [longStudy, longOperation]) {
      final texts = find.text(name);
      expect(texts, findsWidgets);
      for (final widget in tester.widgetList<Text>(texts)) {
        expect(widget.overflow, isNot(TextOverflow.ellipsis));
      }
      expectWhole(tester, texts);
    }

    // And in the table they take more than one line.
    final oneLine = tester.getSize(inTable(find.text(shortOperation))).height;
    expect(
      tester.getSize(inTable(find.text(longOperation))).height,
      greaterThan(oneLine * 1.5),
    );
    expect(
      tester.getSize(inTable(find.text(longStudy))).height,
      greaterThan(oneLine * 1.5),
    );

    // The short row beside them keeps the height it always had.
    expect(cellHeight(tester, shortOperation), kMinInteractiveDimension);
    expect(
      cellHeight(tester, longOperation),
      greaterThan(kMinInteractiveDimension),
    );
  });

  testWidgets('short names keep the table on single lines', (tester) async {
    final studies = [
      study('a', 'Baseline', DateTime(2026, 3)),
      study('b', 'March rerun', DateTime(2026, 6)),
    ];
    await pumpComparison(
      tester,
      studies: studies,
      rows: [row('op2', shortOperation, studies)],
    );

    expect(tester.takeException(), isNull);
    expect(cellHeight(tester, shortOperation), kMinInteractiveDimension);
    // DataTable's own heading height, which a short header leaves alone.
    expect(cellHeight(tester, 'Baseline'), 56);
  });
}
