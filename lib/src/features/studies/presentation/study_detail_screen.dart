import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../common/confirm_dialog.dart';
import '../../../common/duration_format.dart';
import '../../../common/duration_input.dart';
import '../../../common/stat_tile.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/presentation/classification_labels.dart';
import '../../catalog/presentation/operation_fields.dart';
import '../../catalog/presentation/operation_picker.dart';
import '../../diagnostics/presentation/feedback_dialog.dart';
import '../../media/application/media_providers.dart';
import '../../media/presentation/media_gallery.dart';
import '../../settings/application/settings_providers.dart';
import '../../templates/application/templates_providers.dart';
import '../application/alert_sound.dart';
import '../application/studies_providers.dart';
import '../application/timing_model.dart';
import '../application/timing_providers.dart';
import '../data/study_operation_repository.dart';
import '../data/timing_repository.dart';
import 'pass_list.dart';
import 'study_formatting.dart';
import 'timing_shortcuts.dart';

/// The study workspace: build the operation sequence and time it, all in one
/// place. Each row is an independent per-operation timer (start / pause / stop /
/// reset); several may run at once. See DESIGN.md §3.5.
class StudyDetailScreen extends ConsumerWidget {
  const StudyDetailScreen({
    super.key,
    required this.projectId,
    required this.studyId,
  });

  final String projectId;
  final String studyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final studyAsync = ref.watch(studyByIdProvider(studyId));

    return Scaffold(
      appBar: AppBar(
        title: Text(studyAsync.value?.name ?? ''),
        actions: [
          // Both study types report now; which report differs (§11.6).
          if (studyAsync.hasValue)
            IconButton(
              icon: const Icon(Icons.assessment_outlined),
              tooltip: studyAsync.value!.type == StudyType.samplingStudy
                  ? l10n.samplingReportTitle
                  : l10n.reportTitle,
              onPressed: () => context.push(
                studyAsync.value!.type == StudyType.samplingStudy
                    ? '/projects/$projectId/studies/$studyId/sampling-report'
                    : '/projects/$projectId/studies/$studyId/report',
              ),
            ),
          IconButton(
            icon: const Icon(Icons.bookmark_add_outlined),
            tooltip: l10n.saveAsTemplateAction,
            onPressed: studyAsync.hasValue
                ? () => _saveAsTemplate(context, ref, studyAsync.value!.name)
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: l10n.studyEditTitle,
            onPressed: studyAsync.hasValue
                ? () => context.push('/projects/$projectId/studies/$studyId/edit')
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.actionDelete,
            onPressed: studyAsync.hasValue
                ? () => _deleteStudy(context, ref, studyAsync.value!.name)
                : null,
          ),
          // What makes the F1 sheet discoverable. An overlay nobody knows to ask
          // for teaches nobody (DESIGN.md §10.7).
          IconButton(
            icon: const Icon(Icons.keyboard_outlined),
            tooltip: l10n.shortcutsTooltip,
            onPressed: () => showTimingShortcuts(context),
          ),
          // Feedback lives here, not only in Settings: friction is felt during a
          // run and forgotten by the time anyone opens Settings (DESIGN.md §10).
          // Timing is database-backed, so opening the dialog mid-run stops
          // nothing.
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'feedback') showFeedbackDialog(context);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'feedback',
                child: Text(l10n.feedbackAction),
              ),
            ],
          ),
        ],
      ),
      body: studyAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        // A Sampling Study opens on its passes; a Time Study has exactly one
        // and goes straight into it, because routing it through a list of one
        // would be ceremony (DESIGN.md §11.1).
        data: (study) => switch (study.type) {
          StudyType.samplingStudy =>
            PassList(
              projectId: projectId,
              studyId: studyId,
              targetPasses: study.targetPasses,
            ),
          StudyType.timeStudy => _SinglePassWorkspace(
              study: study,
              projectId: projectId,
              studyId: studyId,
            ),
        },
      ),
    );
  }

  Future<void> _saveAsTemplate(
      BuildContext context, WidgetRef ref, String studyName) async {
    final l10n = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _TemplateNameDialog(initial: studyName),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref
        .read(templateRepositoryProvider)
        .saveStudyAsTemplate(studyId: studyId, name: name.trim());
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.saveAsTemplateAction)),
      );
    }
  }

  Future<void> _deleteStudy(
      BuildContext context, WidgetRef ref, String name) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteStudyTitle,
      message: l10n.deleteStudyMessage(name),
    );
    if (!confirmed) return;
    await ref.read(studyRepositoryProvider).delete(studyId);
    if (context.mounted) context.pop();
  }
}

