import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/tokens.dart';
import '../../../common/confirm_dialog.dart';
import '../../../common/duration_format.dart';
import '../../../common/duration_input.dart';
import '../../../common/page_layout.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/presentation/classification_labels.dart';
import '../../catalog/presentation/operation_fields.dart';
import '../../catalog/presentation/operation_picker.dart';
import '../../analysis/application/time_study_report_providers.dart';
import '../../diagnostics/presentation/feedback_dialog.dart';
import '../../export/presentation/export_button.dart';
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
import 'live_clock.dart';
import 'study_header.dart';
import 'test_list.dart';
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
      // The reports are tabs of this header now, not icons in it (§12.3).
      appBar: StudyHeader(
        projectId: projectId,
        studyId: studyId,
        tab: StudyTab.timing,
        actions: [
          if (studyAsync.value?.type == StudyType.timeStudy)
            _TimingExport(studyId: studyId),
          // A Sampling Study opens on its tests, whose main action is a new one.
          if (studyAsync.value?.type == StudyType.samplingStudy)
            NewTestButton(projectId: projectId, studyId: studyId),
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
          // nothing. The page's ⋯, as the project page has it (§12.6).
          RowMenu<String>(
            onSelected: (value) {
              final name = studyAsync.value?.name;
              switch (value) {
                case 'template' when name != null:
                  _saveAsTemplate(context, ref, name);
                case 'delete' when name != null:
                  _deleteStudy(context, ref, name);
                case 'feedback':
                  showFeedbackDialog(context);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'template',
                enabled: studyAsync.hasValue,
                child: Text(l10n.saveAsTemplateAction),
              ),
              PopupMenuItem(
                value: 'delete',
                enabled: studyAsync.hasValue,
                child: Text(l10n.actionDelete),
              ),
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
        // A Sampling Study opens on its tests; a Time Study has exactly one
        // and goes straight into it, because routing it through a list of one
        // would be ceremony (DESIGN.md §11.1).
        data: (study) => switch (study.type) {
          StudyType.samplingStudy =>
            TestList(
              projectId: projectId,
              studyId: studyId,
              targetTests: study.targetPasses,
            ),
          StudyType.timeStudy => _SingleTestWorkspace(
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

/// The Time Study path: find the study's one and only test, then time it.
///
/// The lookup is a formality — §11.1 guarantees the test exists — but it is
/// still a stream, so the first frame can arrive before it has emitted.
class _SingleTestWorkspace extends ConsumerWidget {
  const _SingleTestWorkspace({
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

/// One test of a Sampling Study, opened from the test list.
///
/// Its own screen rather than a mode of [StudyDetailScreen], so the study-level
/// actions (save as template, delete the study) stay on the study and the ones
/// here belong to the run: the shortcuts sheet and feedback, which §10.3 and
/// §10.7 both put where the timing happens. Its header names the test, and its
/// Report tab is that test's report (§12.3).
class TestWorkspaceScreen extends ConsumerWidget {
  const TestWorkspaceScreen({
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

    return Scaffold(
      appBar: StudyHeader(
        projectId: projectId,
        studyId: studyId,
        observationId: observationId,
        tab: StudyTab.timing,
        actions: [
          _TimingExport(studyId: studyId, observationId: observationId),
          IconButton(
            icon: const Icon(Icons.keyboard_outlined),
            tooltip: l10n.shortcutsTooltip,
            onPressed: () => showTimingShortcuts(context),
          ),
          RowMenu<String>(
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

/// Export on the Timing tab: the same report, built by the same provider, as
/// the Report tab exports (DESIGN.md §12.3), and offered on the same terms —
/// once something has been timed.
class _TimingExport extends ConsumerWidget {
  const _TimingExport({required this.studyId, this.observationId});

  final String studyId;

  /// The open test of a Sampling Study; null for a Time Study's only one.
  final String? observationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(timeStudyReportProvider(
        (studyId: studyId, observationId: observationId)));
    final study = data.study;
    if (study == null || data.report.totalWorkContentMs == 0) {
      return const SizedBox.shrink();
    }
    return ExportButton(study: study, report: data.report, timing: data.timing);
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

  /// The one test this workspace times. It never learns of any other.
  final String observationId;

  @override
  ConsumerState<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends ConsumerState<_Workspace> {
  /// Checks the pace alerts while anything runs. It never rebuilds anything:
  /// the figures that count are [LiveClock]s and repaint themselves, so the
  /// rows and the list stay as they were built (DESIGN.md §12.5).
  Timer? _alertTicker;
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

  /// The last built operation list, timing and "Now timing", so keyboard
  /// actions and alerts read exactly what the visible screen was built from.
  /// Safe because an action can only fire from user input, which is always
  /// after a build.
  List<StudyOperation> _ops = const [];
  Map<String, OperationTiming> _timingByOp = const {};
  NowTiming _now = const NowFinished();

  String get _studyId => widget.studyId;
  TimingRepository get _timing => ref.read(timingRepositoryProvider);
  StudyOperationRepository get _seq =>
      ref.read(studyOperationRepositoryProvider);

  /// The test every timing action on this screen is scoped to (DESIGN.md §11.1).
  ///
  /// Handed in rather than resolved here: a study always has at least one test,
  /// so whoever opened this screen already knows which one — the test list for a
  /// Sampling Study, the single test for a Time Study. The workspace itself has
  /// no notion that others exist, which is what keeps Phase 7 out of it.
  String get _observationId => widget.observationId;

  @override
  void initState() {
    super.initState();
    _alertTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_live) _evaluateAlerts();
    });
  }

  @override
  void dispose() {
    _alertTicker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ops = ref.watch(studyOperationsProvider(_studyId)).value ??
        const <StudyOperation>[];
    // No "is there a test yet" branch: there always is (DESIGN.md §11.1), and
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
    _now = nowTimingFor(ops: ops, timing: timing, pickedId: _selectedOpId);
    _live = timing.values.any((t) => t.state == OperationTimingState.running);

    // Playing a sound is a side effect, so it waits for the frame to finish
    // rather than happening during build. Between builds the ticker carries
    // on, so a crossing is heard on time without the screen rebuilding.
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluateAlerts());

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
          AddOperationIntent: CallbackAction<AddOperationIntent>(
              onInvoke: (_) => _addOperation()),
          ShowTimingShortcutsIntent: CallbackAction<ShowTimingShortcutsIntent>(
              onInvoke: (_) => showTimingShortcuts(context)),
        },
        // Autofocus, so the keys work on arrival: an analyst should not have to
        // click into the table before the one key they need does anything.
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) => _body(
              context,
              l10n,
              constraints.maxWidth,
              constraints.maxHeight,
              ops,
              timing,
              segments,
              subtypeById,
              mediaCounts,
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    double width,
    double height,
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing,
    List<OperationTimeSegment> segments,
    Map<String, OperationSubtype> subtypeById,
    Map<String, int> mediaCounts,
  ) {
    final columns = _Columns.forWidth(width);
    final gutter = width < _Columns.compactBelow ? 16.0 : 32.0;
    final timed = ops.where((o) => timing[o.id]?.isTimed ?? false).length;
    // Now timing and its buttons stay on screen at every height: the buttons
    // are how a user who does not know the keys times anything, so they must
    // never scroll away under the list. On a short window the panel is drawn
    // compact, and the figures and the table's header scroll with the list
    // instead, so the table keeps its room (DESIGN.md §12.5).
    final tall = height >= _fullNowAbove;
    final pinned = Padding(
      padding: EdgeInsets.fromLTRB(gutter, tall ? 24 : 12, gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tall) ...[
            _nowAndFigures(
                context, l10n, width - 2 * gutter, ops, timing, segments),
            const SizedBox(height: 20),
            _tableHeader(context, l10n, columns),
          ] else ...[
            _nowPanel(context, l10n, width - 2 * gutter, ops, timing,
                compact: true),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
    final scrolled = tall
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _figures(context, l10n, ops, timing, segments),
              const SizedBox(height: 12),
              _tableHeader(context, l10n, columns),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _subBar(context, l10n, width, timed, ops.length),
        if (ops.isEmpty)
          Expanded(child: Center(child: Text(l10n.sequenceEmpty)))
        else ...[
          pinned,
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              header: scrolled,
              padding: EdgeInsets.symmetric(horizontal: gutter),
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
                return _row(context, l10n, columns, i, op, t, subtypeById,
                    photoCount);
              },
            ),
          ),
        ],
        // Quiet, because it is not the view's main action; the key beside it
        // is what an analyst mid-run reaches for (DESIGN.md §12.5).
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter - 8, 8, gutter, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ExcludeFocus(
                child: TextButton.icon(
                  onPressed: _addOperation,
                  icon: const Icon(Icons.add, size: 18),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.addOperationTitle),
                      const SizedBox(width: 8),
                      _KeyCap(l10n.shortcutsKeyA),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The body height below which Now timing is drawn compact and the figures
  /// scroll with the list.
  static const _fullNowAbove = 640.0;

  /// Type, date, analyst and progress on the left; the keys on the right.
  Widget _subBar(BuildContext context, AppLocalizations l10n, double width,
      int timed, int total) {
    final theme = Theme.of(context);
    final style =
        theme.textTheme.bodySmall?.copyWith(color: Palette.inkMuted, fontSize: 13);
    final study = widget.study;
    final dateFmt = MaterialLocalizations.of(context);
    final facts = [
      studyTypeLabel(l10n, study.type),
      dateFmt.formatMediumDate(study.performedAt),
      if (study.analyst != null && study.analyst!.isNotEmpty) study.analyst!,
      if (total > 0) l10n.timedProgress(timed, total),
    ].join(' · ');
    final gutter = width < _Columns.compactBelow ? 16.0 : 24.0;

    return Container(
      height: 44,
      padding: EdgeInsets.symmetric(horizontal: gutter),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(facts,
                style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          // The keys an analyst needs without opening F1. Only where it fits
          // beside the facts, which matter more.
          if (width >= 900) ...[
            const SizedBox(width: 20),
            Text(l10n.workspaceShortcutsHint, style: style, maxLines: 1),
          ],
        ],
      ),
    );
  }

  // --- Now timing -------------------------------------------------------------

  /// The operation "Now timing" is about, and the keys `Enter` and `S` act on
  /// when no row is picked (DESIGN.md §10.7).
  String? get _nowId => switch (_now) {
        NowOne(:final studyOperationId) => studyOperationId,
        _ => null,
      };

  /// What `Enter` and `S` act on: the picked row, else the one under Now timing.
  String? get _keyTargetId => _selectedOpId ?? _nowId;

  /// Now timing beside the three figures on a wide window, above them on a
  /// narrower one, so the large time never has to shrink to make room.
  Widget _nowAndFigures(
    BuildContext context,
    AppLocalizations l10n,
    double width,
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing,
    List<OperationTimeSegment> segments,
  ) {
    final figures = _figures(context, l10n, ops, timing, segments);
    if (width >= 1100) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: _nowPanel(context, l10n, width - 432, ops, timing)),
          const SizedBox(width: 32),
          SizedBox(width: 400, child: figures),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _nowPanel(context, l10n, width, ops, timing),
        const SizedBox(height: 20),
        figures,
      ],
    );
  }

  Widget _nowPanel(
    BuildContext context,
    AppLocalizations l10n,
    double width,
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing, {
    bool compact = false,
  }) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: Palette.inkMuted);
    StudyOperation? find(String id) {
      for (final op in ops) {
        if (op.id == id) return op;
      }
      return null;
    }

    final (String label, StudyOperation? op, String? title) = switch (_now) {
      NowOne(:final studyOperationId) => (
          timing[studyOperationId]?.state == OperationTimingState.paused
              ? l10n.workspacePausedLabel
              : l10n.workspaceNowTiming,
          find(studyOperationId),
          null,
        ),
      NowNextUp(:final studyOperationId) =>
        (l10n.workspaceNextUp, find(studyOperationId), null),
      NowSeveral(:final count) =>
        (l10n.workspaceNowTiming, null, l10n.workspaceSeveralRunning(count)),
      NowFinished() => (l10n.workspaceNowTiming, null, l10n.workspaceAllTimed),
    };
    final t = op == null
        ? null
        : (timing[op.id] ??
            OperationTiming(instance: null, segments: const []));
    final running = t?.state == OperationTimingState.running;

    // Compact: the label and the name on one line, to leave the list room.
    final heading = compact
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(label, style: muted),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  op?.name ?? title!,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: muted),
              const SizedBox(height: 2),
              Text(
                op?.name ?? title!,
                style: theme.textTheme.titleLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          );
    if (op == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          heading,
          if (_now is NowSeveral) ...[
            SizedBox(height: compact ? 2 : 6),
            Text(l10n.workspaceSeveralRunningHint,
                style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      );
    }

    // The large time, and the pace under it, are the only parts of this panel
    // that change while it counts.
    final big = compact ? 40.0 : (width < 560 ? 64.0 : 96.0);
    final clock = LiveClock(
      key: const ValueKey('now-clock'),
      running: running,
      builder: (context, nowMs) {
        final elapsed = t!.actualMs(nowMs);
        final reference = op.referenceStandardMs;
        final pace = paceFor(elapsedMs: elapsed, referenceStandardMs: reference);
        final paceWord = switch (pace) {
          OperationPace.onTrack || null => l10n.paceOnTrack,
          OperationPace.approaching => l10n.paceApproaching,
          OperationPace.over => l10n.paceOver,
        };
        final time = Text(
          formatHmsd(elapsed ?? 0),
          maxLines: 1,
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: big,
            height: 1.05,
            letterSpacing: -0.03 * big,
            color: elapsed == null
                ? Palette.inkMuted
                : (paceColor(pace) ?? Palette.ink),
          ),
        );
        final paceLine = Text(
          reference == null
              ? l10n.workspaceNoExpected
              : elapsed == null
              ? '${l10n.colExpected} ${formatHmsd(reference)}'
              : l10n.workspaceExpectedPace(formatHmsd(reference), paceWord),
          maxLines: 1,
          style: muted?.copyWith(color: paceColor(pace)),
        );
        // Compact: the pace beside the time rather than under it.
        return compact
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [time, const SizedBox(width: 14), paceLine],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [time, const SizedBox(height: 4), paceLine],
              );
      },
    );

    // Scaled down only if it cannot fit at all (a phone in portrait); never
    // at a window's width with the real font.
    final fittedClock = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.bottomLeft,
      child: clock,
    );
    final buttons = ExcludeFocus(
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: _nowButtons(l10n, op, t!, height: compact ? 36 : 44),
      ),
    );
    if (compact) {
      // One line where it fits, the buttons wrapping under the time where it
      // does not; the time scales down only on a window too narrow for it.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          heading,
          const SizedBox(height: 4),
          Wrap(
            spacing: 32,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: fittedClock,
              ),
              buttons,
            ],
          ),
        ],
      );
    }
    final side = width >= 640;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading,
        const SizedBox(height: 6),
        if (side)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Room for the buttons is kept back, so a clock too wide for
              // the line scales down rather than pushing them off it.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width - 32 - 300),
                child: fittedClock,
              ),
              const SizedBox(width: 32),
              // Level with the large time's baseline, above the pace line.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 30),
                  child: buttons,
                ),
              ),
            ],
          )
        else ...[
          fittedClock,
          const SizedBox(height: 12),
          buttons,
        ],
      ],
    );
  }

  /// The panel's buttons, each with the key that does the same thing — shown
  /// only when that key would act on this operation, so a key cap never claims
  /// what the key would not do.
  List<Widget> _nowButtons(
      AppLocalizations l10n, StudyOperation op, OperationTiming t,
      {required double height}) {
    final keyHere = _keyTargetId == op.id;
    final lap = lapActionFor(ops: _ops, timing: _timingByOp);
    const pad = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18));
    Widget big(ButtonStyleButton button) =>
        SizedBox(height: height, child: button);
    Widget label(String text, String? key) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (key != null) ...[const SizedBox(width: 10), _KeyCap(key)],
          ],
        );

    switch (t.state) {
      case OperationTimingState.running:
        return [
          big(FilledButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _timing.stop(
                observationId: _observationId, studyOperationId: op.id),
            child: label(l10n.tooltipStop, keyHere ? l10n.shortcutsKeyS : null),
          )),
          big(OutlinedButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _timing.stopAndStartNext(
                observationId: _observationId, studyOperationId: op.id),
            child: label(
              l10n.actionNextOperation,
              lap is LapAdvance && lap.studyOperationId == op.id
                  ? l10n.shortcutsKeySpace
                  : null,
            ),
          )),
          big(TextButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _pause(op),
            child:
                label(l10n.tooltipPause, keyHere ? l10n.shortcutsKeyEnter : null),
          )),
        ];
      case OperationTimingState.paused:
        return [
          big(FilledButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _timing.start(
                observationId: _observationId, studyOperationId: op.id),
            child: label(
                l10n.tooltipResume, keyHere ? l10n.shortcutsKeyEnter : null),
          )),
          big(OutlinedButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _timing.stop(
                observationId: _observationId, studyOperationId: op.id),
            child: label(l10n.tooltipStop, keyHere ? l10n.shortcutsKeyS : null),
          )),
        ];
      case OperationTimingState.pending || OperationTimingState.done:
        return [
          big(FilledButton(
            style: const ButtonStyle(padding: pad),
            onPressed: () => _timing.start(
                observationId: _observationId, studyOperationId: op.id),
            child: label(
              l10n.tooltipStart,
              lap is LapStart && lap.studyOperationId == op.id
                  ? l10n.shortcutsKeySpace
                  : null,
            ),
          )),
        ];
    }
  }

  /// Total elapsed, Work content and Expected as plain figures between
  /// hairlines (DESIGN.md §3.5, §7.1).
  Widget _figures(
    BuildContext context,
    AppLocalizations l10n,
    List<StudyOperation> ops,
    Map<String, OperationTiming> timing,
    List<OperationTimeSegment> segments,
  ) {
    final expected = expectedTotal(ops);
    // Disclosed only when it would otherwise mislead: an operation without a
    // reference standard silently understates the plan.
    final coverage = expected.withReference < expected.total
        ? l10n.workspaceExpectedCoverage(expected.withReference, expected.total)
        : null;

    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Palette.line)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The wall-clock span. Deliberately not compared against the two
            // sums beside it — see DESIGN.md §3.5.
            Expanded(
              child: _Figure(
                first: true,
                label: l10n.reportTotalElapsed,
                value: LiveClock(
                  running: _live,
                  builder: (context, nowMs) =>
                      _figureText(context, formatHmsd(totalWallClockMs(segments, nowMs))),
                ),
              ),
            ),
            Expanded(
              child: _Figure(
                label: l10n.reportWorkContent,
                value: LiveClock(
                  running: _live,
                  builder: (context, nowMs) => _figureText(
                      context, formatHmsd(workContentMs(timing.values, nowMs))),
                ),
              ),
            ),
            Expanded(
              child: _Figure(
                label: l10n.colExpected,
                value: _figureText(
                  context,
                  expected.withReference == 0
                      ? '—'
                      : formatHmsd(expected.totalMs),
                ),
                footnote: coverage,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _figureText(BuildContext context, String text) => Text(
        text,
        maxLines: 1,
        style: Theme.of(context)
            .textTheme
            .headlineSmall
            ?.copyWith(fontSize: 22, height: 30 / 22),
      );

  // --- the table --------------------------------------------------------------

  Widget _tableHeader(
      BuildContext context, AppLocalizations l10n, _Columns columns) {
    final style = Theme.of(context)
        .textTheme
        .labelMedium
        ?.copyWith(color: Palette.inkMuted);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: Row(
        children: [
          const SizedBox(width: _Columns.lead),
          Expanded(child: Text(l10n.workspaceColOperation, style: style)),
          SizedBox(
            width: columns.expected,
            child: Text(l10n.colExpected,
                style: style, textAlign: TextAlign.end),
          ),
          SizedBox(
            width: columns.measured,
            child: Text(l10n.workspaceColMeasured,
                style: style, textAlign: TextAlign.end),
          ),
          SizedBox(width: columns.action + _Columns.menu),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    _Columns columns,
    int index,
    StudyOperation op,
    OperationTiming t,
    Map<String, OperationSubtype> subtypeById,
    int photoCount,
  ) {
    final theme = Theme.of(context);
    final running = t.state == OperationTimingState.running;
    final hasNote = t.instance?.notes?.isNotEmpty ?? false;
    final selected = op.id == _selectedOpId;
    final mutedSmall =
        theme.textTheme.bodySmall?.copyWith(color: Palette.inkMuted);

    return Container(
      key: ValueKey(op.id),
      decoration: BoxDecoration(
        // Running: raised onto the surface with an ink edge. Picked: the chosen
        // one of a set, which is what surface-2 is for (DESIGN.md §7.1).
        color: selected
            ? Palette.surface2
            : running
            ? Palette.surface1
            : null,
        border: Border(
          left: BorderSide(
            color: running ? Palette.ink : Colors.transparent,
            width: 3,
          ),
          bottom: const BorderSide(color: Palette.surface2),
        ),
      ),
      // Clicking a row picks it, so mouse and keyboard agree on what "the
      // picked row" is rather than each having its own idea. Translucent, so
      // the controls and the tappable time cell still receive their own taps.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _selectedOpId = op.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const SizedBox(
                  width: 24,
                  child: Icon(Icons.drag_indicator,
                      size: 18, color: Palette.line),
                ),
              ),
              SizedBox(
                width: _Columns.lead - 24,
                child: Center(child: _StateMark(state: t.state)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CategorySwatch(op.category),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(op.name,
                              style: theme.textTheme.bodyMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (hasNote)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Icon(Icons.sticky_note_2_outlined,
                                size: 15, color: Palette.inkMuted),
                          ),
                        if (photoCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_outlined,
                                    size: 15, color: Palette.inkMuted),
                                Text(' $photoCount', style: mutedSmall),
                              ],
                            ),
                          ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Text(
                        _subtitle(l10n, op, subtypeById),
                        style: mutedSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: columns.expected,
                child: Text(
                  op.referenceStandardMs != null
                      ? formatHmsd(op.referenceStandardMs!)
                      : '—',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: Palette.inkMuted),
                ),
              ),
              // Excluded from focus traversal deliberately. WidgetsApp maps
              // Space and Enter to activating the focused button, so a control
              // that kept focus after a click would turn the lap key into "press
              // Start again" — silently restarting an operation instead of
              // advancing the run. Everything on the timing path has its own
              // key; the row menu stays mouse-only.
              ExcludeFocus(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: columns.measured,
                      child: _measured(context, l10n, op, t),
                    ),
                    SizedBox(
                      width: columns.action,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _rowControls(l10n, op, t),
                      ),
                    ),
                    SizedBox(
                      width: _Columns.menu,
                      child: _menu(l10n, op, t),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The measured time, in danger once past Expected and in signal as it nears
  /// it (§3.6). Tapping it enters a time by hand, as before.
  Widget _measured(BuildContext context, AppLocalizations l10n,
      StudyOperation op, OperationTiming t) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => _editManual(op, t),
      borderRadius: Radii.all,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          LiveClock(
            running: t.state == OperationTimingState.running,
            builder: (context, nowMs) {
              final actual = t.actualMs(nowMs);
              if (actual == null) {
                return Text('—',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: Palette.inkMuted));
              }
              final pace = paceFor(
                elapsedMs: actual,
                referenceStandardMs: op.referenceStandardMs,
              );
              return Text(
                formatHmsd(actual),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: paceColor(pace) ?? Palette.ink,
                ),
              );
            },
          ),
          if (t.manualActualMs != null)
            Text(l10n.manualBadge,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: Palette.inkMuted)),
        ],
      ),
    );
  }

  /// The row's timing controls for its state, as icons with tooltips, on every
  /// row: the keys are for those who know them, and a user who does not needs
  /// to see what a row can do (DESIGN.md §12.5). Reset, the rare one, and the
  /// rest are in the row's menu.
  Widget _rowControls(
      AppLocalizations l10n, StudyOperation op, OperationTiming t) {
    final go = categoryColor(op.category);
    Widget icon(IconData icon, String tooltip, VoidCallback onPressed,
            {Color color = Palette.ink}) =>
        IconButton(
          icon: Icon(icon, size: 20, color: color),
          tooltip: tooltip,
          onPressed: onPressed,
          // Shrink-wrapped: the row stays as compact as it was without them.
          style: IconButton.styleFrom(
            fixedSize: const Size.square(_Columns.control),
            minimumSize: const Size.square(_Columns.control),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        );
    void start() =>
        _timing.start(observationId: _observationId, studyOperationId: op.id);
    void stop() =>
        _timing.stop(observationId: _observationId, studyOperationId: op.id);

    final controls = switch (t.state) {
      OperationTimingState.pending => [
          icon(Icons.play_arrow, l10n.tooltipStart, start, color: go),
        ],
      OperationTimingState.running => [
          icon(Icons.pause, l10n.tooltipPause, () => _pause(op)),
          icon(Icons.stop, l10n.tooltipStop, stop),
          icon(
            Icons.skip_next,
            l10n.tooltipStopNext,
            () => _timing.stopAndStartNext(
                observationId: _observationId, studyOperationId: op.id),
            color: go,
          ),
        ],
      OperationTimingState.paused => [
          icon(Icons.play_arrow, l10n.tooltipResume, start, color: go),
          icon(Icons.stop, l10n.tooltipStop, stop),
        ],
      OperationTimingState.done => [
          icon(Icons.play_arrow, l10n.actionContinueTiming, start, color: go),
          icon(Icons.replay, l10n.actionRetime, () => _retime(op, t)),
        ],
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, c) in controls.indexed) ...[
          if (i > 0) const SizedBox(width: _Columns.controlGap),
          c,
        ],
      ],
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

  /// The row's timing controls again, by state, with reset, which has no
  /// icon of its own; then what every row offers.
  Widget _menu(AppLocalizations l10n, StudyOperation op, OperationTiming t) {
    final timingItems = <(String, String)>[
      ...switch (t.state) {
        OperationTimingState.pending => const <(String, String)>[],
        OperationTimingState.running => [
            ('pause', l10n.tooltipPause),
            ('next', l10n.tooltipStopNext),
            ('reset', l10n.tooltipReset),
          ],
        OperationTimingState.paused => [
            ('stop', l10n.tooltipStop),
            ('reset', l10n.tooltipReset),
          ],
        OperationTimingState.done => [
            ('continue', l10n.actionContinueTiming),
            ('reset', l10n.tooltipReset),
          ],
      },
      ('manual', l10n.manualTimeTitle),
    ];
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_horiz, color: Palette.inkMuted),
      padding: EdgeInsets.zero,
      onSelected: (value) => switch (value) {
        'pause' => _pause(op),
        'next' => _timing.stopAndStartNext(
            observationId: _observationId, studyOperationId: op.id),
        'stop' => _timing.stop(
            observationId: _observationId, studyOperationId: op.id),
        'continue' => _timing.start(
            observationId: _observationId, studyOperationId: op.id),
        'reset' => _reset(op),
        'manual' => _editManual(op, t),
        'note' => _editNote(op, t.instance?.notes),
        'photos' => _openPhotos(op),
        'duplicate' => _seq.duplicate(op.id),
        'edit' => _editOperation(op),
        'delete' => _deleteOperation(op),
        _ => null,
      },
      itemBuilder: (_) => [
        for (final (value, text) in timingItems)
          PopupMenuItem(value: value, child: Text(text)),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'note', child: Text(l10n.noteAction)),
        PopupMenuItem(value: 'photos', child: Text(l10n.photosAction)),
        PopupMenuItem(value: 'duplicate', child: Text(l10n.actionDuplicate)),
        PopupMenuItem(value: 'edit', child: Text(l10n.actionEdit)),
        PopupMenuItem(value: 'delete', child: Text(l10n.actionDelete)),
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

  /// What `Enter` and `S` act on, or null after saying why there is nothing.
  StudyOperation? _keyTarget() {
    final id = _keyTargetId;
    if (id == null) {
      // Several timers and none picked: the same refusal as the lap key.
      if (_now is NowSeveral) _hint(AppLocalizations.of(context).lapAmbiguous);
      return null;
    }
    for (final op in _ops) {
      if (op.id == id) return op;
    }
    return null;
  }

  Future<void> _toggleSelected() async {
    final op = _keyTarget();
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
    final op = _keyTarget();
    if (op == null) return;
    final state = _timingByOp[op.id]?.state ?? OperationTimingState.pending;
    // Nothing to stop on an operation that never started — that would only mark
    // it complete with no measurement behind it.
    if (state == OperationTimingState.pending) return;
    await _timing.stop(
        observationId: _observationId, studyOperationId: op.id);
  }

  /// Sounds at most one cue per evaluation — "over" outranks "approaching" — so
  /// several operations crossing at once (the concurrency Chronus exists to
  /// capture) produces a single alert rather than a burst.
  ///
  /// Reads the last built operations and timing, at the current wall clock:
  /// the same pace the visible figures are drawn in, so what you see and what
  /// you hear can never disagree.
  void _evaluateAlerts() {
    if (!mounted) return;
    final now = DateTime.now().millisecondsSinceEpoch;

    OperationPace? loudest;
    for (final op in _ops) {
      final t = _timingByOp[op.id];
      final pace = paceFor(
        elapsedMs: t?.actualMs(now),
        referenceStandardMs: op.referenceStandardMs,
      );
      if (pace == null || pace == OperationPace.onTrack) continue;

      final announced = _announced[op.id];
      if (announced != null && announced.index >= pace.index) continue;
      // Latch every crossing, including the ones that pass silently below, so
      // a later resume cannot re-announce what was already announced.
      _announced[op.id] = pace;

      // Only a running operation alerts: a paused or finished one is not racing
      // anything, and its state is carried by the row colour instead.
      if (t?.state != OperationTimingState.running) continue;
      if (!_armed) continue;
      if (loudest == null || pace.index > loudest.index) loudest = pace;
    }
    _armed = true;

    if (loudest == null) return;
    if (ref.read(appSettingsProvider).value?.alertSoundsEnabled == false) return;
    ref.read(alertSoundsProvider).play(loudest);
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

  /// A finished operation timed again from zero: reset, a typed time cleared
  /// too, then started (DESIGN.md §12.5). Asked first, because the time it
  /// replaces is gone.
  Future<void> _retime(StudyOperation op, OperationTiming t) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.retimeConfirmTitle,
      message: l10n.retimeConfirmMessage(op.name),
      confirmLabel: l10n.retimeConfirmAction,
    );
    if (!confirmed) return;
    // A typed time would shadow the new measurement (§3.5), so a retime that
    // kept it would show the old figure under a running clock.
    if (t.manualActualMs != null) {
      await _timing.clearManualActual(
          observationId: _observationId, studyOperationId: op.id);
    }
    await _timing.reset(
        observationId: _observationId, studyOperationId: op.id);
    _announced.remove(op.id);
    await _timing.start(
        observationId: _observationId, studyOperationId: op.id);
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
          appBar: PageHeader(
            path: [
              HeaderStep(op == null
                  ? l10n.customOperationTitle
                  : l10n.catalogEditTitle),
            ],
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              FilledButton(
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

/// The widths of the table's fixed columns. The name takes what is left.
class _Columns {
  const _Columns(this.expected, this.measured, this.action);

  factory _Columns.forWidth(double width) => width < compactBelow
      ? const _Columns(64, 72, controls)
      : const _Columns(96, 104, controls + 16);

  /// Below this the workspace tightens its gutters and columns: a 900 px
  /// window with a wide sidebar, or a tablet (§2, §12.4).
  static const compactBelow = 720.0;

  /// Drag handle and state mark.
  static const lead = 52.0;
  static const menu = 40.0;

  /// A row's timing icon, and the space between two. The column holds the
  /// running row's three (pause, stop, stop and start next) at any width.
  static const control = 32.0;
  static const controlGap = 2.0;
  static const controls = 3 * control + 2 * controlGap + 4;

  final double expected;
  final double measured;
  final double action;
}

/// One of the three figures: a label over a plain number, divided from its
/// neighbours by a hairline rather than set on a card (DESIGN.md §7.1).
class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.footnote,
    this.first = false,
  });

  final String label;
  final Widget value;
  final String? footnote;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelMedium
        ?.copyWith(color: Palette.inkMuted, fontWeight: FontWeight.w400);
    return Container(
      padding: EdgeInsets.fromLTRB(first ? 0 : 18, 14, 12, 4),
      decoration: first
          ? null
          : const BoxDecoration(
              border: Border(left: BorderSide(color: Palette.line)),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: value,
          ),
          if (footnote != null) Text(footnote!, style: muted),
        ],
      ),
    );
  }
}

