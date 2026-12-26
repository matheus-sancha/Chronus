import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// The committed Windows icon carries the mark at every size Windows reads
/// (DESIGN.md §7.1): the light mark on an ink plate.
///
/// `test/generate_app_icon.dart` writes the file; this holds what it wrote, so
/// an icon left over from before the mark, or one missing a size, turns red.
void main() {
  final bytes = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
  final data = ByteData.sublistView(bytes);

  /// Each entry's width and its decoded image.
  final entries = <int, img.Image>{
    for (var i = 0; i < data.getUint16(4, Endian.little); i++)
      (data.getUint8(6 + i * 16) == 0 ? 256 : data.getUint8(6 + i * 16)): img
          .decodePng(
            Uint8List.sublistView(
              bytes,
              data.getUint32(6 + i * 16 + 12, Endian.little),
              data.getUint32(6 + i * 16 + 12, Endian.little) +
                  data.getUint32(6 + i * 16 + 8, Endian.little),
            ),
          )!,
  };

  test('it holds the five sizes', () {
    expect(entries.keys.toSet(), {16, 24, 32, 48, 256});
    for (final MapEntry(key: size, value: image) in entries.entries) {
      expect((image.width, image.height), (size, size));
    }
  });

  for (final size in const [16, 24, 32, 48, 256]) {
    test('the $size px image is the light mark on an ink plate', () {
      final image = entries[size]!;

      /// Luminance 0–255 at a fraction of the icon's side.
      num luminanceAt(double fx, double fy) =>
          image.getPixel((fx * size).floor(), (fy * size).floor()).luminance;

      // The plate is ink: its middle, between the hub and the ring.
      expect(luminanceAt(0.5, 0.68), lessThan(60), reason: 'plate');
      // The ring's bottom is light.
      expect(luminanceAt(0.5, 0.82), greaterThan(180), reason: 'ring');
      // The ring's open quarter, top right, shows the plate through it.
      expect(luminanceAt(0.68, 0.38), lessThan(60), reason: 'opening');
      // The corners are rounded off: transparent, not ink.
      expect(image.getPixel(0, 0).a, lessThan(128), reason: 'corner');
    });
  }
}
