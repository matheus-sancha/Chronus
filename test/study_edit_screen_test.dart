import 'package:chronus/src/data/database/database.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/projects/application/projects_providers.dart';
import 'package:chronus/src/features/studies/application/studies_providers.dart';
import 'package:chronus/src/features/studies/data/study_repository.dart';
import 'package:chronus/src/features/studies/presentation/study_edit_screen.dart';
import 'package:chronus/src/l10n/generated/app_localizations.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The target number of tests as the analyst edits it (DESIGN.md §11.12):
/// beside the criteria, blank for none, and what is typed is what is saved.
void main() {
  // Never queried: the repository's only write is recorded below instead.
  final unusedDb = AppDatabase(NativeDatabase.memory());
  tearDownAll(() => unusedDb.close());

  Study study({int? targetTests}) => Study(
    id: 'study-1',
    projectId: 'p1',
    type: StudyType.samplingStudy,
    name: 'Bracket weld',
    performedAt: DateTime(2026, 7, 27),
    confidenceLevel: 0.95,
    relativePrecision: 0.05,
    nextPassIndex: 1,
    targetPasses: targetTests,
    createdAt: DateTime(2026, 7, 27),
    updatedAt: DateTime(2026, 7, 27),
  );

  Future<_RecordingRepository> pump(WidgetTester tester, Study study) async {
    final repository = _RecordingRepository(unusedDb);
    final router = GoRouter(
      initialLocation: '/edit',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const SizedBox.shrink(),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (_, _) =>
                  const StudyEditScreen(projectId: 'p1', studyId: 'study-1'),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studyRepositoryProvider.overrideWithValue(repository),
          studyByIdProvider(
            'study-1',
          ).overrideWith((ref) => Stream.value(study)),
          processTypeOptionsProvider.overrideWith((ref) => Stream.value([])),
          // The header names the project the study is in.
          projectByIdProvider('p1').overrideWith(
            (ref) => Stream.value(
              Project(
                id: 'p1',
                name: 'Line 2',
                createdAt: DateTime(2026, 7, 27),
                updatedAt: DateTime(2026, 7, 27),
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  Finder targetField() =>
      find.widgetWithText(TextFormField, 'Target number of tests');

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('a typed target is saved', (tester) async {
    final repository = await pump(tester, study());
    await tester.enterText(targetField(), '5');
    await save(tester);
    expect(repository.saved!.targetPasses, const Value(5));
  });

  testWidgets('blank saves no target, clearing one that was set', (
    tester,
  ) async {
    final repository = await pump(tester, study(targetTests: 8));
    expect(find.text('8'), findsOneWidget); // hydrated from the study
    await tester.enterText(targetField(), '');
    await save(tester);
    expect(repository.saved!.targetPasses, const Value<int?>(null));
  });

  testWidgets('zero or a fraction is refused, and nothing is saved', (
    tester,
  ) async {
    final repository = await pump(tester, study());
    for (final bad in ['0', '2.5', '-3']) {
      await tester.enterText(targetField(), bad);
      await save(tester);
      expect(find.text('Enter a whole number of 1 or more'), findsOneWidget);
    }
    expect(repository.saved, isNull);
  });
}

class _RecordingRepository extends StudyRepository {
  _RecordingRepository(super.db);

  StudiesCompanion? saved;

  @override
  Future<void> update(String id, StudiesCompanion changes) async {
    saved = changes;
  }
}