/// A key, drawn as a key cap beside the action it triggers.
class _KeyCap extends StatelessWidget {
  const _KeyCap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final color = DefaultTextStyle.of(context).style.color ?? Palette.ink;
    final faded = color.withValues(alpha: 0.6);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border.all(color: faded),
        borderRadius: Radii.all,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          height: 16 / 11,
          fontWeight: FontWeight.w400,
          color: faded,
        ),
      ),
    );
  }
}

/// A row's state: to do ·, running ●, paused ‖, done ✓. A state, so a dot or a
/// check; the category beside it is the square (DESIGN.md §7.1).
class _StateMark extends StatelessWidget {
  const _StateMark({required this.state});

  final OperationTimingState state;

  @override
  Widget build(BuildContext context) => switch (state) {
        OperationTimingState.pending => const SizedBox.square(
            dimension: 4,
            child: DecoratedBox(
              decoration:
                  BoxDecoration(color: Palette.inkMuted, shape: BoxShape.circle),
            ),
          ),
        OperationTimingState.running => const SizedBox.square(
            dimension: 10,
            child: DecoratedBox(
              decoration:
                  BoxDecoration(color: Palette.ink, shape: BoxShape.circle),
            ),
          ),
        OperationTimingState.paused =>
          const Icon(Icons.pause, size: 16, color: Palette.ink),
        OperationTimingState.done =>
          const Icon(Icons.check, size: 16, color: Palette.gain),
      };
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
                    leading: CategorySwatch(s.category, size: 10),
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
        decoration: InputDecoration(hintText: l10n.noteHint),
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