/// The Time Study path: find the study's one and only pass, then time it.
///
/// The lookup is a formality — §11.1 guarantees the pass exists — but it is
/// still a stream, so the first frame can arrive before it has emitted.
class _SinglePassWorkspace extends ConsumerWidget {
  const _SinglePassWorkspace({
    required this.study,
    required this.projectId,
    required this.studyId,
  });

  final Study study;
  final String projectId;
  final String studyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final observation = ref.watch(observationProvider(studyId)).value;
    if (observation == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _Workspace(
      study: study,
      projectId: projectId,
      studyId: studyId,
      observationId: observation.id,
    );
  }
}

/// One pass of a Sampling Study, opened from the pass list.
///
/// Its own screen rather than a mode of [StudyDetailScreen], so the study-level
/// actions (report, save as template, delete the study) stay on the study and
/// the ones here belong to the run: the shortcuts sheet and feedback, which
/// §10.3 and §10.7 both put where the timing happens.
class PassWorkspaceScreen extends ConsumerWidget {
  const PassWorkspaceScreen({
    super.key,
    required this.projectId,
    required this.studyId,
    required this.observationId,
  });

  final String projectId;
  final String studyId;
  final String observationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final studyAsync = ref.watch(studyByIdProvider(studyId));
    final passAsync = ref.watch(passProvider(observationId));
    final pass = passAsync.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(pass == null
            ? studyAsync.value?.name ?? ''
            : '${studyAsync.value?.name ?? ''} · '
                '${l10n.passLabel(pass.sequenceIndex + 1)}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.keyboard_outlined),
            tooltip: l10n.shortcutsTooltip,
            onPressed: () => showTimingShortcuts(context),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'feedback') showFeedbackDialog(context);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'feedback',
                child: Text(l10n.feedbackAction),
              ),
            ],
          ),
        ],
      ),
      body: studyAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (study) => _Workspace(
          study: study,
          projectId: projectId,
          studyId: studyId,
          observationId: observationId,
        ),
      ),
    );
  }
}

class _Workspace extends ConsumerStatefulWidget {
  const _Workspace({
    required this.study,
    required this.projectId,
    required this.studyId,
    required this.observationId,
  });

  final Study study;
  final String projectId;
  final String studyId;

  /// The one pass this workspace times. It never learns of any other.
  final String observationId;

