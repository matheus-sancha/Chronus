import 'package:chronus/src/app/app.dart';
import 'package:chronus/src/app/router.dart';
import 'package:chronus/src/app/sidebar.dart';
import 'package:chronus/src/app/sidebar_width.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/presentation/sampling_report_screen.dart';
import 'package:chronus/src/features/analysis/presentation/time_study_report_screen.dart';
import 'package:chronus/src/features/backup/application/backup_providers.dart';
import 'package:chronus/src/features/catalog/application/catalog_providers.dart';
import 'package:chronus/src/features/catalog/presentation/catalog_screen.dart';
import 'package:chronus/src/features/media/application/media_providers.dart';
import 'package:chronus/src/features/projects/application/projects_providers.dart';
import 'package:chronus/src/features/settings/application/settings_providers.dart';
import 'package:chronus/src/features/studies/application/studies_providers.dart';
import 'package:chronus/src/features/studies/application/timing_providers.dart';
import 'package:chronus/src/features/studies/data/observation_repository.dart';
import 'package:chronus/src/features/studies/data/timing_repository.dart';
import 'package:chronus/src/features/studies/presentation/study_detail_screen.dart';
import 'package:chronus/src/features/studies/presentation/study_header.dart';
import 'package:chronus/src/l10n/generated/app_localizations_en.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shell, driven through the real app and its real router (DESIGN.md §12):
/// only the data sources are faked, so what is under test is the navigation.
void main() {
  final l10n = AppLocalizationsEn();
  final unusedDb = AppDatabase(NativeDatabase.memory());
  tearDownAll(() => unusedDb.close());

  final day = DateTime(2026, 7, 27);
  Project project(String id, String name) =>
      Project(id: id, name: name, createdAt: day, updatedAt: day);
  Study study(String id, String name, StudyType type) => Study(
    id: id,
    projectId: 'p1',
    type: type,
    name: name,
    performedAt: day,
    confidenceLevel: 0.95,
    relativePrecision: 0.05,
    nextPassIndex: 1,
    createdAt: day,
    updatedAt: day,
  );
  final timeStudy = study('s1', 'Bracket baseline', StudyType.timeStudy);
  final samplingStudy = study('s2', 'Deburr sampling', StudyType.samplingStudy);
  final otherStudy = study('s3', 'Bracket after change', StudyType.timeStudy);
  final operations = [
    StudyOperation(
      id: 'a',
      studyId: 's1',
      orderIndex: 1,
      name: 'Load fixture',
      category: OperationCategory.setup,
      isUnplanned: false,
      createdAt: day,
    ),
  ];
  final samplingTest = Observation(
    id: 'obs-2',
    studyId: 's2',
    sequenceIndex: 0,
    performedAt: day,
    createdAt: day,
  );

  late _RecordingTiming timing;
  late _MemoryChrome chrome;

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    Size window = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    timing = _RecordingTiming(unusedDb);
    chrome = _MemoryChrome();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          windowChromeProvider.overrideWithValue(chrome),
          lastSnapshotProvider.overrideWith(
            (ref) async => DateTime(2026, 7, 26, 9, 30),
          ),
          timingRepositoryProvider.overrideWithValue(timing),
          projectsListProvider.overrideWith(
            (ref) => Stream.value([
              project('p1', 'Line 2'),
              project('p2', 'Line 5'),
            ]),
          ),
          projectByIdProvider(
            'p1',
          ).overrideWith((ref) => Stream.value(project('p1', 'Line 2'))),
          studiesByProjectProvider('p1').overrideWith(
            (ref) => Stream.value([timeStudy, samplingStudy, otherStudy]),
          ),
          for (final s in [timeStudy, samplingStudy, otherStudy]) ...[
            studyByIdProvider(s.id).overrideWith((ref) => Stream.value(s)),
            studyOperationsProvider(
              s.id,
            ).overrideWith((ref) => Stream.value(operations)),
          ],
          testsProvider('s2').overrideWith(
            (ref) => Stream.value([
              TestSummary(
                observation: samplingTest,
                timedOperations: 0,
                totalOperations: 1,
              ),
            ]),
          ),
          testProvider(
            'obs-2',
          ).overrideWith((ref) => Stream.value(samplingTest)),
          studyInstancesProvider(
            's2',
          ).overrideWith((ref) => Stream.value(const [])),
          studySegmentsProvider(
            's2',
          ).overrideWith((ref) => Stream.value(const [])),
          subtypesProvider.overrideWith((ref) => Stream.value(const [])),
          catalogListProvider.overrideWith((ref) => Stream.value(const [])),
          operationMediaCountsProvider.overrideWith(
            (ref) => Stream.value(const {}),
          ),
          appSettingsProvider.overrideWith(
            (ref) => Stream.value(
              AppSetting(
                id: 0,
                timeUnit: TimeUnit.seconds,
                // Off, so a pace crossing cannot try to play audio in a test.
                alertSoundsEnabled: false,
                updatedAt: day,
              ),
            ),
          ),
        ],
        child: const ChronusApp(),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(ChronusApp)));
  }

  Finder entry(String label) =>
      find.byWidgetPredicate((w) => w is SidebarEntry && w.label == label);

  bool highlighted(WidgetTester tester, String label) =>
      tester.widget<SidebarEntry>(entry(label)).selected;

  Finder tab(String label) =>
      find.descendant(of: find.byType(StudyHeader), matching: find.text(label));

  /// Whether the header tab with [label] is the open one.
  bool tabOpen(String label) => find
      .ancestor(
        of: tab(label),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.selected == true,
        ),
      )
      .evaluate()
      .isNotEmpty;

  Future<void> go(WidgetTester tester, ProviderContainer app, String to) async {
    app.read(routerProvider).go(to);
    await tester.pumpAndSettle();
  }

  testWidgets('the sidebar shows the brand, the project, its studies and the '
      'places outside it', (tester) async {
    final app = await pumpApp(tester);
    // Nothing chosen yet on a first launch.
    expect(find.text(l10n.sidebarChooseProject), findsOneWidget);
    expect(entry(timeStudy.name), findsNothing);

    await go(tester, app, '/projects/p1');

    final sidebar = find.byType(Sidebar);
    Finder inSidebar(Finder f) => find.descendant(of: sidebar, matching: f);
    expect(inSidebar(find.text('Chronus')), findsOneWidget);
    expect(inSidebar(find.text('Line 2')), findsOneWidget);
    expect(inSidebar(find.text(l10n.sidebarStudies)), findsOneWidget);
    expect(inSidebar(find.byTooltip(l10n.studyNewTitle)), findsOneWidget);
    for (final label in [
      timeStudy.name,
      samplingStudy.name,
      otherStudy.name,
      l10n.compareAction,
      l10n.navAllProjects,
      l10n.navOperationCatalog,
      l10n.navStudyTemplates,
      l10n.navSettings,
    ]) {
      expect(entry(label), findsOneWidget, reason: label);
    }
    // Each study says its type.
    expect(
      tester.widget<SidebarEntry>(entry(timeStudy.name)).detail,
      l10n.sidebarStudyTypeTime,
    );
    expect(
      tester.widget<SidebarEntry>(entry(samplingStudy.name)).detail,
      l10n.sidebarStudyTypeSampling,
    );
    expect(inSidebar(find.textContaining('Backed up')), findsOneWidget);
  });

  testWidgets('choosing a study opens it and highlights it, and the project '
      'stays while the catalog is open', (tester) async {
    final app = await pumpApp(tester);
    await go(tester, app, '/projects/p1');

    await tester.tap(entry(timeStudy.name));
    await tester.pumpAndSettle();
    expect(find.byType(StudyDetailScreen), findsOneWidget);
    expect(highlighted(tester, timeStudy.name), isTrue);
    expect(highlighted(tester, samplingStudy.name), isFalse);

    await tester.tap(entry(otherStudy.name));
    await tester.pumpAndSettle();
    expect(highlighted(tester, otherStudy.name), isTrue);
    expect(highlighted(tester, timeStudy.name), isFalse);

    await tester.tap(entry(l10n.navOperationCatalog));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(highlighted(tester, l10n.navOperationCatalog), isTrue);
    // The studies are still there to go back to.
    expect(entry(otherStudy.name), findsOneWidget);
    expect(highlighted(tester, otherStudy.name), isFalse);
  });

  testWidgets('a Time Study is reached through Timing and Report, and the old '
      'report icon is gone', (tester) async {
    final app = await pumpApp(tester);
    await go(tester, app, '/projects/p1/studies/s1');

    expect(tabOpen(l10n.studyTabTiming), isTrue);
    expect(tab(l10n.studyTabSampling), findsNothing);
    expect(find.byIcon(Icons.assessment_outlined), findsNothing);
    expect(find.text(l10n.studyEditTitle), findsOneWidget);

    await tester.tap(tab(l10n.studyTabReport));
    await tester.pumpAndSettle();
    expect(find.byType(TimeStudyReportScreen), findsOneWidget);
    expect(tabOpen(l10n.studyTabReport), isTrue);
    expect(
      app.read(routerProvider).state.uri.path,
      '/projects/p1/studies/s1/report',
    );

    await tester.tap(tab(l10n.studyTabTiming));
    await tester.pumpAndSettle();
    expect(find.byType(StudyDetailScreen), findsOneWidget);
  });

  testWidgets('a report still deep-links, and opens on its own tab', (
    tester,
  ) async {
    final app = await pumpApp(tester);
    await go(tester, app, '/projects/p1/studies/s1/report');
    expect(find.byType(TimeStudyReportScreen), findsOneWidget);
    expect(tabOpen(l10n.studyTabReport), isTrue);
    expect(highlighted(tester, timeStudy.name), isTrue);

    await go(tester, app, '/projects/p1/studies/s2/sampling-report');
    expect(find.byType(SamplingReportScreen), findsOneWidget);
    expect(tabOpen(l10n.studyTabSampling), isTrue);
  });

  testWidgets('a Sampling Study has a Sampling tab, and Report only inside a '
      'test', (tester) async {
    final app = await pumpApp(tester);
    await go(tester, app, '/projects/p1/studies/s2');

    expect(tab(l10n.studyTabSampling), findsOneWidget);
    // Each test has its own report, so at the study level there is none.
    await tester.tap(tab(l10n.studyTabReport));
    await tester.pumpAndSettle();
    expect(find.byType(TimeStudyReportScreen), findsNothing);

    await tester.tap(tab(l10n.studyTabSampling));
    await tester.pumpAndSettle();
    expect(find.byType(SamplingReportScreen), findsOneWidget);

    await go(tester, app, '/projects/p1/studies/s2/tests/obs-2');
    expect(find.byType(TestWorkspaceScreen), findsOneWidget);
    expect(find.text(l10n.testLabel(1)), findsOneWidget);
    await tester.tap(tab(l10n.studyTabReport));
    await tester.pumpAndSettle();
    expect(find.byType(TimeStudyReportScreen), findsOneWidget);
    expect(
      app.read(routerProvider).state.uri.path,
      '/projects/p1/studies/s2/tests/obs-2/report',
    );
  });

  group('the sidebar edge', () {
    Finder edge() => find.byTooltip(l10n.sidebarResize);
    double sidebarWidth(WidgetTester tester) =>
        tester.getSize(find.byType(Sidebar)).width;

    testWidgets('dragging it resizes the sidebar and stores the width', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(sidebarWidth(tester), SidebarWidth.initial);

      await tester.drag(
        edge(),
        const Offset(100, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), 340);
      expect(chrome.saved, 340);
    });

    testWidgets('the width stays within 200 and 400', (tester) async {
      await pumpApp(tester);

      await tester.drag(
        edge(),
        const Offset(600, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), SidebarWidth.max);

      await tester.drag(
        edge(),
        const Offset(-600, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), SidebarWidth.min);
      expect(chrome.saved, SidebarWidth.min);
    });

    testWidgets('double-clicking it goes back to the default', (tester) async {
      await pumpApp(tester);
      await tester.drag(
        edge(),
        const Offset(120, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), 360);

      await tester.tap(edge(), kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(edge(), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), SidebarWidth.initial);
      expect(chrome.saved, SidebarWidth.initial);
    });

    testWidgets('it shows the resize cursor', (tester) async {
      await pumpApp(tester);
      expect(
        find.descendant(
          of: edge(),
          matching: find.byWidgetPredicate(
            (w) =>
                w is MouseRegion && w.cursor == SystemMouseCursors.resizeColumn,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a stored width is where the sidebar opens', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            windowChromeProvider.overrideWithValue(_MemoryChrome(stored: 320)),
            projectsListProvider.overrideWith(
              (ref) => Stream.value(const <Project>[]),
            ),
            appSettingsProvider.overrideWith(
              (ref) => Stream.value(
                AppSetting(
                  id: 0,
                  timeUnit: TimeUnit.seconds,
                  alertSoundsEnabled: false,
                  updatedAt: day,
                ),
              ),
            ),
          ],
          child: const ChronusApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(sidebarWidth(tester), 320);
    });
  });

  testWidgets('a narrow window folds the sidebar into a drawer', (
    tester,
  ) async {
    final app = await pumpApp(tester, window: const Size(600, 900));
    await go(tester, app, '/projects/p1');

    expect(find.byType(Sidebar), findsNothing);
    expect(find.byTooltip(l10n.sidebarResize), findsNothing);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsOneWidget);

    // Choosing a place closes the drawer behind it.
    await tester.tap(entry(timeStudy.name));
    await tester.pumpAndSettle();
    expect(find.byType(Sidebar), findsNothing);
    expect(find.byType(StudyDetailScreen), findsOneWidget);
  });

  testWidgets('a wide window shows the sidebar beside the screen, with no '
      'drawer', (tester) async {
    await pumpApp(tester, window: const Size(900, 700));
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byTooltip('Open navigation menu'), findsNothing);
  });

  testWidgets('the timing keys still work inside the shell', (tester) async {
    final app = await pumpApp(tester);
    await go(tester, app, '/projects/p1');
    // Arrived by the sidebar, as a user would: a click there must not leave
    // focus somewhere the workspace's shortcuts cannot see.
    await tester.tap(entry(timeStudy.name));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(timing.calls, ['start:a']);
  });
}

