import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/backup/application/automatic_snapshot.dart';
import '../features/backup/application/backup_providers.dart';
import '../features/studies/presentation/orphaned_timing_prompt.dart';
import '../l10n/generated/app_localizations.dart';
import 'chronus_mark.dart';
import 'sidebar.dart';
import 'sidebar_width.dart';

/// The sidebar beside whichever screen is open (DESIGN.md §12).
///
/// Wide windows show the sidebar, resizable by dragging its right edge; below
/// [drawerBreakpoint] it folds into a drawer behind a menu button, which is
/// what a phone or a narrow iPad window gets. Branch state is preserved across
/// switches by go_router's [StatefulNavigationShell].
///
/// It also owns the once-per-launch check for timers left running (see
/// [promptForOrphanedTiming]) — not because startup checks belong in navigation
/// chrome, but because this is the outermost widget guaranteed to sit below a
/// Navigator, which `showDialog` requires.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.location,
  });

  final StatefulNavigationShell navigationShell;

  /// The location the router resolved, for the sidebar to say where that is.
  final Uri location;

  /// Below this the sidebar is a drawer. Windows never gets here: its window
  /// refuses to go under 900 px (§10.6).
  static const drawerBreakpoint = 720.0;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  /// The project the user was last in, so the sidebar keeps showing its studies
  /// while they visit the catalog or Settings.
  String? _lastProjectId;

  @override
  void initState() {
    super.initState();
    // After the first frame: the shell must be mounted and painted before a
    // dialog goes over it, or the analyst sees a question with no context.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      promptForOrphanedTiming(context, ref);
      // Unawaited on purpose, and after the prompt: a background copy must not
      // hold up the UI, and neither task depends on the other. The sidebar's
      // "last backup" is read again once it is done.
      takeStartupSnapshot(ref).then((_) {
        if (mounted) ref.invalidate(lastSnapshotProvider);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.location.pathSegments;
    if (path.length > 1 && path[0] == 'projects') _lastProjectId = path[1];

    Widget sidebar({VoidCallback? onNavigate}) => Sidebar(
      location: widget.location,
      projectId: _lastProjectId,
      navigationShell: widget.navigationShell,
      onNavigate: onNavigate,
    );

    final wide = MediaQuery.sizeOf(context).width >= AppShell.drawerBreakpoint;
    if (!wide) {
      return Scaffold(
        key: _scaffold,
        drawer: Drawer(
          width: SidebarWidth.initial,
          shape: const RoundedRectangleBorder(),
          child: SafeArea(
            child: sidebar(
              onNavigate: () => _scaffold.currentState?.closeDrawer(),
            ),
          ),
        ),
        body: Column(
          children: [
            _NarrowBar(onMenu: () => _scaffold.currentState?.openDrawer()),
            const Divider(height: 1),
            Expanded(child: widget.navigationShell),
          ],
        ),
      );
    }

    final width = ref.watch(sidebarWidthProvider);
    return Scaffold(
      body: Stack(
        children: [
          Row(
            children: [
              SizedBox(width: width, child: sidebar()),
              const VerticalDivider(width: 1),
              Expanded(child: widget.navigationShell),
            ],
          ),
          // Centred on the divider, and wider than it, so it can be grabbed
          // without hunting for a single pixel.
          Positioned(
            left: width - _SidebarEdge.grab / 2,
            top: 0,
            bottom: 0,
            width: _SidebarEdge.grab + 1,
            child: const _SidebarEdge(),
          ),
        ],
      ),
    );
  }
}

/// The sidebar's right edge: drag it to resize, double-click it to reset
/// (DESIGN.md §12.2).
class _SidebarEdge extends ConsumerStatefulWidget {
  const _SidebarEdge();

  /// How wide the area that takes the drag is.
  static const grab = 8.0;

  @override
  ConsumerState<_SidebarEdge> createState() => _SidebarEdgeState();
}

class _SidebarEdgeState extends ConsumerState<_SidebarEdge> {
  bool _hot = false;
  bool _dragging = false;
  double _startX = 0;
  double _startWidth = SidebarWidth.initial;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(sidebarWidthProvider.notifier);
    final lit = _hot || _dragging;
    return Tooltip(
      message: AppLocalizations.of(context).sidebarResize,
      waitDuration: const Duration(seconds: 1),
      child: Semantics(
        label: AppLocalizations.of(context).sidebarResize,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          onEnter: (_) => setState(() => _hot = true),
          onExit: (_) => setState(() => _hot = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Measured from where the pointer went down rather than summed from
            // each update, so a pointer that went past the clamp and came back
            // finds the edge under it again.
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (details) {
              _startX = details.globalPosition.dx;
              _startWidth = ref.read(sidebarWidthProvider);
              setState(() => _dragging = true);
            },
            onHorizontalDragUpdate: (details) => notifier.drag(
              _startWidth + details.globalPosition.dx - _startX,
            ),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              notifier.commit();
            },
            onDoubleTap: notifier.reset,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 2,
                color: lit
                    ? Theme.of(context).colorScheme.outline
                    : Colors.transparent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a narrow window shows above the screen instead of the sidebar.
class _NarrowBar extends StatelessWidget {
  const _NarrowBar({required this.onMenu});

  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
                icon: const Icon(Icons.menu),
                onPressed: onMenu,
              ),
              DefaultTextStyle.merge(
                style: TextStyle(color: theme.colorScheme.onSurface),
                child: const ChronusMark(size: 20),
              ),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context).appTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