  @override
  ConsumerState<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends ConsumerState<_Workspace> {
  Timer? _ticker;
  bool _live = false;

  /// Highest pace already announced per operation — the alert latch, so each
  /// operation sounds at most once for "approaching" and once for "over"
  /// however long it runs. Cleared only by reset (the one action that actually
  /// zeroes the clock); resuming a finished overrun stays silent, because the
  /// crossing already happened.
  final _announced = <String, OperationPace>{};

  /// False until the first evaluation has run. That first pass records the
  /// current paces without sounding, so re-entering the screen mid-run — back
  /// from the report, or after a relaunch — cannot produce a phantom beep for a
  /// crossing that happened while the widget was not mounted.
  bool _armed = false;

  /// The row the keyboard acts on, or null for none.
  ///
  /// Deliberately *not* Flutter's focus tree. Rows contain buttons, and letting
  /// focus land on one would mean Space and Enter activate that button instead
  /// of lapping — so the row controls are excluded from traversal and selection
  /// is tracked here instead (DESIGN.md §10.7).
  String? _selectedOpId;

  /// The last built operation list and timing, so keyboard actions read exactly
  /// what the visible rows were built from. Safe because an action can only fire
  /// from user input, which is always after a build.
  List<StudyOperation> _ops = const [];
  Map<String, OperationTiming> _timingByOp = const {};

  String get _studyId => widget.studyId;
  TimingRepository get _timing => ref.read(timingRepositoryProvider);
  StudyOperationRepository get _seq =>
      ref.read(studyOperationRepositoryProvider);

  /// The pass every timing action on this screen is scoped to (DESIGN.md §11.1).
  ///
  /// Handed in rather than resolved here: a study always has at least one pass,
  /// so whoever opened this screen already knows which one — the pass list for a
  /// Sampling Study, the single pass for a Time Study. The workspace itself has
  /// no notion that others exist, which is what keeps Phase 7 out of it.
  String get _observationId => widget.observationId;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_live && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ops = ref.watch(studyOperationsProvider(_studyId)).value ??
        const <StudyOperation>[];
    // No "is there a pass yet" branch: there always is (DESIGN.md §11.1), and
    // the caller resolved which one before this screen was built.
    final instances = ref.watch(operationInstancesProvider(_observationId)).value ??
        const <OperationInstance>[];
    final segments = ref.watch(operationSegmentsProvider(_observationId)).value ??
        const <OperationTimeSegment>[];
    final subtypes = ref.watch(subtypesProvider).value ?? const [];
    final subtypeById = {for (final s in subtypes) s.id: s};
    final mediaCounts =
        ref.watch(operationMediaCountsProvider).value ?? const <String, int>{};

    final timing = timingByOperation(instances: instances, segments: segments);
    _ops = ops;
    _timingByOp = timing;
    // An operation can be deleted from under the selection.
    if (_selectedOpId != null && !ops.any((o) => o.id == _selectedOpId)) {
      _selectedOpId = null;
    }
    _live = timing.values.any((t) => t.state == OperationTimingState.running);
    final now = DateTime.now().millisecondsSinceEpoch;
    final total = totalWallClockMs(segments, now);
    final timed = ops.where((o) => timing[o.id]?.isTimed ?? false).length;

    // One pace per operation, shared by the row colours and the alert engine so
    // that what you see and what you hear can never disagree.
    final paces = <String, OperationPace?>{
      for (final op in ops)
        op.id: paceFor(
          elapsedMs: timing[op.id]?.actualMs(now),
          referenceStandardMs: op.referenceStandardMs,
        ),
    };
    // Playing a sound is a side effect, so it waits for the frame to finish
    // rather than happening during build.
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _evaluateAlerts(ops, timing, paces));

