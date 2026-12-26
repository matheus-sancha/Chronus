import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/database/database.dart';
import '../data/database/enums.dart';
import '../features/backup/application/backup_providers.dart';
import '../features/projects/application/projects_providers.dart';
import '../features/studies/application/studies_providers.dart';
import '../features/studies/presentation/new_study.dart';
import '../l10n/generated/app_localizations.dart';
import 'chronus_mark.dart';

/// The app's one piece of navigation, beside every screen (DESIGN.md §12.1).
///
/// Top to bottom: the brand, the project switcher, that project's studies and
/// its comparison, and at the foot what belongs to no project: all projects,
/// the operation catalog, the study templates, Settings and the last backup.
/// With no project chosen, everything between the switcher and the foot is
/// left out, because all of it is about a project.
class Sidebar extends ConsumerWidget {
  const Sidebar({
    super.key,
    required this.location,
    required this.projectId,
    required this.navigationShell,
    this.onNavigate,
  });

  /// Where the user is, which decides the entry that is highlighted.
  final Uri location;

  /// The project the sidebar is about: the one in [location], or the one the
  /// user was last in when they went to a screen outside every project.
  final String? projectId;

  final StatefulNavigationShell navigationShell;

  /// Called before every navigation, so a drawer can close itself.
  final VoidCallback? onNavigate;

  /// The branches of the router, in its order (`router.dart`).
  static const _catalogBranch = 1;
  static const _templatesBranch = 2;
  static const _settingsBranch = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final projects = ref.watch(projectsListProvider).value ?? const <Project>[];
    Project? project;
    for (final p in projects) {
      if (p.id == projectId) project = p;
    }

    void go(String location) {
      onNavigate?.call();
      context.go(location);
    }

    // **The other screens keep their own place**, as the rail's destinations
    // did: going back to the catalog returns to the operation being edited,
    // and choosing it again from there goes to its top.
    void branch(int index) {
      onNavigate?.call();
      navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      );
    }

    final branchIndex = navigationShell.currentIndex;

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Brand(),
            _ProjectSwitcher(
              projects: projects,
              current: project,
              onSelected: (id) => go('/projects/$id'),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: project == null
                  ? const SizedBox.shrink()
                  : _ProjectPlaces(
                      project: project,
                      location: location,
                      onOpen: go,
                    ),
            ),
            SidebarEntry(
              label: l10n.navAllProjects,
              selected: location.path == '/projects',
              onTap: () => go('/projects'),
            ),
            SidebarEntry(
              label: l10n.navOperationCatalog,
              selected: branchIndex == _catalogBranch,
              onTap: () => branch(_catalogBranch),
            ),
            SidebarEntry(
              label: l10n.navStudyTemplates,
              selected: branchIndex == _templatesBranch,
              onTap: () => branch(_templatesBranch),
            ),
            SidebarEntry(
              label: l10n.navSettings,
              selected: branchIndex == _settingsBranch,
              onTap: () => branch(_settingsBranch),
            ),
            const SizedBox(height: 8),
            const _LastBackup(),
          ],
        ),
      ),
    );
  }
}

/// One line of the sidebar: a place to go, filled while it is where the user
/// is.
class SidebarEntry extends StatelessWidget {
  const SidebarEntry({
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
    this.selected = false,
    this.tooltip,
  });

  static const height = 36.0;

  final String label;

  /// A quiet word at the right, such as a study's type.
  final String? detail;

  /// Null when there is nowhere to go, which [tooltip] then explains.
  final VoidCallback? onTap;
  final bool selected;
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
    const corners = BorderRadius.all(Radius.circular(2));

    final entry = Material(
      color: selected ? scheme.surfaceContainerHighest : Colors.transparent,
      borderRadius: corners,
      child: InkWell(
        onTap: onTap,
        borderRadius: corners,
        child: Semantics(
          button: true,
          selected: selected,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: ink,
                        fontWeight: selected ? FontWeight.w600 : null,
                      ),
                    ),
                  ),
                  if (detail case final detail?) ...[
                    const SizedBox(width: 8),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = this.tooltip;
    return tooltip == null ? entry : Tooltip(message: tooltip, child: entry);
  }
}

/// The mark and the name.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 56,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: theme.colorScheme.onSurface),
        child: Row(
          children: [
            const SizedBox(width: 8),
            const ChronusMark(size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context).appTitle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The project the sidebar is about, and the way to choose another.
class _ProjectSwitcher extends StatelessWidget {
  const _ProjectSwitcher({
    required this.projects,
    required this.current,
    required this.onSelected,
  });

  final List<Project> projects;
  final Project? current;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final current = this.current;

    return PopupMenuButton<String>(
      tooltip: l10n.sidebarChooseProject,
      enabled: projects.isNotEmpty,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      itemBuilder: (context) => [
        for (final project in projects)
          CheckedPopupMenuItem(
            value: project.id,
            checked: project.id == current?.id,
            child: Text(project.name),
          ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: const BorderRadius.all(Radius.circular(2)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                current?.name ?? l10n.sidebarChooseProject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: current == null
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                ),
              ),
            ),
            Icon(Icons.expand_more, size: 18, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// The chosen project's studies and its comparison.
class _ProjectPlaces extends ConsumerWidget {
  const _ProjectPlaces({
    required this.project,
    required this.location,
    required this.onOpen,
  });

  final Project project;
  final Uri location;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final studies =
        ref.watch(studiesByProjectProvider(project.id)).value ??
        const <Study>[];

    // /projects/<id>/studies/<studyId>/… or /projects/<id>/compare
    final path = location.pathSegments;
    final here =
        path.length > 1 && path[0] == 'projects' && path[1] == project.id;
    final section = here && path.length > 2 ? path[2] : null;
    final openStudy = section == 'studies' && path.length > 3 ? path[3] : null;
    final base = '/projects/${project.id}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  l10n.sidebarStudies,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.studyNewTitle,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add),
              onPressed: () async {
                final study = await createStudy(context, ref, project.id);
                // Straight into the details form, as from the project's page;
                // `go` puts the study under it, so saving lands on the study.
                if (study != null) onOpen('$base/studies/${study.id}/edit');
              },
            ),
          ],
        ),
        // The studies scroll and the comparison below them does not: a project
        // with many studies must not push it out of the window.
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final study in studies)
                SidebarEntry(
                  label: study.name,
                  detail: switch (study.type) {
                    StudyType.timeStudy => l10n.sidebarStudyTypeTime,
                    StudyType.samplingStudy => l10n.sidebarStudyTypeSampling,
                  },
                  selected: study.id == openStudy,
                  onTap: () => onOpen('$base/studies/${study.id}'),
                ),
            ],
          ),
        ),
        const Divider(height: 24),
        SidebarEntry(
          label: l10n.compareAction,
          selected: section == 'compare',
          // Comparing a study with itself is not a thing (§4).
          onTap: studies.length > 1 ? () => onOpen('$base/compare') : null,
        ),
      ],
    );
  }
}

/// When the database was last copied, from the newest automatic snapshot
/// (DESIGN.md §10.5, §12.1). Nothing on a fresh install, which has none yet.
class _LastBackup extends ConsumerWidget {
  const _LastBackup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = ref.watch(lastSnapshotProvider).value;
    if (at == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final when = today
        ? material.formatTimeOfDay(
            TimeOfDay.fromDateTime(at),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          )
        : material.formatShortDate(at);
    final theme = Theme.of(context);
    return Tooltip(
      message: l10n.sidebarBackedUpTooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          l10n.sidebarBackedUp(when),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
