import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/app/tokens.dart';
import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/database_providers.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/projects/data/project_repository.dart';
import 'package:chronus/src/features/studies/application/alert_sound.dart';
import 'package:chronus/src/features/studies/application/timing_model.dart';
import 'package:chronus/src/features/studies/data/study_operation_repository.dart';
import 'package:chronus/src/features/studies/data/study_repository.dart';
import 'package:chronus/src/features/studies/data/timing_repository.dart';
import 'package:chronus/src/features/studies/presentation/live_clock.dart';
import 'package:chronus/src/features/studies/presentation/study_detail_screen.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Timing tab (DESIGN.md §12.5) over a real in-memory database: what is
/// under test is what the analyst sees and can reach, and that each control
/// drives the same timing engine it drove before the redesign.
void main() {
  late AppDatabase db;
  late TimingRepository timing;
  late String projectId, studyId, obsId;

  /// The operations' ids by name.
  late Map<String, String> ids;

  /// A Time Study whose operations are [ops] (name, reference standard), put
  /// into a state by [prepare].
  Future<void> seed(
    WidgetTester tester,
    List<(String, int?)> ops, {
    Future<void> Function()? prepare,
    StudyType type = StudyType.timeStudy,
  }) async {
    await tester.runAsync(() async {
      db = AppDatabase(NativeDatabase.memory());
      timing = TimingRepository(db);
      final sequence = StudyOperationRepository(db);
      final project = await ProjectRepository(db).create(name: 'Line 2');
      final study = await StudyRepository(db).create(
        projectId: project.id,
        name: 'Bracket baseline',
        type: type,
      );
      projectId = project.id;
      studyId = study.id;
      for (final (name, reference) in ops) {
        await sequence.addCustom(
          studyId: studyId,
          name: name,
          category: OperationCategory.productive,
          referenceStandardMs: reference,
        );
      }
      final rows = await sequence.watchByStudy(studyId).first;
      ids = {for (final op in rows) op.name: op.id};
      obsId = await timing.ensureObservationId(studyId);
      await prepare?.call();
    });
  }

  /// [name] has been running for [elapsed]. The engine stamps a start with the
  /// wall clock, so a run already under way is written directly.
  Future<void> runningFor(String name, Duration elapsed) async {
    final instanceId = await timing.ensureInstanceId(
      observationId: obsId,
      studyOperationId: ids[name]!,
    );
    await db
        .into(db.operationTimeSegments)
        .insert(
          OperationTimeSegmentsCompanion.insert(
            id: 'seg-$name',
            operationInstanceId: instanceId,
            startAtMs:
                DateTime.now().millisecondsSinceEpoch - elapsed.inMilliseconds,
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<void> typed(String name, int ms) => timing.setManualActual(
    observationId: obsId,
    studyOperationId: ids[name]!,
    milliseconds: ms,
  );

  /// Drift answers on real futures, so each step is let through for real and
  /// then drawn. pumpAndSettle cannot be used while a clock runs.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<Map<String, OperationTimingState>> statesNow(
    WidgetTester tester,
  ) async {
    late Map<String, OperationTiming> byOp;
    await tester.runAsync(() async {
      byOp = timingByOperation(
        instances: await timing.watchInstances(obsId).first,
        segments: await timing.watchSegments(obsId).first,
      );
    });
    return {
      for (final MapEntry(:key, :value) in ids.entries)
        key: byOp[value]?.state ?? OperationTimingState.pending,
    };
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    Size window = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          alertSoundsProvider.overrideWithValue(const SilentAlertSounds()),
        ],
        child: MaterialApp(
          theme: ChronusTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StudyDetailScreen(projectId: projectId, studyId: studyId),
        ),
      ),
    );
    await settle(tester);
  }

  /// Unmounts the screen so its streams and clocks stop before the database
  /// closes.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    await tester.runAsync(db.close);
  }

  Finder row(String name) => find.byKey(ValueKey<String>(ids[name]!));
  Finder inRow(String name, Finder f) =>
      find.descendant(of: row(name), matching: f);
  String nowClockText(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('now-clock')),
          matching: find.byType(Text),
        ),
      )
      .first
      .data!;

  testWidgets(
    'a running operation shows its name, the large time and Stop; Next '
    'moves to the next untimed operation',
    (tester) async {
      await seed(
        tester,
        [('Rough mill', 190000), ('Finish mill', 220000), ('Deburr', 80000)],
        prepare: () async {
          await runningFor('Rough mill', const Duration(seconds: 105));
          // Already has a time, so Next has to pass over it.
          await typed('Finish mill', 200000);
        },
      );
      await pumpScreen(tester);

      expect(find.text('Now timing'), findsOneWidget);
      // In Now timing and in its row.
      expect(find.text('Rough mill'), findsNWidgets(2));
      expect(nowClockText(tester), matches(RegExp(r'^1:4[5-9]\.\d$')));
      expect(find.text('Expected 3:10.0 · on pace'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Stop'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Next operation'));
      await settle(tester);

      expect(await statesNow(tester), {
        'Rough mill': OperationTimingState.done,
        'Finish mill': OperationTimingState.done,
        'Deburr': OperationTimingState.running,
      });
      expect(find.text('Deburr'), findsNWidgets(2));
      expect(find.text('Rough mill'), findsOneWidget);
      await done(tester);
    },
  );

  testWidgets(
    'Measured is drawn in danger when above Expected, and a typed time still '
    'says manual',
    (tester) async {
      await seed(
        tester,
        [('Load', 40000), ('Clamp', 40000)],
        prepare: () async {
          await typed('Load', 42000);
          await typed('Clamp', 30000);
        },
      );
      await pumpScreen(tester);

      Color? colorOf(String text) => tester
          .widget<Text>(
            find.descendant(
              of: find.byType(LiveClock),
              matching: find.text(text),
            ),
          )
          .style
          ?.color;
      expect(colorOf('42.0'), Palette.danger);
      // Under its standard: ink, so the red above means something.
      expect(colorOf('30.0'), Palette.ink);
      expect(inRow('Load', find.text('manual')), findsOneWidget);
      await done(tester);
    },
  );

  testWidgets('the list does not rebuild while the clock ticks', (
    tester,
  ) async {
    await seed(tester, [
      ('Rough mill', 190000),
      ('Deburr', 80000),
    ], prepare: () => runningFor('Rough mill', const Duration(seconds: 5)));
    await pumpScreen(tester);

    final rebuilt = <Widget>[];
    debugOnRebuildDirtyWidget = (element, _) => rebuilt.add(element.widget);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var i = 0; i < 10; i++) {
      await tester.pump(LiveClock.interval);
    }
    debugOnRebuildDirtyWidget = null;

    // The clocks did tick: without this, a list that never rebuilds would
    // pass because nothing rebuilt at all.
    expect(rebuilt.whereType<LiveClock>(), isNotEmpty);
    expect(rebuilt.whereType<ReorderableListView>(), isEmpty);
    expect(
      rebuilt.where((w) => ids.values.map(ValueKey.new).contains(w.key)),
      isEmpty,
    );
    await done(tester);
  });

  /// [name]'s timing buttons: its icon buttons but the ⋯ menu.
  Iterable<IconButton> buttonsIn(WidgetTester tester, String name) {
    final menu = tester
        .widgetList<IconButton>(
          inRow(
            name,
            find.descendant(
              of: find.byType(PopupMenuButton<String>),
              matching: find.byType(IconButton),
            ),
          ),
        )
        .toSet();
    return tester
        .widgetList<IconButton>(inRow(name, find.byType(IconButton)))
        .where((b) => !menu.contains(b));
  }

  /// The tooltips of [name]'s timing buttons, in order.
  List<String?> buttonsOf(WidgetTester tester, String name) => [
    for (final b in buttonsIn(tester, name)) b.tooltip,
  ];

  Future<void> tapInRow(WidgetTester tester, String name, String tooltip) async {
    await tester.tap(inRow(name, find.byTooltip(tooltip)));
    await settle(tester);
  }

  testWidgets('every row shows the timing buttons for its state', (
    tester,
  ) async {
    await seed(
      tester,
      [('Load', 40000), ('Rough mill', 190000), ('Clamp', 30000), ('Deburr', 80000)],
      prepare: () async {
        await typed('Load', 42000);
        await runningFor('Rough mill', const Duration(seconds: 5));
        await timing.start(observationId: obsId, studyOperationId: ids['Clamp']!);
        await timing.pause(observationId: obsId, studyOperationId: ids['Clamp']!);
      },
    );
    await pumpScreen(tester);

    // Visible on the row, not only in its menu or under a key: a user who does
    // not know the keys has to see what a row can do (DESIGN.md §12.5).
    expect(buttonsOf(tester, 'Rough mill'), [
      'Pause',
      'Stop',
      'Stop & start next',
    ]);
    expect(buttonsOf(tester, 'Clamp'), ['Resume', 'Stop']);
    expect(buttonsOf(tester, 'Load'), ['Continue timing', 'Retime']);
    expect(buttonsOf(tester, 'Deburr'), ['Start']);
    for (final name in ids.keys) {
      for (final button in buttonsIn(tester, name)) {
        expect(tester.getRect(find.byWidget(button)).height, 32, reason: name);
      }
    }
    await done(tester);
  });

  testWidgets('each row button drives its timing action', (tester) async {
    await seed(tester, [
      ('Load', 40000),
      ('Rough mill', 190000),
      ('Deburr', 80000),
    ]);
    await pumpScreen(tester);
    Future<OperationTimingState?> stateOf(String name) async =>
        (await statesNow(tester))[name];

    await tapInRow(tester, 'Load', 'Start');
    expect(await stateOf('Load'), OperationTimingState.running);

    // Pause asks whether to log the interruption, as it always has.
    await tapInRow(tester, 'Load', 'Pause');
    expect(find.text('Log interruption'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(await stateOf('Load'), OperationTimingState.paused);

    await tapInRow(tester, 'Load', 'Stop');
    expect(await stateOf('Load'), OperationTimingState.done);

    await tapInRow(tester, 'Load', 'Continue timing');
    expect(await stateOf('Load'), OperationTimingState.running);

    await tapInRow(tester, 'Load', 'Stop & start next');
    expect(await statesNow(tester), {
      'Load': OperationTimingState.done,
      'Rough mill': OperationTimingState.running,
      'Deburr': OperationTimingState.pending,
    });

    await tapInRow(tester, 'Rough mill', 'Stop');
    expect(await stateOf('Rough mill'), OperationTimingState.done);

    await tapInRow(tester, 'Load', 'Continue timing');
    await tapInRow(tester, 'Load', 'Pause');
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(await stateOf('Load'), OperationTimingState.paused);
    await tapInRow(tester, 'Load', 'Resume');
    expect(await stateOf('Load'), OperationTimingState.running);

    // Retime still asks first: the time it replaces is gone.
    await tapInRow(tester, 'Rough mill', 'Retime');
    expect(find.text('Retime operation'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Retime'));
    await settle(tester);
    expect(await stateOf('Rough mill'), OperationTimingState.running);
    await done(tester);
  });

  testWidgets('every row menu entry is still reachable', (tester) async {
    await seed(
      tester,
      [('Load', 40000), ('Rough mill', 190000), ('Deburr', 80000)],
      prepare: () async {
        await typed('Load', 42000);
        await runningFor('Rough mill', const Duration(seconds: 5));
      },
    );
    await pumpScreen(tester);

    // Reorder: every row keeps its drag handle.
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(3));

    Future<List<String>> menuOf(String name) async {
      await tester.tap(inRow(name, find.byIcon(Icons.more_horiz)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final items = [
        for (final item in tester.widgetList<PopupMenuItem<String>>(
          find.byType(PopupMenuItem<String>),
        ))
          item.value!,
      ];
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 400));
      return items;
    }

    const always = ['manual', 'note', 'photos', 'duplicate', 'edit', 'delete'];
    expect(await menuOf('Rough mill'), ['pause', 'next', 'reset', ...always]);
    expect(await menuOf('Load'), ['continue', 'reset', ...always]);
    expect(await menuOf('Deburr'), always);
    await done(tester);
  });

  testWidgets('Retime discards a typed time and times the operation again', (
    tester,
  ) async {
    await seed(tester, [('Load', 40000)], prepare: () => typed('Load', 42000));
    await pumpScreen(tester);

    await tapInRow(tester, 'Load', 'Retime');
    expect(find.text('Retime operation'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Retime'));
    await settle(tester);

    expect((await statesNow(tester))['Load'], OperationTimingState.running);
    expect(inRow('Load', find.text('manual')), findsNothing);
    expect(find.text('Now timing'), findsOneWidget);
    await done(tester);
  });

  testWidgets('with no row picked, S stops the operation under Now timing', (
    tester,
  ) async {
    await seed(tester, [
      ('Rough mill', 190000),
      ('Deburr', 80000),
    ], prepare: () => runningFor('Rough mill', const Duration(seconds: 5)));
    await pumpScreen(tester);
    // The key cap says so before the key is pressed.
    expect(
      find.descendant(
        of: find.widgetWithText(FilledButton, 'Stop'),
        matching: find.text('S'),
      ),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await settle(tester);

    expect((await statesNow(tester))['Rough mill'], OperationTimingState.done);
    await done(tester);
  });

  testWidgets('A opens the operation picker', (tester) async {
    await seed(tester, [('Load', 40000)]);
    await pumpScreen(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await settle(tester);

    expect(find.text('Search operations'), findsOneWidget);
    await done(tester);
  });

  testWidgets('lays out from a phone to a wide monitor without overflowing', (
    tester,
  ) async {
    await seed(
      tester,
      [('Load billet into fixture', 40000), ('Rough mill — face', 190000)],
      prepare: () async {
        await typed('Load billet into fixture', 42000);
        await runningFor('Rough mill — face', const Duration(minutes: 12));
      },
    );
    // A phone, the screen beside a 900 px window's widest sidebar, a laptop,
    // and a wide monitor; and a short window, where Now timing scrolls.
    for (final window in const [
      Size(400, 800),
      Size(500, 700),
      Size(1000, 760),
      Size(1920, 1080),
      Size(1200, 560),
    ]) {
      await pumpScreen(tester, window: window);
      expect(tester.takeException(), isNull, reason: '$window');
      expect(find.text('Now timing'), findsOneWidget, reason: '$window');
    }
    await done(tester);
  });

  testWidgets(
    'on a short window Now timing and its buttons stay on screen while the '
    'list scrolls',
    (tester) async {
      final names = [for (var i = 1; i <= 24; i++) 'Step $i'];
      await seed(tester, [
        for (final name in names) (name, 30000),
      ], prepare: () => runningFor('Step 1', const Duration(seconds: 5)));

      for (final window in const [Size(1200, 600), Size(800, 600)]) {
        await pumpScreen(tester, window: window);
        expect(tester.takeException(), isNull, reason: '$window');
        Finder button(Type type, String text) =>
            find.widgetWithText(type, text).hitTestable();

        await tester.drag(
          find.byType(ReorderableListView),
          const Offset(0, -3000),
        );
        await settle(tester);
        // The list did scroll to its end...
        expect(find.text('Step 24').hitTestable(), findsOneWidget);
        expect(find.byKey(ValueKey<String>(ids['Step 1']!)).hitTestable(),
            findsNothing);
        // ...and the panel and its buttons did not go with it.
        expect(find.text('Now timing').hitTestable(), findsOneWidget,
            reason: '$window');
        expect(button(FilledButton, 'Stop'), findsOneWidget, reason: '$window');
        expect(button(TextButton, 'Pause'), findsOneWidget, reason: '$window');
        expect(button(OutlinedButton, 'Next operation'), findsOneWidget,
            reason: '$window');
      }

      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Next operation').hitTestable(),
      );
      await settle(tester);
      final states = await statesNow(tester);
      expect(states['Step 1'], OperationTimingState.done);
      expect(states['Step 2'], OperationTimingState.running);
      await done(tester);
    },
  );

  testWidgets('Export is on the Timing tab once something is timed', (
    tester,
  ) async {
    await seed(tester, [('Load', 40000)]);
    await pumpScreen(tester);
    // Same terms as the Report tab: nothing timed, nothing to export.
    expect(find.text('Export'), findsNothing);

    await tester.runAsync(() => typed('Load', 42000));
    await settle(tester);
    expect(find.text('Export'), findsOneWidget);
    await done(tester);
  });

  // New test is the Sampling Study's main action, in the study header since
  // #34 (§12.6); a Time Study is one test and has no second to start.
  testWidgets('New test is in a Sampling Study\'s header only', (
    tester,
  ) async {
    await seed(tester, [('Load', 40000)]);
    await pumpScreen(tester);
    expect(find.text('Edit study'), findsOneWidget); // the header is drawn
    expect(find.widgetWithText(FilledButton, 'New test'), findsNothing);
    await done(tester);

    await seed(tester, [('Load', 40000)], type: StudyType.samplingStudy);
    await pumpScreen(tester);
    expect(find.widgetWithText(FilledButton, 'New test'), findsOneWidget);
    await done(tester);
  });
}