    // Keys are bound here rather than app-wide, and inside the workspace rather
    // than above it: shortcuts resolve from the focused node upwards, so being
    // nearer than WidgetsApp's defaults is what makes Space mean "lap" instead of
    // "activate the focused button" (DESIGN.md §10.7).
    return Shortcuts(
      shortcuts: timingShortcuts,
      child: Actions(
        actions: {
          LapIntent: CallbackAction<LapIntent>(onInvoke: (_) => _lap()),
          MoveRowFocusIntent: CallbackAction<MoveRowFocusIntent>(
              onInvoke: (intent) => _moveSelection(intent.delta)),
          ToggleFocusedRowIntent: CallbackAction<ToggleFocusedRowIntent>(
              onInvoke: (_) => _toggleSelected()),
          StopFocusedRowIntent: CallbackAction<StopFocusedRowIntent>(
              onInvoke: (_) => _stopSelected()),
          ClearRowFocusIntent: CallbackAction<ClearRowFocusIntent>(
              onInvoke: (_) => setState(() => _selectedOpId = null)),
          ShowTimingShortcutsIntent: CallbackAction<ShowTimingShortcutsIntent>(
              onInvoke: (_) => showTimingShortcuts(context)),
        },
        // Autofocus, so the keys work on arrival: an analyst should not have to
        // click into the table before the one key they need does anything.
        child: Focus(
          autofocus: true,
          child: _body(context, l10n, ops, timing, subtypeById, mediaCounts,
              paces, total, now, timed),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing,
    Map<String, OperationSubtype> subtypeById,
    Map<String, int> mediaCounts,
    Map<String, OperationPace?> paces,
    int total,
    int now,
    int timed,
  ) {
    return Column(
      children: [
        _headerBar(context, l10n, total, workContentMs(timing.values, now),
            expectedTotal(ops)),
        if (ops.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.timedProgress(timed, ops.length),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ),
        const Divider(height: 1),
        Expanded(
          child: ops.isEmpty
              ? Center(child: Text(l10n.sequenceEmpty))
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: ops.length,
                  onReorderItem: (oldIndex, newIndex) {
                    final ids = ops.map((e) => e.id).toList();
                    final moved = ids.removeAt(oldIndex);
                    ids.insert(newIndex, moved);
                    _seq.reorder(ids);
                  },
                  itemBuilder: (context, i) {
                    final op = ops[i];
                    final t = timing[op.id] ??
                        OperationTiming(instance: null, segments: const []);
                    final photoCount = t.instance != null
                        ? (mediaCounts[t.instance!.id] ?? 0)
                        : 0;
                    return _row(context, l10n, i, op, t, subtypeById,
                        photoCount, paces[op.id]);
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _addOperation,
              icon: const Icon(Icons.add),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              label: Text(l10n.addOperationTitle),
            ),
          ),
        ),
      ],
    );
  }

  // --- keyboard control (DESIGN.md §10.7) -----------------------------------

  void _hint(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
    ));
  }

  /// The lap key: stop what is running, start the next thing, with no gap.
  ///
  /// With **two or more operations running it does nothing but say so.** Lapping
  /// is a sequential-flow action, and "the current operation" has no meaning
  /// under the concurrency this app exists to capture; guessing would mean
  /// stopping the wrong operator's timer, destroying evidence that cannot be
  /// recovered. Refusing is the only rule that can never do that — and it is what
  /// keeps a blind, eyes-off-screen press safe, because the one case that needs
  /// looking at the screen is the one case it declines to guess.
  Future<void> _lap() async {
    final l10n = AppLocalizations.of(context);
    switch (lapActionFor(ops: _ops, timing: _timingByOp)) {
      case LapAdvance(:final studyOperationId):
        _timing.stopAndStartNext(
            observationId: _observationId,
            studyOperationId: studyOperationId);
      case LapStart(:final studyOperationId):
        _timing.start(
            observationId: _observationId,
            studyOperationId: studyOperationId);
      case LapAmbiguous():
        _hint(l10n.lapAmbiguous);
      case LapNothing():
        _hint(l10n.lapNothingToStart);
    }
  }

  void _moveSelection(int delta) {
    if (_ops.isEmpty) return;
    final current = _ops.indexWhere((o) => o.id == _selectedOpId);
    // With nothing selected, arrive at the end the key points from.
    final next = current < 0
        ? (delta > 0 ? 0 : _ops.length - 1)
        : (current + delta).clamp(0, _ops.length - 1);
    setState(() => _selectedOpId = _ops[next].id);
  }

  StudyOperation? get _selected {
    for (final op in _ops) {
      if (op.id == _selectedOpId) return op;
    }
    return null;
  }

  Future<void> _toggleSelected() async {
    final op = _selected;
    if (op == null) return;
    final state = _timingByOp[op.id]?.state ?? OperationTimingState.pending;
    if (state == OperationTimingState.running) {
      // Routed through the same handler as the button, so the offer to log the
      // interruption appears whether you paused by key or by click.
      await _pause(op);
    } else {
      await _timing.start(
          observationId: _observationId, studyOperationId: op.id);
    }
  }

  Future<void> _stopSelected() async {
    final op = _selected;
    if (op == null) return;
    final state = _timingByOp[op.id]?.state ?? OperationTimingState.pending;
    // Nothing to stop on an operation that never started — that would only mark
    // it complete with no measurement behind it.
    if (state == OperationTimingState.pending) return;
    await _timing.stop(
        observationId: _observationId, studyOperationId: op.id);
  }

  /// Sounds at most one cue per frame — "over" outranks "approaching" — so
  /// several operations crossing at once (the concurrency Chronus exists to
  /// capture) produces a single alert rather than a burst.
  void _evaluateAlerts(
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing,
    Map<String, OperationPace?> paces,
  ) {
    if (!mounted) return;

    OperationPace? loudest;
    for (final op in ops) {
      final pace = paces[op.id];
      if (pace == null || pace == OperationPace.onTrack) continue;

      final announced = _announced[op.id];
      if (announced != null && announced.index >= pace.index) continue;
      // Latch every crossing, including the ones that pass silently below, so
      // a later resume cannot re-announce what was already announced.
      _announced[op.id] = pace;

      // Only a running operation alerts: a paused or finished one is not racing
      // anything, and its state is carried by the row colour instead.
      if (timing[op.id]?.state != OperationTimingState.running) continue;
      if (!_armed) continue;
      if (loudest == null || pace.index > loudest.index) loudest = pace;
    }
    _armed = true;

    if (loudest == null) return;
    if (ref.read(appSettingsProvider).value?.alertSoundsEnabled == false) return;
    ref.read(alertSoundsProvider).play(loudest);
  }

  Widget _headerBar(
    BuildContext context,
    AppLocalizations l10n,
    int totalMs,
    int workContent,
    ({int totalMs, int withReference, int total}) expected,
  ) {
    final dateFmt = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    // Disclosed only when it would otherwise mislead: an operation without a
    // reference standard silently understates the plan.
    final coverage = expected.withReference < expected.total
        ? l10n.workspaceExpectedCoverage(expected.withReference, expected.total)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      // Full width: the Column below shrink-wraps horizontally, and the
      // workspace Column above centres its children, which would float this.
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${studyTypeLabel(l10n, widget.study.type)} · '
              '${dateFmt.formatMediumDate(widget.study.performedAt)}'
              '${widget.study.analyst != null && widget.study.analyst!.isNotEmpty ? ' · ${widget.study.analyst}' : ''}',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                // The wall-clock span. Deliberately not compared against the
                // two sums beside it — see DESIGN.md §3.5.
                StatTile(
                  label: l10n.workspaceTotalLabel,
                  value: formatHmsd(totalMs),
                ),
                StatTile(
                  label: l10n.reportWorkContent,
                  value: formatHmsd(workContent),
                ),
                StatTile(
                  label: l10n.colExpected,
                  value: expected.withReference == 0
                      ? '—'
                      : formatHmsd(expected.totalMs),
                  footnote: coverage,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    int index,
    StudyOperation op,
    OperationTiming t,
    Map<String, OperationSubtype> subtypeById,
    int photoCount,
    OperationPace? pace,
  ) {
    final theme = Theme.of(context);
    final actual = t.actualMs();
    final isPending = t.state == OperationTimingState.pending;
    final hasNote = t.instance?.notes?.isNotEmpty ?? false;
    final selected = op.id == _selectedOpId;

    return Container(
      key: ValueKey(op.id),
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: selected
          ? BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              // A left bar as well as a tint: at arm's length on a bright
              // shop-floor screen, the tint alone is easy to miss.
              border: Border(
                left: BorderSide(color: theme.colorScheme.primary, width: 3),
              ),
            )
          : null,
      child: Opacity(
        opacity: isPending && !t.isTimed ? 0.65 : 1,
        // Clicking a row picks it, so mouse and keyboard agree on what "the
        // picked row" is rather than each having its own idea. Translucent, so
        // the controls and the tappable time cell still receive their own taps.
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _selectedOpId = op.id),
          child: Row(
            children: [
              ReorderableDragStartListener(
              index: index,
              child: Icon(Icons.drag_indicator,
                  color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(width: 4),
            _StateGlyph(state: t.state, category: op.category),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(op.name,
                            style: theme.textTheme.bodyLarge,
                            overflow: TextOverflow.ellipsis),
                      ),
                      if (hasNote)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(Icons.sticky_note_2_outlined,
                              size: 15, color: theme.colorScheme.onSurfaceVariant),
                        ),
                      if (photoCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_outlined,
                                  size: 15,
                                  color: theme.colorScheme.onSurfaceVariant),
                              Text(' $photoCount',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  Text(
                    _subtitle(l10n, op, subtypeById),
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 78,
              child: Text(
                op.referenceStandardMs != null
                    ? formatHmsd(op.referenceStandardMs!)
                    : '—',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            InkWell(
              onTap: () => _editManual(op, t),
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 92,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      actual != null ? formatHmsd(actual) : '—',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: paceColor(pace),
                        fontWeight:
                            pace == OperationPace.over ? FontWeight.bold : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (t.manualActualMs != null)
                      Text(l10n.manualBadge,
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary)),
                  ],
                ),
              ),
            ),
              // Excluded from focus traversal deliberately. WidgetsApp maps
              // Space and Enter to activating the focused button, so a control
              // that kept focus after a click would turn the lap key into "press
              // ▶ again" — silently restarting an operation instead of advancing
              // the run. Everything these offer has its own key, except reset and
              // the row menu, which stay mouse-only.
              ExcludeFocus(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _controls(l10n, op, t),
                    _menu(l10n, op, t.instance?.notes),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle(AppLocalizations l10n, StudyOperation op,
      Map<String, OperationSubtype> subtypeById) {
    final parts = <String>[categoryLabel(l10n, op.category)];
    final sub = op.subtypeId != null ? subtypeById[op.subtypeId] : null;
    if (sub != null) parts.add(subtypeName(l10n, sub));
    if (op.isUnplanned) parts.add(l10n.timingUnplannedTag);
    return parts.join(' · ');
  }

  Widget _iconBtn(IconData icon, String tooltip, VoidCallback onPressed,
      {Color? color}) {
    return IconButton(
      icon: Icon(icon, color: color),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      onPressed: onPressed,
    );
  }

  Widget _controls(AppLocalizations l10n, StudyOperation op, OperationTiming t) {
    final start = _iconBtn(Icons.play_arrow, l10n.tooltipStart,
        () async => _timing.start(
            observationId: _observationId, studyOperationId: op.id),
        color: categoryColor(op.category));
    final resume = _iconBtn(Icons.play_arrow, l10n.tooltipResume,
        () async => _timing.start(
            observationId: _observationId, studyOperationId: op.id),
        color: categoryColor(op.category));
    final pause = _iconBtn(
        Icons.pause, l10n.tooltipPause, () => _pause(op));
    final stop = _iconBtn(
        Icons.stop,
        l10n.tooltipStop,
        () async => _timing.stop(
            observationId: _observationId, studyOperationId: op.id));
    final stopNext = _iconBtn(Icons.skip_next, l10n.tooltipStopNext,
        () async => _timing.stopAndStartNext(
            observationId: _observationId, studyOperationId: op.id),
        color: categoryColor(op.category));
    final reset =
        _iconBtn(Icons.refresh, l10n.tooltipReset, () => _reset(op));

    final children = switch (t.state) {
      OperationTimingState.pending => [start],
      OperationTimingState.running => [pause, stop, stopNext, reset],
      OperationTimingState.paused => [resume, stop, reset],
      OperationTimingState.done => [resume, reset],
    };
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }

  Widget _menu(AppLocalizations l10n, StudyOperation op, String? note) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: (value) => switch (value) {
        'note' => _editNote(op, note),
        'photos' => _openPhotos(op),
        'duplicate' => _seq.duplicate(op.id),
        'edit' => _editOperation(op),
        'delete' => _deleteOperation(op),
        _ => null,
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'note', child: Text(l10n.noteAction)),
        PopupMenuItem(value: 'photos', child: Text(l10n.photosAction)),
        PopupMenuItem(value: 'duplicate', child: Text(l10n.actionDuplicate)),
        PopupMenuItem(value: 'edit', child: Text(l10n.actionEdit)),
        PopupMenuItem(value: 'delete', child: Text(l10n.actionDelete)),
      ],
    );
  }

  Future<void> _openPhotos(StudyOperation op) async {
    final instanceId = await _timing.ensureInstanceId(
        observationId: _observationId, studyOperationId: op.id);
    if (!mounted) return;
    await showMediaGallery(
      context,
      ownerType: MediaOwnerType.operationInstance,
      ownerId: instanceId,
      title: op.name,
    );
  }

  Future<void> _editNote(StudyOperation op, String? current) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: current),
    );
    if (text == null) return; // cancelled
    await _timing.setNote(
        observationId: _observationId,
        studyOperationId: op.id,
        note: text);
  }

  // --- actions --------------------------------------------------------------

  Future<void> _pause(StudyOperation op) async {
    final l10n = AppLocalizations.of(context);
    await _timing.pause(
        observationId: _observationId, studyOperationId: op.id);
    if (!mounted) return;
    final log = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.interruptionTitle),
        content: Text(l10n.interruptionMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.interruptionSkip),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.interruptionLog),
          ),
        ],
      ),
    );
    if (log != true || !mounted) return;
    final subtype = await showModalBottomSheet<OperationSubtype>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _UnplannedSheet(),
    );
    if (subtype == null) return;
    final newOp = await _seq.insertUnplannedAfter(
      studyId: _studyId,
      afterStudyOperationId: op.id,
      name: subtypeName(l10n, subtype),
      category: subtype.category,
      subtypeId: subtype.id,
    );
    await _timing.start(
        observationId: _observationId, studyOperationId: newOp.id);
  }

  Future<void> _reset(StudyOperation op) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.resetConfirmTitle,
      message: l10n.resetConfirmMessage(op.name),
    );
    if (!confirmed) return;
    await _timing.reset(
        observationId: _observationId, studyOperationId: op.id);
    // Reset is the only action that zeroes the clock, so it is the only one
    // that re-arms this operation's alerts.
    _announced.remove(op.id);
  }

  Future<void> _editManual(StudyOperation op, OperationTiming t) async {
    final result = await showDialog<_ManualResult>(
      context: context,
      builder: (_) => _ManualTimeDialog(
        initialMs: t.actualMs(),
        canClear: t.manualActualMs != null,
      ),
    );
    switch (result) {
      case _ManualSet(:final ms):
        await _timing.setManualActual(
            observationId: _observationId,
            studyOperationId: op.id,
            milliseconds: ms);
      case _ManualClear():
        await _timing.clearManualActual(
            observationId: _observationId, studyOperationId: op.id);
      case null:
        break;
    }
  }

  Future<void> _addOperation() async {
    final pick = await showOperationPicker(context);
    switch (pick) {
      case PickCatalog(:final operation):
        await _seq.addFromCatalog(studyId: _studyId, operation: operation);
      case PickCustom():
        if (mounted) await _editOperation(null);
      case null:
        break;
    }
  }

  /// Opens the shared operation editor. [op] null => add a custom operation.
  Future<void> _editOperation(StudyOperation? op) async {
    final l10n = AppLocalizations.of(context);
    final draft = OperationDraft(
      name: op?.name ?? '',
      category: op?.category ?? OperationCategory.productive,
      subtypeId: op?.subtypeId,
      referenceStandardMs: op?.referenceStandardMs,
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(op == null
                ? l10n.customOperationTitle
                : l10n.catalogEditTitle),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.actionSave),
              ),
            ],
          ),
          body: OperationFieldsForm(draft: draft),
        ),
      ),
    );
    if (saved == true && draft.name.isNotEmpty) {
      if (op == null) {
        await _seq.addCustom(
          studyId: _studyId,
          name: draft.name,
          category: draft.category,
          subtypeId: draft.subtypeId,
          referenceStandardMs: draft.referenceStandardMs,
        );
      } else {
        await _seq.update(
          id: op.id,
          name: draft.name,
          category: draft.category,
          subtypeId: draft.subtypeId,
          referenceStandardMs: draft.referenceStandardMs,
        );
      }
    }
    draft.dispose();
  }

  Future<void> _deleteOperation(StudyOperation op) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteOperationTitle,
      message: l10n.deleteOperationMessage(op.name),
    );
    if (!confirmed) return;
    await _seq.remove(op.id);
  }
}

