import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// The running executable. A provider so a test can stand in a folder of its
/// own choosing for the one the zip was unzipped into.
final executablePathProvider = Provider<String>(
  (ref) => Platform.resolvedExecutable,
);

/// The HTML manual for [locale], beside the executable at [executablePath]:
/// where `tool/package_windows.ps1` puts both manuals in the zip.
///
/// Portuguese gets `MANUAL-pt.html`; every other language gets
/// `MANUAL-en.html`, since there is no Spanish manual.
File manualFile(Locale locale, {required String executablePath}) {
  final name = locale.languageCode == 'pt'
      ? 'MANUAL-pt.html'
      : 'MANUAL-en.html';
  return File(p.join(p.dirname(executablePath), name));
}
