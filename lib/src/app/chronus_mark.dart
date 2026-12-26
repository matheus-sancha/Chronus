import 'package:flutter/material.dart';

/// Chronus's mark: a stopwatch whose dial is open where the hand points.
///
/// **A minimal stand-in.** The look issue (#30) owns the mark and ships the
/// full widget under this same name and signature; whichever of the two changes
/// lands second keeps one copy, #30's. This one draws the same geometry so the
/// sidebar is right in the meantime.
///
/// Drawn from the mark's 100 × 100 source, `chronus-mark.svg`, in the current
/// text colour, so it follows the ink of whatever it sits on.
class ChronusMark extends StatelessWidget {
  const ChronusMark({super.key, this.size = 24});

  /// The side of the square, in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final color =
        DefaultTextStyle.of(context).style.color ??
        Theme.of(context).colorScheme.onSurface;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MarkPainter(color)),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()..color = color;

    // The dial: three quarters of a ring, open at the top right.
    final dial = Path()
      ..moveTo(92, 58)
      ..arcToPoint(
        const Offset(50, 16),
        radius: const Radius.circular(42),
        largeArc: true,
      )
      ..lineTo(50, 34)
      ..arcToPoint(
        const Offset(74, 58),
        radius: const Radius.circular(24),
        largeArc: true,
        clockwise: false,
      )
      ..close();
    canvas
      ..drawPath(dial, paint)
      // The stem and the crown on it.
      ..drawRect(const Rect.fromLTRB(44.5, 6, 55.5, 18), paint)
      ..drawRRect(
        RRect.fromLTRBR(36, 1, 64, 10, const Radius.circular(4.5)),
        paint,
      )
      // The hub and the hand, pointing into the opening.
      ..drawCircle(const Offset(50, 58), 7.5, paint)
      ..drawPath(
        Path()
          ..moveTo(52.47, 60.47)
          ..lineTo(65.91, 47.04)
          ..lineTo(60.96, 42.09)
          ..lineTo(47.53, 55.53)
          ..close(),
        paint,
      );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