/// Leading state indicator: pending ○ · running ● · paused ‖ · done ✓.
class _StateGlyph extends StatelessWidget {
  const _StateGlyph({required this.state, required this.category});

  final OperationTimingState state;
  final OperationCategory category;

  @override
  Widget build(BuildContext context) {
    final accent = categoryColor(category);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final (icon, color) = switch (state) {
      OperationTimingState.pending => (Icons.radio_button_unchecked, muted),
      OperationTimingState.running => (Icons.play_circle, accent),
      OperationTimingState.paused => (Icons.pause_circle, accent),
      OperationTimingState.done => (Icons.check_circle, accent),
    };
    return Icon(icon, color: color, size: 22);
  }
}

/// Bottom sheet of unproductive (waste) subtypes for a quick unplanned insert.
class _UnplannedSheet extends ConsumerWidget {
  const _UnplannedSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final subtypes = ref.watch(subtypesProvider).value ?? const [];
    final wastes = subtypes
        .where((s) => s.category == OperationCategory.unproductive)
        .toList();
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.timingInsertUnplannedTitle,
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final s in wastes)
                  ListTile(
                    leading:
                        Icon(Icons.circle, size: 14, color: categoryColor(s.category)),
                    title: Text(subtypeName(l10n, s)),
                    onTap: () => Navigator.of(context).pop(s),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

sealed class _ManualResult {}

class _ManualSet extends _ManualResult {
  _ManualSet(this.ms);
  final int ms;
}

class _ManualClear extends _ManualResult {}

/// Dialog to enter/override the actual time, or clear an existing override.
class _ManualTimeDialog extends StatefulWidget {
  const _ManualTimeDialog({required this.initialMs, required this.canClear});

  final int? initialMs;
  final bool canClear;

  @override
  State<_ManualTimeDialog> createState() => _ManualTimeDialogState();
}

class _ManualTimeDialogState extends State<_ManualTimeDialog> {
  int? _ms;

  @override
  void initState() {
    super.initState();
    _ms = widget.initialMs;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.manualTimeTitle),
      content: DurationInput(
        label: l10n.colActual,
        initialMs: widget.initialMs,
        onChanged: (ms) => _ms = ms,
      ),
      actions: [
        if (widget.canClear)
          TextButton(
            onPressed: () => Navigator.of(context).pop(_ManualClear()),
            child: Text(l10n.manualClear),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context)
              .pop(_ms == null ? _ManualClear() : _ManualSet(_ms!)),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Free-form note about one operation. Returns the text on save (empty clears
/// the note); returns null when cancelled.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String? initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.noteDialogTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: l10n.noteHint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Prompts for a template name (defaults to the study's name).
class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog({required this.initial});

  final String initial;

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.saveAsTemplateAction),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l10n.templateNameLabel),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
