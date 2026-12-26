// Dev tool: renders the app's real screens to PNGs for the user manual
// (docs/MANUAL-pt.md and docs/MANUAL-en.md).
//
//   flutter test test/manual_screens.dart
//
// Writes to docs/manual/images/, which IS committed — the manuals reference
// these files. Deliberately not named *_test.dart, so `flutter test` skips it:
// it asserts nothing, it draws.
//
// Why render rather than screenshot the running app: the manual has to be
// regenerated every time the UI moves, and a hand-captured screenshot rots
// silently. These come out of the same widgets that ship, over one fixture, so
// a screen that changes shape shows up here on the next run.
//
// The fixture is the same machining cycle used by test/sample_export.dart, and
// it is deliberately awkward: the coolant wait overlaps the finish mill
// (concurrency), the finish mill is paused mid-cut, there is an unattributed
// gap before deburring, the inspection carries a manual override, and the last
// operation was never timed live. Those are exactly the cases the manual has to
// explain, so the screenshots have to contain them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/analysis/application/time_study_report.dart';
import 'package:chronus/src/features/analysis/presentation/time_study_report_screen.dart';
import 'package:chronus/src/features/analysis/presentation/timeline_gantt.dart';
import 'package:chronus/src/features/catalog/application/catalog_providers.dart';
import 'package:chronus/src/features/catalog/presentation/catalog_screen.dart';
import 'package:chronus/src/features/media/application/media_providers.dart';
import 'package:chronus/src/features/projects/application/projects_providers.dart';
import 'package:chronus/src/features/projects/presentation/projects_screen.dart';
import 'package:chronus/src/features/settings/application/settings_providers.dart';
import 'package:chronus/src/features/settings/presentation/settings_screen.dart';
import 'package:chronus/src/features/studies/application/alert_sound.dart';
import 'package:chronus/src/features/studies/application/studies_providers.dart';
import 'package:chronus/src/features/studies/application/timing_model.dart';
import 'package:chronus/src/features/studies/application/timing_providers.dart';
import 'package:chronus/src/features/studies/presentation/study_detail_screen.dart';
import 'package:chronus/src/features/templates/application/templates_providers.dart';
import 'package:chronus/src/data/database/database_providers.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _outDir = Directory('docs/manual/images');

const _projectId = 'proj-cell4';
const _studyId = 'study-bracket-a';
const _obsId = 'obs-1';

/// Wall-clock origin for the fixture: 21 Jul 2026, 09:30.
final _base = DateTime(2026, 7, 21, 9, 30).millisecondsSinceEpoch;

// --- fixture ---------------------------------------------------------------

/// name, category, subtype, reference standard ms
typedef _OpSpec = (String, OperationCategory, String?, int?);

List<_OpSpec> _opSpecs(bool pt) => [
      (
        pt ? 'Carregar bloco no dispositivo' : 'Load billet into fixture',
        OperationCategory.setup,
        null,
        40000
      ),
      (
        pt ? 'Desbaste — faceamento' : 'Rough mill — face',
        OperationCategory.productive,
        null,
        190000
      ),
      (
        pt ? 'Acabamento — cavidade' : 'Finish mill — pocket',
        OperationCategory.productive,
        null,
        220000
      ),
      (
        pt ? 'Espera — recuperação do fluido' : 'Wait for coolant recovery',
        OperationCategory.unproductive,
        'waiting',
        null
      ),
      (
        pt ? 'Rebarbar arestas' : 'Deburr edges',
        OperationCategory.productive,
        null,
        80000
      ),
      (
        pt ? 'Inspeção — CMM' : 'Inspect — CMM check',
        OperationCategory.productive,
        null,
        105000
      ),
      (
        pt ? 'Preparar próxima célula' : 'Stage for next cell',
        OperationCategory.productive,
        null,
        null
      ),
    ];

/// Everything the screens read, assembled once per language. Public because
/// test/readme_screens.dart draws the README's pictures from the same study.
class ManualFixture {
  ManualFixture(this.pt) : live = false, _origin = _base;

  /// The same study mid-run, for the workspace: the finish mill is counting,
  /// so the screen shows what it shows during a study (DESIGN.md §12.5). Its
  /// clock runs from now, because the workspace reads the wall clock.
  ManualFixture.live(this.pt)
      : live = true,
        _origin = DateTime.now().millisecondsSinceEpoch - _liveAtMs;

  final bool pt;
  final bool live;
  final int _origin;

