// Dev tool: renders the README's pictures to docs/images/, which IS committed.
//
//   flutter test test/readme_screens.dart
//
// Run it when a screen it shows changes shape. Not named *_test.dart, so
// `flutter test` skips it: it asserts nothing, it draws.
//
// The whole app runs here, sidebar and router included, over an in-memory
// database: these are the screens a user sees. The study is the manual's
// (test/manual_screens.dart), plus a made-up repeat of it to compare with.
import 'dart:io';
import 'dart:typed_data';

import 'package:chronus/src/app/app.dart';
import 'package:chronus/src/app/router.dart';
import 'package:chronus/src/app/sidebar_width.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/database_providers.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/backup/application/backup_providers.dart';
import 'package:chronus/src/features/export/application/export_payload.dart';
import 'package:chronus/src/features/export/data/pdf_export.dart';
import 'package:chronus/src/features/studies/application/alert_sound.dart';
import 'package:chronus/src/l10n/generated/app_localizations_en.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'manual_screens.dart' show ManualFixture, loadScreenFonts, saveScreen;

final _outDir = Directory('docs/images');

/// The manual's study, under a name the sidebar has room for, and with no
/// maker's name on the machine.
Study _baseline(ManualFixture f) => f.study.copyWith(
  name: 'Baseline',
  machineWorkstation: const Value('CNC-2'),
);

/// The repeat study: the same operations after a made-up fixture change, timed
/// six times. One row per operation of the fixture, in its order, in ms.
const _repeatId = 'study-bracket-a-new-fixture';
const _repeatMs = [
  [31200, 30400, 32100, 31000, 30700, 31500],
  [104000, 105200, 103100, 104600, 103800, 104900],
  [126500, 125100, 127800, 126000, 127200, 125600],
  [21000, 22600, 20900, 23100, 21800, 22200],
  [46000, 51500, 43800, 49200, 47100, 44600],
  [87200, 88900, 86100, 88000, 87500, 86800],
  [40100, 41300, 39800, 40700, 40200, 41000],
];

Future<void> _seed(AppDatabase db, ManualFixture f) async {
  // The starter catalog and its subtypes make way for the fixture's own.
  await db.delete(db.catalogOperations).go();
  await db.delete(db.operationSubtypes).go();
  await db.batch((b) {
    b.insertAll(db.operationSubtypes, f.subtypes);
    b.insertAll(db.catalogOperations, f.catalog);
    b.insertAll(db.projects, f.projects);
    b.insertAll(db.studies, [
      _baseline(f),
      _baseline(f).copyWith(
        id: _repeatId,
        type: StudyType.samplingStudy,
        name: 'New fixture',
        performedAt: DateTime(2026, 8, 4, 9, 30),
        nextPassIndex: 6,
      ),
    ]);
    b.insertAll(db.studyOperations, [
      ...f.operations,
      for (final o in f.operations)
        o.copyWith(id: 'repeat-${o.id}', studyId: _repeatId),
    ]);
    b.insert(db.observations, f.observation);
    b.insertAll(db.operationInstances, f.instances);
    b.insertAll(db.operationTimeSegments, f.segments);
    b.insertAll(db.mediaAttachments, [
      for (final MapEntry(key: owner, value: count) in f.mediaCounts.entries)
        for (var i = 0; i < count; i++)
          MediaAttachment(
            id: '$owner-photo-$i',
            ownerType: MediaOwnerType.operationInstance,
            ownerId: owner,
            kind: MediaKind.photo,
            relativePath: 'photo-$i.jpg',
            createdAt: DateTime(2026),
          ),
    ]);

    for (var test = 0; test < _repeatMs.first.length; test++) {
      final at = DateTime(2026, 8, 4, 9, 30 + 15 * test);
      b.insert(
        db.observations,
        f.observation.copyWith(
          id: 'repeat-$test',
          studyId: _repeatId,
          sequenceIndex: test,
          performedAt: at,
        ),
      );
      var from = at.millisecondsSinceEpoch;
      for (final (i, op) in f.operations.indexed) {
        final id = 'repeat-$test-${op.id}';
        final to = from + _repeatMs[i][test];
        b.insert(
          db.operationInstances,
          OperationInstance(
            id: id,
            observationId: 'repeat-$test',
            studyOperationId: 'repeat-${op.id}',
            completedAt: DateTime.fromMillisecondsSinceEpoch(to),
            createdAt: at,
          ),
        );
        b.insert(
          db.operationTimeSegments,
          OperationTimeSegment(
            id: id,
            operationInstanceId: id,
            startAtMs: from,
            endAtMs: to,
            createdAt: at,
          ),
        );
        from = to;
      }
    }
  });
}

