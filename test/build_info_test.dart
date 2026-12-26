import 'dart:io';

import 'package:chronus/src/app/build_info.dart';
import 'package:flutter_test/flutter_test.dart';

/// A versioned label must equal pubspec.yaml's version name (DESIGN.md
/// §10.1), so a release that bumps one and forgets the other fails here
/// instead of shipping a zip whose name and Settings disagree with pubspec.
void main() {
  final labelIsVersion = RegExp(r'^\d+\.\d+\.\d+$').hasMatch(kBuildLabel);

  test(
    "kBuildLabel equals pubspec.yaml's version name",
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version:\s*([^+\s]+)',
        multiLine: true,
      ).firstMatch(pubspec);

      expect(version, isNotNull, reason: 'pubspec.yaml has no version line');
      expect(
        version!.group(1),
        kBuildLabel,
        reason: 'bump kBuildLabel and pubspec.yaml version together',
      );
    },
    skip: labelIsVersion
        ? false
        : 'kBuildLabel "$kBuildLabel" is a dated label, not a version',
  );
}