  /// Where the live run stands: five minutes in, the finish mill at 2:08.0.
  static const _liveAtMs = 300000;

  static const ids = [
    'op-load',
    'op-rough',
    'op-finish',
    'op-cool',
    'op-deburr',
    'op-inspect',
    'op-stage',
  ];

  AppSetting get settings => AppSetting(
        id: 0,
        timeUnit: TimeUnit.seconds,
        defaultAnalyst: 'Analyst A',
        alertSoundsEnabled: true,
        updatedAt: DateTime(2026),
      );

  List<Project> get projects => [
        Project(
          id: _projectId,
          name: pt ? 'Célula 4 — linha de suportes' : 'Cell 4 — bracket line',
          notes: null,
          createdAt: DateTime(2026, 7, 20),
          updatedAt: DateTime(2026, 7, 21),
        ),
        Project(
          id: 'proj-weld',
          name: pt ? 'Solda — gabaritos de chassi' : 'Weld shop — frame jigs',
          notes: null,
          createdAt: DateTime(2026, 7, 14),
          updatedAt: DateTime(2026, 7, 18),
        ),
      ];

  List<OperationSubtype> get subtypes => [
        OperationSubtype(
          id: 'waiting',
          category: OperationCategory.unproductive,
          name: pt ? 'Espera' : 'Waiting',
          isBuiltIn: true,
          createdAt: DateTime(2026),
        ),
        OperationSubtype(
          id: 'motion',
          category: OperationCategory.unproductive,
          name: pt ? 'Movimentação' : 'Motion',
          isBuiltIn: true,
          createdAt: DateTime(2026),
        ),
        OperationSubtype(
          id: 'transport',
          category: OperationCategory.unproductive,
          name: pt ? 'Transporte' : 'Transportation',
          isBuiltIn: true,
          createdAt: DateTime(2026),
        ),
      ];

  List<CatalogOperation> get catalog => [
        for (var i = 0; i < _opSpecs(pt).length; i++)
          () {
            final (name, category, subtypeId, reference) = _opSpecs(pt)[i];
            return CatalogOperation(
              id: 'cat-$i',
              name: name,
              category: category,
              subtypeId: subtypeId,
              referenceStandardMs: reference,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            );
          }(),
      ];

  List<ProcessTypeOption> get processTypes => [
        for (final (i, name) in (pt
                ? ['Usinagem', 'Solda', 'Montagem e teste', 'Inspeção']
                : ['Machining', 'Welding', 'Assembly & Testing', 'Inspection'])
            .indexed)
          ProcessTypeOption(
            id: 'pt-$i',
            name: name,
            isBuiltIn: true,
            sortOrder: i,
            createdAt: DateTime(2026),
          ),
      ];