/// A [WindowChrome] held in memory: the file behind the real one is covered by
/// `sidebar_width_test.dart`, and widget tests cannot wait on real disk I/O.
class _MemoryChrome extends WindowChrome {
  _MemoryChrome({this.stored});

  final double? stored;
  double? saved;

  @override
  Future<double?> sidebarWidth() async => stored;

  @override
  Future<void> setSidebarWidth(double width) async => saved = width;
}

/// Serves one untimed test and records the actions the keyboard sends.
class _RecordingTiming extends TimingRepository {
  _RecordingTiming(super.db);

  final calls = <String>[];

  @override
  Future<OrphanedTiming?> orphanedTiming() async => null;

  @override
  Stream<Observation?> watchObservation(String studyId) => Stream.value(
    Observation(
      id: 'obs-1',
      studyId: studyId,
      sequenceIndex: 0,
      performedAt: DateTime(2026, 7, 27),
      createdAt: DateTime(2026, 7, 27),
    ),
  );

  @override
  Stream<List<OperationInstance>> watchInstances(String observationId) =>
      Stream.value(const []);

  @override
  Stream<List<OperationTimeSegment>> watchSegments(String observationId) =>
      Stream.value(const []);

  @override
  Future<String> ensureObservationId(String studyId) async => 'obs-1';

  @override
  Future<void> start({
    required String observationId,
    required String studyOperationId,
  }) async => calls.add('start:$studyOperationId');
}
