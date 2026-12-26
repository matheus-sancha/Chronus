import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/tokens.dart';
import '../../../common/confirm_dialog.dart';
import '../../../common/page_layout.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../analysis/application/sampling_report.dart';
import '../application/timing_providers.dart';
import '../data/observation_repository.dart';
import 'study_formatting.dart';

/// The tests of a Sampling Study — the screen a sampling study opens on
/// (DESIGN.md §11.1).
///
/// Deliberately *not* a switcher inside the timing workspace. The workspace is
/// the one screen with real use behind it, and keeping the set of tests out of
/// it means Phase 7 changes nothing about how a run is timed: no test state, no
/// new keyboard semantics, and `lapActionFor` keeps its three outcomes.
///
/// The cost, named in §11.1 and accepted: a test boundary is a back-navigation
/// and a tap, at the moment the analyst has least attention to spare.
class TestList extends ConsumerWidget {
  const TestList({
    super.key,
    required this.projectId,
    required this.studyId,
    this.targetTests,
  });

  final String projectId;
  final String studyId;

  /// The study's target number of tests, or null for none (DESIGN.md §11.12).
  final int? targetTests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final testsAsync = ref.watch(testsProvider(studyId));

    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Palette.inkMuted,
      fontSize: 13,
    );

    return testsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('$error')),
      data: (tests) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The Timing tab's facts line: how far the study has come, and the
          // analyst's target beside it (DESIGN.md §12.5).
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Palette.line)),
            ),
            child: Row(
              children: [
                Text(
                  l10n.testTimedCount(
                    tests.where((p) => p.isComplete).length,
                    tests.length,
                  ),
                  style: muted,
                ),
                // Included tests, as the report's "tests taken" counts them,
                // so the two never disagree (§11.12).
                if (targetTests != null) ...[
                  Text('  ·  ', style: muted),
                  Flexible(
                    child: Text(
                      samplingTargetLabel(
                        l10n,
                        TestTarget(
                          tests: targetTests!,
                          taken: tests.where((p) => !p.isExcluded).length,
                        ),
                      ),
                      style: muted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: PageHeader.bodyPadding,
              itemCount: tests.length,
              itemBuilder: (context, i) => _TestRow(
                test: tests[i],
                onReport: () => context.push(
                  '/projects/$projectId/studies/$studyId'
                  '/tests/${tests[i].id}/report',
                ),
                // A study always keeps at least one test (§11.1), so the delete
                // action is offered only when there is something to fall back
                // on. The repository enforces this too — this only avoids
                // offering an action that would be refused.
                canDelete: tests.length > 1,
                onOpen: () => context.push(
                  '/projects/$projectId/studies/$studyId/tests/${tests[i].id}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// New test: the study's main action at study level, so it is the filled
/// button in the study's header rather than a bar at the foot of the list
/// (issue #34, DESIGN.md §12.6).
class NewTestButton extends ConsumerWidget {
  const NewTestButton({
    super.key,
    required this.projectId,
    required this.studyId,
  });

  final String projectId;
  final String studyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FilledButton(
        onPressed: () => _addTest(context, ref),
        child: Text(AppLocalizations.of(context).testAdd),
      );

  Future<void> _addTest(BuildContext context, WidgetRef ref) async {
    final test =
        await ref.read(observationRepositoryProvider).addTest(studyId);
    if (!context.mounted) return;
    // Straight into it: the analyst pressed "new test" because the operator is
    // already starting the next cycle.
    context.push('/projects/$projectId/studies/$studyId/tests/${test.id}');
  }
}

class _TestRow extends ConsumerWidget {
  const _TestRow({
    required this.test,
    required this.canDelete,
    required this.onOpen,
    required this.onReport,
  });

  final TestSummary test;
  final bool canDelete;
  final VoidCallback onOpen;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localeName = Localizations.localeOf(context).toString();
    final when = DateFormat.MMMd(localeName)
        .add_Hm()
        .format(test.observation.performedAt);

    return PageRow(
      onTap: onOpen,
      title: Row(
        children: [
          Text(l10n.testLabel(test.number)),
          if (test.isExcluded) ...[
            const SizedBox(width: 8),
            // A badge rather than strikethrough or a grey row: excluded is a
            // deliberate, reversible state, not a disabled one — the test is
            // still openable and still has its own report (§11.3).
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: Palette.line),
                borderRadius: Radii.all,
              ),
              child: Text(
                l10n.testExcludedBadge,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: Palette.inkMuted),
              ),
            ),
          ],
        ],
      ),
      subtitle: [
        when,
        if (test.isEmpty)
          l10n.testNothingTimed
        else
          l10n.testTimedCount(test.timedOperations, test.totalOperations),
        // The reason travels with the row, not just into the database: the
        // analyst reading this in a month is usually the one who needs telling.
        if (test.observation.exclusionReason != null)
          test.observation.exclusionReason!,
      ].join(' · '),
      trailing: [
        RowMenu<String>(
          onSelected: (value) => switch (value) {
            'report' => onReport(),
            'exclude' => _toggleExcluded(context, ref),
            'delete' => _delete(context, ref),
            _ => null,
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'report',
              // A test is a time study, so it gets the full Time Study report —
              // Gantt included. That is how an analyst explains an outlier
              // (what ran alongside it, where it paused) BEFORE excluding it.
              enabled: !test.isEmpty,
              child: Text(l10n.testReport),
            ),
            PopupMenuItem(
              value: 'exclude',
              child:
                  Text(test.isExcluded ? l10n.testInclude : l10n.testExclude),
            ),
            PopupMenuItem(
              value: 'delete',
              // Shown but disabled rather than hidden, so the reason can be
              // given. "Where did delete go?" is a worse experience than being
              // told that a test with measurements is excluded instead (§11.3).
              enabled: canDelete && test.isEmpty,
              child: Text(l10n.testDelete),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _toggleExcluded(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(observationRepositoryProvider);
    if (test.isExcluded) {
      await repository.setExcluded(test.id, excluded: false);
      return;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ExcludeDialog(testLabel: l10n.testLabel(test.number)),
    );
    if (reason == null) return; // cancelled
    await repository.setExcluded(test.id, excluded: true, reason: reason);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final label = l10n.testLabel(test.number);
    final confirmed = await confirmDelete(
      context,
      title: l10n.testDeleteConfirmTitle(label),
      message: l10n.testDeleteConfirmMessage,
    );
    if (!confirmed) return;
    final deleted =
        await ref.read(observationRepositoryProvider).deleteIfEmpty(test.id);
    if (deleted || !context.mounted) return;
    // The repository refused — it re-checks rather than trusting the menu, and
    // timing could have landed in this test while the dialog was open.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.testDeleteBlocked)),
    );
  }
}

/// Asks why, and treats "no reason" as a valid answer.
///
/// The reason is optional on purpose: requiring one would make the honest
/// answer ("it was obviously wrong") into a hurdle, and an analyst blocked by a
/// required field types a full stop.
class _ExcludeDialog extends StatefulWidget {
  const _ExcludeDialog({required this.testLabel});

  final String testLabel;

  @override
  State<_ExcludeDialog> createState() => _ExcludeDialogState();
}

class _ExcludeDialogState extends State<_ExcludeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.testExcludeTitle(widget.testLabel)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.testExcludeMessage),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.testExcludeReasonHint),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.testExclude),
        ),
      ],
    );
  }
}
