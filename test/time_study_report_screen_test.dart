import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/database_providers.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/presentation/time_study_report_screen.dart';
import 'package:chronus/src/features/catalog/application/catalog_providers.dart';
import 'package:chronus/src/features/media/application/media_providers.dart';
import 'package:chronus/src/features/projects/application/projects_providers.dart';
import 'package:chronus/src/features/studies/application/studies_providers.dart';
import 'package:chronus/src/features/studies/application/timing_providers.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Time Study report leads with its finding (issue #33): the value-added
/// ratio as the headline, the largest waste under it, then the figures.
///
/// The fixture is made up. Every expected value below is worked by hand from
/// it, not recomputed the way the report computes it:
///
/// | operation | category | timed (s) | reference (s) |
/// |---|---|---|---|
/// | Clamp part | setup | 0 → 20 | 18 |
/// | Cut slot | productive | 20 → 80 | 66 |
/// | Wait for crane | unproductive, waiting | 70 → 85 | — |
/// | Walk to rack | unproductive, motion | 90 → 95 | — |
///
/// Elapsed 0 → 95 = 1:35.0. Work content 20 + 60 + 15 + 5 = 1:40.0. The crane
/// wait overlaps the cut for 10.0. Nothing runs from 85 to 90: 5.0
/// unattributed. Efficiency (18 + 66) ÷ (20 + 60) = 105 %. Value added
/// 60 ÷ 100 = 60.0 %. The largest waste is waiting, 15.0.
/// id, name, category, subtype, reference ms, segment from/to in seconds.
typedef Spec = (String, String, OperationCategory, String?, int?, int, int);

