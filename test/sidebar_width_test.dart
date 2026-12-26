import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:chronus/src/app/sidebar_width.dart';
import 'package:chronus/src/app/window_file.dart';
import 'package:chronus/src/app/window_geometry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The sidebar's width outlives a restart, through `window.json` — the store
/// the window's frame already lives in (DESIGN.md §10.6, §12.2).
///
/// A "restart" here is a fresh [ProviderContainer] over the same directory: the
/// container is what holds the width in memory, so a new one knows only what
/// the file says.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('chronus-chrome-'));
  tearDown(() => dir.deleteSync(recursive: true));

  WindowFile file() => WindowFile(() async => dir);

  ProviderContainer launch() => ProviderContainer(
    overrides: [windowChromeProvider.overrideWithValue(WindowChrome(file()))],
  );

  /// Reads the width once the stored value has had its chance to arrive.
  Future<double> settledWidth(ProviderContainer container) async {
    container.read(sidebarWidthProvider);
    await file().read(); // Queued behind the notifier's own read.
    return container.read(sidebarWidthProvider);
  }

  test('a first run opens at the default width', () async {
    final container = launch();
    addTearDown(container.dispose);
    expect(await settledWidth(container), 240);
  });

  test('a width left by a drag is the width of the next launch', () async {
    final first = launch();
    first.read(sidebarWidthProvider.notifier).drag(330);
    await first.read(sidebarWidthProvider.notifier).commit();
    first.dispose();

    final second = launch();
    addTearDown(second.dispose);
    expect(await settledWidth(second), 330);
  });

  test('a drag is clamped to 200..400 before it is stored', () async {
    final first = launch();
    final width = first.read(sidebarWidthProvider.notifier);
    width.drag(900);
    expect(first.read(sidebarWidthProvider), 400);
    width.drag(10);
    expect(first.read(sidebarWidthProvider), 200);
    await width.commit();
    first.dispose();

    final second = launch();
    addTearDown(second.dispose);
    expect(await settledWidth(second), 200);
  });

  test(
    'resetting stores the default, so the next launch opens there too',
    () async {
      final first = launch();
      first.read(sidebarWidthProvider.notifier).drag(380);
      await first.read(sidebarWidthProvider.notifier).commit();
      await first.read(sidebarWidthProvider.notifier).reset();
      expect(first.read(sidebarWidthProvider), 240);
      first.dispose();

      final second = launch();
      addTearDown(second.dispose);
      expect(await settledWidth(second), 240);
    },
  );

  test('a hand-edited width outside the clamp opens clamped', () async {
    File(
      p.join(dir.path, WindowFile.fileName),
    ).writeAsStringSync(jsonEncode({'sidebarWidth': 5000}));
    final container = launch();
    addTearDown(container.dispose);
    expect(await settledWidth(container), 400);
  });

  test('a width that is not a number is ignored, not thrown on', () async {
    File(
      p.join(dir.path, WindowFile.fileName),
    ).writeAsStringSync(jsonEncode({'sidebarWidth': 'wide'}));
    final container = launch();
    addTearDown(container.dispose);
    expect(await settledWidth(container), 240);
  });

  test('saving the window frame keeps the sidebar width beside it', () async {
    // The two are written by different callers into one file; a whole-file
    // write of the frame would quietly drop the width on every window move.
    await WindowChrome(file()).setSidebarWidth(310);
    await const WindowGeometry(
      bounds: Rect.fromLTWH(10, 20, 1200, 800),
      maximized: true,
    ).save(file());

    expect(await WindowChrome(file()).sidebarWidth(), 310);
    final frame = await WindowGeometry.load(file());
    expect(frame?.bounds, const Rect.fromLTWH(10, 20, 1200, 800));
    expect(frame?.maximized, isTrue);
  });
}
