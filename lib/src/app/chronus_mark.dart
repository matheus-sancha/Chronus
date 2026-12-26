import 'package:flutter/material.dart';

/// Chronus's mark: a stopwatch drawn as a C (DESIGN.md §7.1).
///
/// A three-quarter ring open at the top right, a crown and button above it,
/// and a hand from the centre into the opening. Drawn rather than bundled as an
/// image so one geometry gives every size and colour: the sidebar's ink mark,
/// and the light mark on the app icon's ink plate (`test/generate_app_icon.dart`).
///
/// Square. [size] is both sides in logical pixels.
class ChronusMark extends StatelessWidget {
  const ChronusMark({super.key, this.size = 24, this.color});

  final double size;

  /// Defaults to the theme's `onSurface`, which is ink.
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: ChronusMarkPainter(
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );
}

/// Draws the mark into any square canvas, at any size.
///
/// Public so the icon generator draws the one geometry the app does.
class ChronusMarkPainter extends CustomPainter {
  const ChronusMarkPainter({required this.color});

  final Color color;

  /// The mark on its 100 × 100 grid. Transcribed from the SVG in issue #30,
  /// which is the source of truth; `chronus_mark_test.dart` holds it there.
  ///
  /// Five shapes, painted one by one: as one path, the overlaps between ones
  /// wound in opposite directions (the hand over the hub) would cancel out.
  static List<Path> parts() {
    // The ring: outer radius 42 and inner 24 about (50, 58), from three
    // o'clock clockwise round to twelve, so the top-right quarter is open.
    final ring = Path()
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
    return [
      ring,
      // The stem, from the button down into the ring.
      Path()..addRect(const Rect.fromLTRB(44.5, 6, 55.5, 18)),
      // The button.
      Path()
        ..addRRect(RRect.fromLTRBR(36, 1, 64, 10, const Radius.circular(4.5))),
      // The hub.
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(50, 58), radius: 7.5)),
      // The hand, pointing up and right into the ring's opening.
      Path()..addPolygon(const [
        Offset(52.47, 60.47),
        Offset(65.91, 47.04),
        Offset(60.96, 42.09),
        Offset(47.53, 55.53),
      ], true),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100);
    for (final part in parts()) {
      canvas.drawPath(part, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ChronusMarkPainter old) => old.color != color;
}