void main() {
  const studyId = 'study-1';
  const obsId = 'obs-1';
  final base = DateTime(2026, 3, 2, 8).millisecondsSinceEpoch;

  final subtypes = [
    OperationSubtype(
      id: 'waiting',
      category: OperationCategory.unproductive,
      name: 'Waiting',
      isBuiltIn: true,
      createdAt: DateTime(2026),
    ),
    OperationSubtype(
      id: 'motion',
      category: OperationCategory.unproductive,
      name: 'Motion',
      isBuiltIn: true,
      createdAt: DateTime(2026),
    ),
  ];

  const withWaste = <Spec>[
    ('op-clamp', 'Clamp part', OperationCategory.setup, null, 18000, 0, 20),
    ('op-cut', 'Cut slot', OperationCategory.productive, null, 66000, 20, 80),
    (
      'op-crane',
      'Wait for crane',
      OperationCategory.unproductive,
      'waiting',
      null,
      70,
      85,
    ),
    (
      'op-walk',
      'Walk to rack',
      OperationCategory.unproductive,
      'motion',
      null,
      90,
      95,
    ),
  ];

  Future<void> pumpReport(
    WidgetTester tester,
    List<Spec> specs, {
    Size size = const Size(1440, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final operations = [
      for (final (i, (id, name, category, subtype, reference, _, _))
          in specs.indexed)
        StudyOperation(
          id: id,
          studyId: studyId,
          orderIndex: i + 1,
          name: name,
          category: category,
          subtypeId: subtype,
          referenceStandardMs: reference,
          isUnplanned: false,
          createdAt: DateTime(2026),
        ),
    ];
    final instances = [
      for (final (id, _, _, _, _, _, _) in specs)
        OperationInstance(
          id: 'inst-$id',
          observationId: obsId,
          studyOperationId: id,
          createdAt: DateTime(2026),
        ),
    ];
    final segments = [
      for (final (id, _, _, _, _, from, to) in specs)
        OperationTimeSegment(
          id: 'seg-$id',
          operationInstanceId: 'inst-$id',
          startAtMs: base + from * 1000,
          endAtMs: base + to * 1000,
          createdAt: DateTime(2026),
        ),
    ];
    final study = Study(
      id: studyId,
      projectId: 'p',
      type: StudyType.timeStudy,
      name: 'Bracket baseline',
      performedAt: DateTime(2026, 3, 2),
      confidenceLevel: 0.95,
      relativePrecision: 0.05,
      nextPassIndex: 1,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Every stream below is overridden; this keeps a stray repository
          // read off the real on-disk database.
          appDatabaseProvider.overrideWith((ref) {
            final db = AppDatabase(NativeDatabase.memory());
            ref.onDispose(db.close);
            return db;
          }),
          projectByIdProvider.overrideWith(
            (ref, id) => Stream.value(
              Project(
                id: 'p',
                name: 'Cell 2',
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
            ),
          ),
          studyByIdProvider.overrideWith((ref, id) => Stream.value(study)),
          studyOperationsProvider.overrideWith(
            (ref, id) => Stream.value(operations),
          ),
          observationProvider.overrideWith(
            (ref, id) => Stream.value(
              Observation(
                id: obsId,
                studyId: studyId,
                sequenceIndex: 1,
                performedAt: DateTime(2026, 3, 2),
                createdAt: DateTime(2026),
              ),
            ),
          ),
          operationInstancesProvider.overrideWith(
            (ref, id) => Stream.value(instances),
          ),
          operationSegmentsProvider.overrideWith(
            (ref, id) => Stream.value(segments),
          ),
          subtypesProvider.overrideWith((ref) => Stream.value(subtypes)),
          operationMediaCountsProvider.overrideWith(
            (ref) => Stream.value(const {'inst-op-crane': 3}),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ChronusTheme.light(),
          home: const TimeStudyReportScreen(projectId: 'p', studyId: studyId),
        ),
      ),
    );
    // The data arrives down a chain: the observation resolves, then its
    // instances and segments.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('the headline', () {
    testWidgets('shows the value-added ratio and names the largest waste', (
      tester,
    ) async {
      await pumpReport(tester, withWaste);

      expect(find.text('60.0%'), findsOneWidget);
      expect(find.text('of the cycle adds value'), findsOneWidget);
      // Waiting (15.0) outranks motion (5.0): the Pareto's top entry.
      expect(find.text('Largest waste: Waiting · 15.0'), findsOneWidget);
      expect(find.textContaining('Motion ·'), findsNothing);
    });

    testWidgets('a study with no waste shows no waste line', (tester) async {
      await pumpReport(tester, const [
        ('op-clamp', 'Clamp part', OperationCategory.setup, null, null, 0, 25),
        (
          'op-cut',
          'Cut slot',
          OperationCategory.productive,
          null,
          null,
          25,
          100,
        ),
      ]);

      // 75 ÷ 100 of the work adds value.
      expect(find.text('75.0%'), findsOneWidget);
      expect(find.text('of the cycle adds value'), findsOneWidget);
      expect(find.textContaining('Largest waste'), findsNothing);
      // Nor a Pareto with nothing in it.
      expect(find.text('Waste Pareto'), findsNothing);
    });

    testWidgets('the waste line is drawn in the danger colour', (tester) async {
      await pumpReport(tester, withWaste);

      final line = tester.widget<Text>(
        find.text('Largest waste: Waiting · 15.0'),
      );
      expect(line.style?.color, const Color(0xFFB3261E));
    });
  });

  testWidgets('every figure the report had is still on the screen', (
    tester,
  ) async {
    await pumpReport(tester, withWaste);

    String figureUnder(String label) {
      final column = find.ancestor(
        of: find.text(label),
        matching: find.byType(Column),
      );
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: column.first, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      return texts[texts.indexOf(label) + 1]!;
    }

    // The row of figures.
    expect(figureUnder('Total elapsed'), '1:35.0');
    expect(figureUnder('Work content'), '1:40.0');
    expect(figureUnder('Simultaneous'), '10.0');
    expect(figureUnder('Unattributed'), '5.0');
    expect(figureUnder('Efficiency (%)'), '105%');

    // The category breakdown, its legend inline.
    expect(find.text('Setup 20.0 · 20.0%'), findsOneWidget);
    expect(find.text('Productive 1:00.0 · 60.0%'), findsOneWidget);
    expect(find.text('Unproductive 20.0 · 20.0%'), findsOneWidget);

    // The Pareto, below the timeline.
    final timeline = tester.getTopLeft(find.text('Timeline')).dy;
    final pareto = tester.getTopLeft(find.text('Waste Pareto')).dy;
    expect(pareto, greaterThan(timeline));
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.text('Motion'), findsOneWidget);

    // The operations table: observed, reference, efficiency, photos.
    for (final cell in [
      '20.0', '18.0', '90%', //
      '1:00.0', '1:06.0', '110%', //
      '15.0', '3',
    ]) {
      expect(find.text(cell), findsWidgets, reason: cell);
    }
    expect(find.text('Clamp part'), findsWidgets);
    expect(find.text('Walk to rack'), findsWidgets);
  });

  testWidgets('a narrow window stacks the headline and wraps the figures', (
    tester,
  ) async {
    // 600 px is the drawer layout's width (DESIGN.md §12.4). A row that does
    // not fit raises an overflow error, which fails the test.
    await pumpReport(tester, withWaste, size: const Size(600, 1600));

    // The bar and its legend go under the whole finding, waste line and all.
    final finding = tester.getBottomLeft(
      find.text('Largest waste: Waiting · 15.0'),
    );
    final legend = tester.getTopLeft(find.text('Setup 20.0 · 20.0%'));
    expect(legend.dy, greaterThan(finding.dy));
    expect(tester.takeException(), isNull);
  });
}
