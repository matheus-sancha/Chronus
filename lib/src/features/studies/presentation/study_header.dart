import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../projects/application/projects_providers.dart';
import '../application/studies_providers.dart';
import '../application/timing_providers.dart';

/// The pages of a study, reached through [StudyHeader]'s tabs.
enum StudyTab { timing, report, sampling }

/// A study's one header row (DESIGN.md §12.3): where it is (project / study,
/// and the test when one is open), its tabs, then Edit study and the page's own
/// [actions] on the right.
///
/// **The tabs are routes, not screen state.** Each one goes to the location it
/// already had, so every page still deep-links and the diagnostics log still
/// records which one was open (§10.2).
///
/// | study | Timing | Report | Sampling |
/// |---|---|---|---|
/// | Time | the workspace | its report | — |
/// | Sampling, at study level | the test list | off: each test has its own | the aggregate report |
/// | Sampling, in a test | that test | that test's report | the aggregate report |
///
/// A Sampling Study's Report tab stays in place, switched off, outside a test
/// rather than coming and going: a tab row that changes length as you move
/// through it reads as the page losing something.
class StudyHeader extends ConsumerWidget implements PreferredSizeWidget {
  const StudyHeader({
    super.key,
    required this.projectId,
    required this.studyId,
    this.observationId,
    required this.tab,
    this.actions = const [],
  });

  final String projectId;
  final String studyId;

  /// The open test of a Sampling Study, if any.
  final String? observationId;
  final StudyTab tab;
  final List<Widget> actions;

  static const height = 56.0;

  /// Below this the header drops the path (DESIGN.md §12.3).
  static const narrowBelow = 640.0;

  @override
  Size get preferredSize => const Size.fromHeight(height + 1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final study = ref.watch(studyByIdProvider(studyId)).value;
    final project = ref.watch(projectByIdProvider(projectId)).value;
    final observationId = this.observationId;
    final test = observationId == null
        ? null
        : ref.watch(testProvider(observationId)).value;

    final base = '/projects/$projectId/studies/$studyId';
    final testBase = observationId == null
        ? null
        : '$base/tests/$observationId';
    final sampling = study?.type == StudyType.samplingStudy;

    final muted = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    final strong = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );

    // Every step yields room rather than overflowing; the names ellipsize.
    Widget separator() => Flexible(
      child: Text('  /  ', style: muted, maxLines: 1, softWrap: false),
    );
    final crumbs = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Crumb(
          label: project?.name ?? '',
          style: muted,
          onTap: () => context.go('/projects/$projectId'),
        ),
        separator(),
        _Crumb(
          label: study?.name ?? '',
          style: test == null ? strong : muted,
          // Back to the study's tests from inside one of them.
          onTap: test == null ? null : () => context.go(base),
        ),
        if (test != null) ...[
          separator(),
          _Crumb(label: l10n.testLabel(test.sequenceIndex + 1), style: strong),
        ],
      ],
    );

    final tabs = <Widget>[
      if (study != null) ...[
        _Tab(
          label: l10n.studyTabTiming,
          selected: tab == StudyTab.timing,
          onTap: () => context.go(testBase ?? base),
        ),
        _Tab(
          label: l10n.studyTabReport,
          selected: tab == StudyTab.report,
          onTap: !sampling
              ? () => context.go('$base/report')
              : testBase == null
              ? null
              : () => context.go('$testBase/report'),
          tooltip: sampling && testBase == null
              ? l10n.studyTabReportNeedsTest
              : null,
        ),
        if (sampling)
          _Tab(
            label: l10n.studyTabSampling,
            selected: tab == StudyTab.sampling,
            onTap: () => context.go('$base/sampling-report'),
          ),
      ],
    ];
    final trailing = <Widget>[
      TextButton(
        onPressed: study == null ? null : () => context.push('$base/edit'),
        child: Text(l10n.studyEditTitle),
      ),
      ...actions,
    ];

    return Material(
      color: scheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // A phone, or a narrow iPad window: the sidebar already says
                  // where this is, so the path goes and the rest scrolls rather
                  // than overflowing.
                  if (constraints.maxWidth < narrowBelow) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [...tabs, ...trailing]),
                    );
                  }
                  return Row(
                    children: [
                      // The path is the one flexible child here, so it takes
                      // the room it needs, the tabs follow it, and it shortens
                      // only once the row is full.
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(child: crumbs),
                            const SizedBox(width: 24),
                            ...tabs,
                          ],
                        ),
                      ),
                      ...trailing,
                    ],
                  );
                },
              ),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

/// One step of the path; a link when it has somewhere to go.
class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, required this.style, this.onTap});

  final String label;
  final TextStyle? style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final onTap = this.onTap;
    // Weighted above the separators, which are only ever a few pixels wide.
    if (onTap == null) return Flexible(flex: 10, child: text);
    return Flexible(
      flex: 10,
      child: Semantics(
        link: true,
        child: InkWell(onTap: onTap, child: text),
      ),
    );
  }
}

/// One tab: the label, underlined in ink while it is the open page.
class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final bool selected;

  /// Null when the page does not exist here, which [tooltip] explains.
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = onTap == null
        ? theme.disabledColor
        : selected
        ? scheme.onSurface
        : scheme.onSurfaceVariant;

    final tab = Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: InkWell(
        // Going to the page already open would only rebuild it.
        onTap: selected ? null : onTap,
        child: Container(
          height: StudyHeader.height,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: ink,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
    final tooltip = this.tooltip;
    return tooltip == null ? tab : Tooltip(message: tooltip, child: tab);
  }
}
