/// How wide the sidebar is, across every navigation and every launch
/// (DESIGN.md §12.2).
///
/// **In `window.json`, not in `AppSettings`**, for the reason §10.6 gives for the
/// window's own frame: it is window chrome rather than domain state, and a
/// column for it would be a schema migration for a drag handle.
///
/// **Optimistic.** A drag moves the edge at once and the width is written when
/// the drag ends; a write that fails leaves the sidebar where the user put it
/// for this session, and the diagnostics log has the error.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'window_file.dart';

part 'sidebar_width.g.dart';

/// The sidebar's entry in [WindowFile].
class WindowChrome {
  WindowChrome([WindowFile? file]) : _file = file ?? WindowFile();

  final WindowFile _file;

  static const _sidebarWidthKey = 'sidebarWidth';

  /// The stored width, or null when there is none or it is not a usable number.
  ///
  /// Type-tested rather than cast, like the frame beside it: the file is plain
  /// text in a folder users are told to open, so a hand-edited value has to be
  /// rejected, not thrown on.
  Future<double?> sidebarWidth() async {
    final value = (await _file.read())[_sidebarWidthKey];
    if (value is! num || !value.isFinite) return null;
    return value.toDouble();
  }

  Future<void> setSidebarWidth(double width) =>
      _file.merge({_sidebarWidthKey: width});
}

@Riverpod(keepAlive: true)
WindowChrome windowChrome(Ref ref) => WindowChrome();

@Riverpod(keepAlive: true)
class SidebarWidth extends _$SidebarWidth {
  /// Room for "Operation catalog" and a study's type beside its name.
  static const min = 200.0;

  /// Past this the sidebar takes room the timing table needs at the 900 px
  /// minimum window (§10.6).
  static const max = 400.0;

  /// What a first run shows, and what a double-click on the edge goes back to.
  static const initial = 240.0;

  static double clamp(double width) => width.clamp(min, max).toDouble();

  /// Set once the user has moved the edge, so a stored width that arrives late
  /// cannot undo a drag made before it.
  bool _moved = false;

  /// Starts at [initial] and corrects itself once the file has been read.
  ///
  /// **Not an `AsyncValue`**, because the shell's layout has to be decided on
  /// the first frame. A sidebar that settles a few pixels on the first frame is
  /// a smaller wrong than a shell with no sidebar while a file is read.
  @override
  double build() {
    unawaited(
      ref.watch(windowChromeProvider).sidebarWidth().then((saved) {
        if (!_moved && saved != null && ref.mounted) state = clamp(saved);
      }),
    );
    return initial;
  }

  /// Moves the edge to [width], within the clamp, without writing it yet.
  void drag(double width) {
    _moved = true;
    state = clamp(width);
  }

  /// Writes the width the edge was left at.
  Future<void> commit() =>
      ref.read(windowChromeProvider).setSidebarWidth(state);

  /// Back to [initial], written at once.
  Future<void> reset() {
    _moved = true;
    state = initial;
    return commit();
  }
}
