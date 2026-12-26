import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/app_directory.dart';
import '../features/diagnostics/application/diagnostics.dart';

/// `window.json`, the one file every piece of window chrome is kept in
/// (DESIGN.md §10.6, §12.2).
///
/// The window's frame and the sidebar's width are written by different callers
/// at different moments, so each write **merges** its keys into what is there:
/// a whole-file write from one would quietly drop the other's. Reads and writes
/// go through one queue, so a merge never reads a file another merge is still
/// writing.
///
/// Never throws: a corrupt or unreadable file must never stop the app from
/// opening, it just opens as it would on a first run.
class WindowFile {
  WindowFile([this._directory = appDataDirectory]);

  final Future<Directory> Function() _directory;

  static const fileName = 'window.json';

  /// One queue for every instance, because they all point at the same file.
  static Future<void> _queue = Future.value();

  static Future<T> _inTurn<T>(Future<T> Function() task) {
    final next = _queue.then((_) => task());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<File> _file() async =>
      File(p.join((await _directory()).path, fileName));

  /// Everything in the file, or an empty map when there is no usable file.
  Future<Map<String, Object?>> read() => _inTurn(_read);

  Future<Map<String, Object?>> _read() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return {};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return {};
      return decoded.cast<String, Object?>();
    } catch (error, stack) {
      Diag.error('window.load', error, stack);
      return {};
    }
  }

  /// Writes [values] over the same keys, keeping every other key in the file.
  Future<void> merge(Map<String, Object?> values) => _inTurn(() async {
    try {
      final merged = {...await _read(), ...values};
      await (await _file()).writeAsString(jsonEncode(merged), flush: true);
    } catch (error, stack) {
      Diag.error('window.save', error, stack);
    }
  });
}
