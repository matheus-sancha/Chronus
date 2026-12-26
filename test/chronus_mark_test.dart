import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chronus/src/app/chronus_mark.dart';
import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/app/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The mark at the sizes it is drawn at: 16 (title bar, taskbar), 24 (the
/// sidebar) and 48 (Explorer).
///
/// Each probe is a point on the 100 × 100 grid of issue #30's SVG, read off the
/// SVG rather than the painter, and the test reads the pixel that contains it.
/// "Crisp" is held as: where a shape is, the pixel is solid ink; where the
/// mark is open, the pixel is empty — so at 16 px the ring still has its gap,
/// and the hub is still apart from the ring.
void main() {
  Future<ByteData> render(int size) async {
    final recorder = ui.PictureRecorder();
    const ChronusMarkPainter(
      color: Color(0xFF000000),
    ).paint(Canvas(recorder), Size.square(size.toDouble()));
    final image = await recorder.endRecording().toImage(size, size);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!;
  }

  /// The alpha of the pixel holding grid point ([x], [y]).
  int alphaAt(ByteData pixels, int size, double x, double y) {
    final px = (x * size / 100).floor();
    final py = (y * size / 100).floor();
    return pixels.getUint8((py * size + px) * 4 + 3);
  }

  const solid = {
    // The ring spans radius 24–42 about (50, 58).
    'the ring, at the bottom': (50.0, 91.0),
    'the ring, at the left': (17.0, 58.0),
    'the hub': (50.0, 58.0),
    'the button': (50.0, 5.0),
  };
  const empty = {
    // Radius 30 at 45°, in the quarter the ring leaves open.
    'the opening at the top right': (73.0, 35.0),
    // Radius 16: between the hub (7.5) and the inside of the ring (24).
    'the gap between hub and ring': (50.0, 74.0),
    'outside the ring': (95.0, 95.0),
  };

  for (final size in const [16, 24, 48]) {
    group('at $size px', () {
      for (final MapEntry(key: what, value: (x, y)) in solid.entries) {
        test('$what is solid', () async {
          final pixels = await render(size);
          // The button is 9 units tall, so at 16 px it is a 1.4 px bar across
          // two pixel rows and its pixel is three-quarters covered. Every other
          // probe sits wholly inside its shape.
          final least = size == 16 && what == 'the button' ? 180 : 240;
          expect(alphaAt(pixels, size, x, y), greaterThan(least), reason: what);
        });
      }
      for (final MapEntry(key: what, value: (x, y)) in empty.entries) {
        test('$what is empty', () async {
          final pixels = await render(size);
          expect(alphaAt(pixels, size, x, y), 0, reason: what);
        });
      }
    });
  }

  testWidgets('the mark is square and ink by default', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ChronusTheme.light(),
        home: const Center(child: ChronusMark(size: 24)),
      ),
    );

    expect(tester.getSize(find.byType(ChronusMark)), const Size(24, 24));
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(ChronusMark),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint.painter! as ChronusMarkPainter).color, Palette.ink);
  });
}