  Study get study => Study(
        id: _studyId,
        projectId: _projectId,
        type: StudyType.timeStudy,
        name: pt
            ? 'Célula 4 — suporte A, referência'
            : 'Cell 4 — bracket A baseline',
        performedAt: DateTime(2026, 7, 21, 9, 30),
        confidenceLevel: 0.95,
        relativePrecision: 0.05,
        nextPassIndex: 1,
        analyst: 'Analyst A',
        partProduct: pt ? 'Suporte A / 55-2201' : 'Bracket A / 55-2201',
        processOperation: pt ? 'Usinar e inspecionar' : 'Mill & inspect',
        machineWorkstation: 'Haas VF-2 (CNC-2)',
        lineCell: pt ? 'Célula 4' : 'Cell 4',
        operatorName: 'Operator B',
        shift: pt ? '1º turno' : '1st shift',
        workOrderNumber: 'WO-88134',
        processType: pt ? 'Usinagem' : 'Machining',
        notes: pt
            ? 'Referência antes da troca do dispositivo.'
            : 'Baseline before the fixture change.',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

  Observation get observation => Observation(
        id: _obsId,
        studyId: _studyId,
        sequenceIndex: 1,
        performedAt: DateTime(2026, 7, 21, 9, 30),
        notes: null,
        createdAt: DateTime(2026),
      );

  List<StudyOperation> get operations => [
        for (var i = 0; i < _opSpecs(pt).length; i++)
          () {
            final (name, category, subtypeId, reference) = _opSpecs(pt)[i];
            return StudyOperation(
              id: ids[i],
              studyId: _studyId,
              catalogOperationId: 'cat-$i',
              orderIndex: i + 1,
              name: name,
              category: category,
              subtypeId: subtypeId,
              referenceStandardMs: reference,
              isUnplanned: false,
              createdAt: DateTime(2026),
            );
          }(),
      ];

  /// Segment layout. The finish mill is two segments (paused 20 s mid-cut), the
  /// coolant wait overlaps it, and a 30 s unattributed gap precedes deburring.
  List<OperationTimeSegment> get segments => live
      ? [
          _seg('sg1', 'inst-op-load', 0, 42000),
          _seg('sg2', 'inst-op-rough', 44000, 150000),
          _seg('sg3', 'inst-op-finish', 152000, 210000),
          _seg('sg4', 'inst-op-finish', 230000, null),
          _seg('sg5', 'inst-op-cool', 190000, 240000),
        ]
      : [
        _seg('sg1', 'inst-op-load', 0, 42000),
        _seg('sg2', 'inst-op-rough', 44000, 150000),
        _seg('sg3', 'inst-op-finish', 152000, 210000),
        _seg('sg4', 'inst-op-finish', 230000, 300000),
        _seg('sg5', 'inst-op-cool', 190000, 240000),
        _seg('sg6', 'inst-op-deburr', 330000, 380000),
        // Measured 8 s, but reported as 90 s via the override below.
        _seg('sg7', 'inst-op-inspect', 382000, 390000),
      ];

  OperationTimeSegment _seg(String id, String instId, int from, int? to) =>
      OperationTimeSegment(
        id: id,
        operationInstanceId: instId,
        startAtMs: _origin + from,
        endAtMs: to == null ? null : _origin + to,
        createdAt: DateTime(2026),
      );

  /// Live, only what has been touched so far has an instance; the finish
  /// mill is still open, and deburring and staging have not been reached.
  List<OperationInstance> get instances => [
        for (final id in ids)
          if (!live || !const {'op-deburr', 'op-stage'}.contains(id))
          OperationInstance(
            id: 'inst-$id',
            observationId: _obsId,
            studyOperationId: id,
            // Inspection: forgot to start the timer, time entered by hand.
            // Staging: never timed live at all.
            manualActualMs: switch (id) {
              'op-inspect' => 90000,
              'op-stage' => 45000,
              _ => null,
            },
            completedAt: live && id == 'op-finish'
                ? null
                : DateTime(2026, 7, 21, 9, 37),
            notes: switch (id) {
              'op-cool' => pt
                  ? 'A bomba cicla ~50 s a cada três peças'
                  : 'Pump cycles ~50 s every third part'
              ,
              'op-inspect' => pt
                  ? 'Cronômetro esquecido; tempo do relógio de parede'
                  : 'Timer not started; time taken from the wall clock',
              _ => null,
            },
            createdAt: DateTime(2026),
          ),
      ];

  /// Two photos on the coolant wait, so the row indicator is visible.
  Map<String, int> get mediaCounts => const {'inst-op-cool': 2};

  TimeStudyReport get report => buildTimeStudyReport(
        operations: operations,
        timing: timingByOperation(instances: instances, segments: segments),
        subtypeById: {for (final s in subtypes) s.id: s},
        segments: segments,
        nowMs: _base + 400000,
      );
}

// Return type left to inference: riverpod's `Override` is not exported from its
// public API, so it cannot be named here.
// ignore: strict_top_level_inference
_overrides(ManualFixture f) => [
      // Nothing should query it — every stream below is overridden — but a
      // repository getter touched during a build would otherwise open the real
      // on-disk database.
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase(NativeDatabase.memory());
        ref.onDispose(db.close);
        return db;
      }),
      appSettingsProvider.overrideWith((ref) => Stream.value(f.settings)),
      // Screenshot renders must never reach an audio device.
      alertSoundsProvider.overrideWithValue(const SilentAlertSounds()),
      projectsListProvider.overrideWith((ref) => Stream.value(f.projects)),
      projectByIdProvider
          .overrideWith((ref, id) => Stream.value(f.projects.first)),
      catalogListProvider.overrideWith((ref) => Stream.value(f.catalog)),
      subtypesProvider.overrideWith((ref) => Stream.value(f.subtypes)),
      templatesListProvider
          .overrideWith((ref) => Stream.value(const <Template>[])),
      processTypeOptionsProvider
          .overrideWith((ref) => Stream.value(f.processTypes)),
      studiesByProjectProvider
          .overrideWith((ref, id) => Stream.value([f.study])),
      studyByIdProvider.overrideWith((ref, id) => Stream.value(f.study)),
      studyOperationsProvider
          .overrideWith((ref, id) => Stream.value(f.operations)),
      observationProvider.overrideWith((ref, id) => Stream.value(f.observation)),
      operationInstancesProvider
          .overrideWith((ref, id) => Stream.value(f.instances)),
      operationSegmentsProvider
          .overrideWith((ref, id) => Stream.value(f.segments)),
      operationMediaCountsProvider
          .overrideWith((ref) => Stream.value(f.mediaCounts)),
      appMediaBasePathProvider.overrideWith((ref) => Future.value('/demo')),
    ];

