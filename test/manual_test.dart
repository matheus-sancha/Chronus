import 'dart:io';

import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/database_providers.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/diagnostics/application/diagnostics.dart';
import 'package:chronus/src/features/diagnostics/data/diagnostics_log.dart';
import 'package:chronus/src/features/settings/application/manual.dart';
import 'package:chronus/src/features/settings/application/settings_providers.dart';
import 'package:chronus/src/features/settings/presentation/settings_screen.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('manualFile', () {
    // Wherever the zip was unzipped: the manual sits beside chronus.exe.
    final exe = p.join('installs', 'chronus-2026-12-25', 'chronus.exe');
    final besideExe = p.join('installs', 'chronus-2026-12-25');

    test('pt-BR opens the Portuguese manual', () {
      final file = manualFile(const Locale('pt', 'BR'), executablePath: exe);
      expect(file.path, p.join(besideExe, 'MANUAL-pt.html'));
    });

    test('English opens the English manual', () {
      final file = manualFile(const Locale('en'), executablePath: exe);
      expect(file.path, p.join(besideExe, 'MANUAL-en.html'));
    });

    test('Spanish opens the English manual: there is no Spanish one', () {
      final file = manualFile(const Locale('es'), executablePath: exe);
      expect(file.path, p.join(besideExe, 'MANUAL-en.html'));
    });
  });

  group('Settings → Manual', () {
    // An empty folder standing in for one where the zip lost its manuals, or
    // for the build folder under `flutter run`, which never had them.
    late Directory emptyInstall;

    setUp(() {
      emptyInstall = Directory.systemTemp.createTempSync('chronus_manual_');
    });

    tearDown(() => emptyInstall.deleteSync(recursive: true));

    Future<void> pumpSettings(WidgetTester tester) async {
      final settings = AppSetting(
        id: 0,
        timeUnit: TimeUnit.seconds,
        alertSoundsEnabled: true,
        updatedAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWith((ref) {
              final db = AppDatabase(NativeDatabase.memory());
              ref.onDispose(db.close);
              return db;
            }),
            appSettingsProvider.overrideWith((ref) => Stream.value(settings)),
            executablePathProvider.overrideWithValue(
              p.join(emptyInstall.path, 'chronus.exe'),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'is listed on Windows',
      (tester) async {
        await pumpSettings(tester);
        expect(find.text('Manual'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'is hidden on iOS, which bundles no manual yet',
      (tester) async {
        await pumpSettings(tester);
        expect(find.text('Manual'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'says the manual is missing instead of failing silently',
      (tester) async {
        final logDir = Directory(p.join(emptyInstall.path, 'appdata'))
          ..createSync();
        final log = await DiagnosticsLog.open(logDir);
        Diag.installForTest(log);
        addTearDown(() => Diag.installForTest(null));
        await pumpSettings(tester);

        await tester.tap(find.text('Manual'));
        await tester.pump();

        final expected = p.join(emptyInstall.path, 'MANUAL-en.html');
        expect(find.text('Manual not found: $expected'), findsOneWidget);

        // The log's append is real file I/O started inside fake async: let the
        // real event loop run it, then pump so its continuation lands.
        var logged = '';
        for (var i = 0; i < 20 && !logged.contains('manual.missing'); i++) {
          logged = (await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return log.file.existsSync() ? log.file.readAsStringSync() : '';
          }))!;
          await tester.pump();
        }
        expect(logged, contains('manual.missing $expected'));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });
}