/// A window's chrome with nothing stored, so no picture depends on this PC.
class _DefaultChrome extends WindowChrome {
  @override
  Future<double?> sidebarWidth() async => null;

  @override
  Future<void> setSidebarWidth(double width) async {}
}

/// The 256 px image inside app_icon.ico, which its generator stores first and
/// as a PNG: the README's logo is the app's icon, not a second drawing of it.
Uint8List _iconPng() {
  final ico = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
  final entry = ByteData.sublistView(ico, 6);
  final length = entry.getUint32(8, Endian.little);
  final offset = entry.getUint32(12, Endian.little);
  return Uint8List.sublistView(ico, offset, offset + length);
}

/// The first page of the PDF that Export writes, over the same study.
///
/// Flutter can't draw a PDF here, so this one picture needs poppler's
/// `pdftoppm`. Without it the committed picture stays as it is.
Future<void> _exportedPage() async {
  final f = ManualFixture(false);
  await initializeDateFormatting('en');
  final pdf = File('build/samples/readme.pdf');
  await pdf.create(recursive: true);
  await pdf.writeAsBytes(
    await buildStudyPdf(
      StudyExportPayload(
        study: _baseline(f),
        report: f.report,
        photosByStudyOperationId: const {},
      ),
      AppLocalizationsEn(),
      localeName: 'en',
    ),
  );
  final out = '${_outDir.path}/export';
  final args = ['-png', '-singlefile', '-r', '150', pdf.path, out];
  try {
    final run = await Process.run('pdftoppm', args);
    // ignore: avoid_print
    print(run.exitCode == 0 ? '$out.png' : 'pdftoppm failed: ${run.stderr}');
  } on ProcessException {
    // ignore: avoid_print
    print('WARNING: no pdftoppm (poppler) here, so $out.png was not redrawn');
  }
}

void main() {
  testWidgets('render README pictures', (tester) async {
    await tester.runAsync(() async {
      await _outDir.create(recursive: true);
      await loadScreenFonts();
      await File('${_outDir.path}/logo.png').writeAsBytes(_iconPng());
      await _exportedPage();
    });
    // The banner of a debug build, which no user sees.
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);

    Future<void> settle() async {
      // pump, not pumpAndSettle: a running clock never settles.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(
      String name, {
      required String at,
      required Size size,
      ManualFixture? fixture,
    }) async {
      await tester.binding.setSurfaceSize(size);
      final db = AppDatabase(NativeDatabase.memory());
      await db.customStatement("UPDATE app_settings SET locale_code = 'en'");
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              windowChromeProvider.overrideWithValue(_DefaultChrome()),
              alertSoundsProvider.overrideWithValue(const SilentAlertSounds()),
              lastSnapshotProvider.overrideWith(
                (ref) async => DateTime(2026, 8, 4, 7, 30),
              ),
            ],
            child: const ChronusApp(),
          ),
        ),
      );
      await settle();
      // After launch: a timer already open at launch raises the prompt about a
      // run left timing.
      await _seed(db, fixture ?? ManualFixture(false));
      final app = ProviderScope.containerOf(
        tester.element(find.byType(ChronusApp)),
      );
      app.read(routerProvider).go(at);
      await settle();

      final file = File('${_outDir.path}/$name.png');
      await saveScreen(tester, key, file);
      // ignore: avoid_print
      print('${file.path}  ${size.width.toInt()}x${size.height.toInt()}');

      await tester.pumpWidget(const SizedBox());
      // Not awaited before the pump: closing waits for the queries' own timers,
      // which only a pump runs.
      final closed = db.close();
      await tester.pump(const Duration(seconds: 1));
      await closed;
    }

    final project = '/projects/${ManualFixture(false).projects.first.id}';
    final study = '$project/studies/${ManualFixture(false).study.id}';

    // Each size ends the picture between two sections, not across a line.
    await shot(
      'timing',
      at: study,
      size: const Size(1280, 800),
      fixture: ManualFixture.live(false),
    );
    await shot('report', at: '$study/report', size: const Size(1280, 632));
    await shot(
      'sampling',
      at: '$project/studies/$_repeatId/sampling-report',
      size: const Size(1080, 772),
    );
    await shot('compare', at: '$project/compare', size: const Size(1080, 632));
  });
}