// --- annotation ------------------------------------------------------------

/// A numbered callout baked into the PNG. Position is a fraction of the surface
/// (0..1) so it survives a change of capture size.
typedef _Callout = ({double x, double y, int n});

/// A callout tied to what it explains rather than to a place: the badge's
/// centre is [at]'s glyphs' [where] point, moved by [by]. It follows the widget
/// when the layout moves, which a fraction of the surface cannot.
typedef _Anchor = ({
  Finder Function(AppLocalizations l10n) at,
  Alignment where,
  Offset by,
  int n,
});

/// Where [finder]'s ink is: for text (an icon is text too), the union of its
/// glyph boxes, so a right-aligned figure in a wide column is found where it is
/// drawn rather than where its column starts; for anything else, its box.
Rect _inkRect(WidgetTester tester, Finder finder) {
  final paragraphs = find.descendant(
    of: finder,
    matching: find.byType(RichText),
    matchRoot: true,
  );
  if (paragraphs.evaluate().isEmpty) return tester.getRect(finder);
  final p = tester.renderObject(paragraphs.first) as RenderParagraph;
  final length = p.text.toPlainText().length;
  final boxes =
      p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: length));
  if (boxes.isEmpty) return tester.getRect(finder);
  var ink = boxes.first.toRect();
  for (final b in boxes.skip(1)) {
    ink = ink.expandToInclude(b.toRect());
  }
  return ink.shift(p.localToGlobal(Offset.zero));
}

Widget _badge(int n) => Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFD32F2F),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 1))
        ],
      ),
      child: Text(
        '$n',
        // Explicit style: the badges sit outside MaterialApp, so there is no
        // inherited text theme to fall back on.
        style: const TextStyle(
          color: Colors.white,
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.bold,
          height: 1.0,
        ),
      ),
    );

// --- harness ---------------------------------------------------------------

/// Loads the app's fonts, which the test environment does not. Inside
/// `tester.runAsync`: it reads files.
Future<void> loadScreenFonts() async {
  Future<void> load(String family, Iterable<String> candidates) async {
    for (final path in candidates) {
      final font = File(path);
      if (!font.existsSync()) continue;
      final loader = FontLoader(family)
        ..addFont(Future.value(font.readAsBytesSync().buffer.asByteData()));
      await loader.load();
      return;
    }
    // ignore: avoid_print
    print('WARNING: no font found for $family — glyphs will be boxes');
  }

  // The test environment ships no real font; without this every label
  // renders as a placeholder box and the manual is worthless. The app's
  // own font is bundled, so the screenshots draw in what ships.
  await load('Inter', const ['assets/fonts/InterVariable.ttf']);
  // Icons are their own font, and a manual whose every button is an empty
  // square teaches nothing. It ships inside the SDK, so derive the path
  // from the running Dart binary rather than hardcoding an install dir:
  // dart lives at <flutterRoot>/bin/cache/dart-sdk/bin/dart[.exe].
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 4; i++) {
    dir = dir.parent;
  }
  // Both spellings: the SDK ships it as MaterialIcons-Regular.otf, and a
  // case-sensitive file system (Linux) finds only that one.
  const iconFiles = [
    'MaterialIcons-Regular.otf',
    'materialicons-regular.otf',
  ];
  await load('MaterialIcons', [
    for (final f in iconFiles)
      '${dir.path}/bin/cache/artifacts/material_fonts/$f',
    if (Platform.environment['FLUTTER_ROOT'] case final root?)
      for (final f in iconFiles)
        '$root/bin/cache/artifacts/material_fonts/$f',
    // `flutter test` copies the app's fonts here, Material's icons among
    // them, on every platform.
    'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
  ]);
}

