// Dev tool: writes windows/runner/resources/app_icon.ico from the mark's own
// geometry (lib/src/app/chronus_mark.dart).
//
//   flutter test test/generate_app_icon.dart
//
// Run by hand when the mark changes; the .ico is committed. Not named
// *_test.dart, so `flutter test` skips it: it writes into the repo, and the
// suite must not. It is a test only because the geometry can be rasterised
// only inside a Flutter context.
//
// The icon is the light mark on an ink rounded square (DESIGN.md §7.1). A
// plate gives it its own ground, so it reads on a white and on a black taskbar
// alike; a bare ink mark would vanish on the second.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chronus/src/app/chronus_mark.dart';
import 'package:chronus/src/app/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every size Windows reads out of one file: 16 is the title bar and the
/// taskbar, 24 and 32 the taskbar at higher scales, 48 Explorer's icon view,
/// 256 its large preview and the Start menu.
const _sizes = [256, 48, 32, 24, 16];

void main() {
  test('write app_icon.ico', () async {
    final pngs = <Uint8List>[];
    for (final size in _sizes) {
      final d = size.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, d, d),
          Radius.circular(d * 0.22),
        ),
        Paint()..color = Palette.ink,
      );
      // Inset just enough to breathe: the mark has to stay legible at 16 px,
      // where every pixel of inset is a pixel taken from the ring.
      const inset = 0.1;
      canvas.translate(d * inset, d * inset);
      const ChronusMarkPainter(
        color: Palette.ground,
      ).paint(canvas, Size.square(d * (1 - 2 * inset)));

      final image = await recorder.endRecording().toImage(size, size);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      pngs.add(data!.buffer.asUint8List());
    }

    final file = File('windows/runner/resources/app_icon.ico');
    final ico = _packIco(_sizes, pngs);
    file.writeAsBytesSync(ico);

    // ignore: avoid_print
    print('wrote ${file.path}: ${_sizes.join(', ')} px, ${ico.length} bytes');
  });
}

/// Packs PNGs into an .ico: a 6-byte header, one 16-byte entry per image, then
/// the images. Entries may be PNG rather than BMP on Vista and later, which is
/// every Windows this ships to.
Uint8List _packIco(List<int> sizes, List<Uint8List> images) {
  final entries = BytesBuilder();
  final payload = BytesBuilder();
  var offset = 6 + images.length * 16;

  for (var i = 0; i < images.length; i++) {
    final png = images[i];
    final size = sizes[i];
    entries
      // 256 is written as 0: the field is one byte.
      ..addByte(size >= 256 ? 0 : size)
      ..addByte(size >= 256 ? 0 : size)
      ..addByte(0) // palette size, 0 for truecolour
      ..addByte(0) // reserved
      ..add(_u16(1)) // colour planes
      ..add(_u16(32)) // bits per pixel
      ..add(_u32(png.length))
      ..add(_u32(offset));
    payload.add(png);
    offset += png.length;
  }

  return Uint8List.fromList([
    ..._u16(0), // reserved
    ..._u16(1), // type: icon
    ..._u16(images.length),
    ...entries.takeBytes(),
    ...payload.takeBytes(),
  ]);
}

List<int> _u16(int v) => [v & 0xFF, (v >> 8) & 0xFF];

List<int> _u32(int v) => [
  v & 0xFF,
  (v >> 8) & 0xFF,
  (v >> 16) & 0xFF,
  (v >> 24) & 0xFF,
];
