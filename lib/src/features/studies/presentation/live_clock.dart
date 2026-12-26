import 'dart:async';

import 'package:flutter/widgets.dart';

/// The part of the workspace that changes with time, and the only part that
/// repaints with it (DESIGN.md §12.5).
///
/// The workspace used to `setState` itself four times a second while anything
/// ran, which rebuilt the header, every row and the list around them to move a
/// few digits. Now each figure that counts is one of these: it rebuilds itself
/// from [builder] while [running], and the rest of the screen rebuilds only
/// when the data does.
class LiveClock extends StatefulWidget {
  const LiveClock({super.key, required this.running, required this.builder});

  /// Whether anything this clock shows is counting. Off, it builds once per
  /// rebuild of its parent and holds no timer.
  final bool running;

  /// Builds the figure for [nowMs], the wall clock in epoch milliseconds.
  final Widget Function(BuildContext context, int nowMs) builder;

  /// A tenth of a second: the finest unit a time is shown in (DESIGN.md §7).
  static const interval = Duration(milliseconds: 100);

  @override
  State<LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<LiveClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(LiveClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running != widget.running) _sync();
  }

  void _sync() {
    _timer?.cancel();
    _timer = widget.running
        ? Timer.periodic(LiveClock.interval, (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, DateTime.now().millisecondsSinceEpoch);
}