/// Writes what the [RepaintBoundary] at [key] shows to [file], at twice its
/// logical size.
Future<void> saveScreen(WidgetTester tester, GlobalKey key, File file) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  // Both calls must be inside runAsync — under the fake-async binding their
  // futures never complete.
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets('render manual screenshots', (tester) async {
    await tester.runAsync(() async {
      await _outDir.create(recursive: true);
      await loadScreenFonts();
    });

    Future<void> shot(
      String name, {
      required Widget screen,
      required ManualFixture fx,
      required String locale,
      Size size = const Size(1180, 800),
      List<_Callout> callouts = const [],
      List<_Anchor> anchors = const [],
    }) async {
      await tester.binding.setSurfaceSize(size);
      final key = GlobalKey();
      var badges = [
        for (final c in callouts)
          (center: Offset(c.x * size.width, c.y * size.height), n: c.n),
      ];
      Widget surface() => Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Stack(
            children: [
              Positioned.fill(
                child: ProviderScope(
                  overrides: _overrides(fx),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    locale: Locale(locale),
                    localizationsDelegates:
                        AppLocalizations.localizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    theme: ChronusTheme.light(),
                    home: screen,
                  ),
                ),
              ),
              for (final b in badges)
                Positioned(
                  left: b.center.dx - 15,
                  top: b.center.dy - 15,
                  child: _badge(b.n),
                ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(surface());
      // pump, not pumpAndSettle: Tooltips in the workspace keep settle spinning
      // forever. Several frames, because the data arrives down a chain — the
      // study resolves, which mounts the workspace, which subscribes to the
      // observation, which only then subscribes to instances and segments. One
      // frame per link, plus one to clear MaterialApp's AnimatedTheme lerp.
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Anchored badges are placed from the laid-out screen, then drawn on it.
      if (anchors.isNotEmpty) {
        final l10n = lookupAppLocalizations(Locale(locale));
        badges = [
          ...badges,
          for (final a in anchors)
            (
              center: a.where.withinRect(_inkRect(tester, a.at(l10n))) + a.by,
              n: a.n,
            ),
        ];
        await tester.pumpWidget(surface());
        await tester.pump();
      }

      final file = File('${_outDir.path}/$name.png');
      await saveScreen(tester, key, file);
      // ignore: avoid_print
      print('${file.path}  ${size.width.toInt()}x${size.height.toInt()}');
    }

    for (final locale in const ['pt', 'en']) {
      final fx = ManualFixture(locale == 'pt');

      await shot('projects-$locale',
          screen: const ProjectsScreen(),
          fx: fx,
          locale: locale,
          size: const Size(1000, 620));

      await shot('catalog-$locale',
          screen: const CatalogScreen(),
          fx: fx,
          locale: locale,
          size: const Size(1000, 680));

      // The workspace mid-run (ManualFixture.live). Each badge is anchored to
      // what it explains and sits in empty space beside it, so none covers a control
      // or a figure; row-level badges are spread one per row.
      final live = ManualFixture.live(locale == 'pt');
      Finder row(int i) => find.byKey(ValueKey(ManualFixture.ids[i]));
      Finder inRow(int i, Finder f) => find.descendant(of: row(i), matching: f);
      final ops = live.operations;
      await shot('workspace-$locale',
          screen: const StudyDetailScreen(
              projectId: _projectId, studyId: _studyId),
          fx: live,
          locale: locale,
          size: const Size(1280, 900),
          anchors: [
            // The header: tabs, then Export.
            (at: (l) => find.text(l.studyTabReport), where: Alignment.centerRight, by: const Offset(20, 0), n: 1),
            (at: (l) => find.text(l.exportAction), where: Alignment.bottomLeft, by: const Offset(-22, 8), n: 2),
            (at: (l) => find.textContaining(l.timedProgress(5, 7)), where: Alignment.centerRight, by: const Offset(22, 0), n: 3),
            // Now timing: the large time, then its buttons.
            (at: (l) => find.text(ops[2].name).first, where: Alignment.centerRight, by: const Offset(24, 0), n: 4),
            (at: (l) => find.text(l.actionNextOperation), where: Alignment.topCenter, by: const Offset(0, -30), n: 5),
            // The three figures: badges on the hairline above two labels, and
            // after the third's coverage note.
            (at: (l) => find.text(l.reportTotalElapsed), where: Alignment.topLeft, by: const Offset(12, -22), n: 6),
            (at: (l) => find.text(l.reportWorkContent), where: Alignment.topLeft, by: const Offset(12, -22), n: 7),
            (at: (l) => find.text(l.workspaceExpectedCoverage(5, 7)), where: Alignment.centerRight, by: const Offset(22, 0), n: 8),
            // The rows.
            (at: (l) => inRow(0, find.byIcon(Icons.drag_indicator)), where: Alignment.centerLeft, by: const Offset(-17, 0), n: 9),
            (at: (l) => inRow(0, find.byIcon(Icons.check)), where: Alignment.bottomCenter, by: const Offset(0, 22), n: 10),
            (at: (l) => inRow(0, find.textContaining(l.categorySetup)), where: Alignment.centerRight, by: const Offset(22, 0), n: 11),
            (at: (l) => inRow(0, find.text('40.0')), where: Alignment.centerLeft, by: const Offset(-22, 0), n: 12),
            (at: (l) => inRow(0, find.text('42.0')), where: Alignment.centerLeft, by: const Offset(-22, 0), n: 13),
            (at: (l) => inRow(1, find.byTooltip(l.actionRetime)), where: Alignment.topCenter, by: const Offset(0, -18), n: 14),
            (at: (l) => inRow(1, find.byIcon(Icons.more_horiz)), where: Alignment.centerRight, by: const Offset(22, 0), n: 15),
            // The running row, raised with an ink edge: its badge in the gutter.
            (at: (l) => inRow(2, find.byIcon(Icons.drag_indicator)), where: Alignment.centerLeft, by: const Offset(-17, 0), n: 16),
            (at: (l) => inRow(3, find.text(' 2')), where: Alignment.centerRight, by: const Offset(22, 0), n: 17),
            (at: (l) => inRow(5, find.text(l.manualBadge)), where: Alignment.centerLeft, by: const Offset(-22, 0), n: 18),
            (at: (l) => find.text(l.addOperationTitle), where: Alignment.centerRight, by: const Offset(48, 0), n: 19),
          ]);

      await shot('report-$locale',
          screen: const TimeStudyReportScreen(
              projectId: _projectId, studyId: _studyId),
          fx: fx,
          locale: locale,
          // Tall enough for the whole operations table. Badges for the
          // headline and the section headings sit in the 32 px left margin, so
          // they cover no text in either language however long its headings.
          size: const Size(1180, 1120),
          callouts: const [
            (x: 0.946, y: 0.059, n: 1), // export, just under its button
            (x: 0.0136, y: 0.104, n: 2), // value-added ratio (headline)
            (x: 0.0136, y: 0.172, n: 3), // largest waste
            (x: 0.708, y: 0.144, n: 4), // category bar, after its legend
            // Figures: badges sit at each figure's empty right end.
            (x: 0.196, y: 0.245, n: 5), // total elapsed
            (x: 0.385, y: 0.245, n: 6), // work content
            (x: 0.575, y: 0.245, n: 7), // simultaneous
            (x: 0.764, y: 0.245, n: 8), // unattributed
            (x: 0.952, y: 0.245, n: 9), // efficiency
            (x: 0.0136, y: 0.304, n: 10), // timeline
            (x: 0.0136, y: 0.513, n: 11), // waste pareto
            (x: 0.0136, y: 0.588, n: 12), // operations table
          ]);

      await shot('settings-$locale',
          screen: const SettingsScreen(),
          fx: fx,
          locale: locale,
          // Cropped to the content: the settings list is short.
          size: const Size(1000, 484));

      // Cropped tight to the chart: the manual leans on this one to explain
      // concurrency, pauses, dead time and hatching, so it gets its own figure.
      await shot('gantt-$locale',
          screen: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: TimelineGantt(report: fx.report),
            ),
          ),
          fx: fx,
          locale: locale,
          size: const Size(1000, 250),
          callouts: const [
            (x: 0.220, y: 0.114, n: 1), // wall-clock axis
            (x: 0.537, y: 0.337, n: 2), // pause gap inside a row
            (x: 0.450, y: 0.468, n: 3), // concurrency
            (x: 0.703, y: 0.554, n: 4), // unattributed dead time
            (x: 0.790, y: 0.644, n: 5), // measured part of an override
            (x: 0.905, y: 0.600, n: 6), // hatched = reported, not measured
          ]);
    }

    final r = ManualFixture(false).report;
    // ignore: avoid_print
    print('fixture: elapsed=${r.totalElapsedMs} work=${r.totalWorkContentMs} '
        'simultaneous=${r.simultaneousMs} unattributed=${r.unattributedMs}');
  });
}
