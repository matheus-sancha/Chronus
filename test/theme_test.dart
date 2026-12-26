import 'dart:io';

import 'package:chronus/src/app/theme.dart';
import 'package:chronus/src/data/database/enums.dart';
import 'package:chronus/src/features/catalog/presentation/classification_labels.dart';
import 'package:chronus/src/features/studies/application/timing_model.dart';
import 'package:chronus/src/features/studies/presentation/study_formatting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The look, held to issue #30's token list (DESIGN.md §7.1).
///
/// The hex values below are typed from the issue, not read from `tokens.dart`,
/// so a colour retyped wrongly there disagrees with them.
void main() {
  const tokens = {
    'ground': Color(0xFFF6F7F8),
    'surface': Color(0xFFFFFFFF),
    'surface-2': Color(0xFFECEEF0),
    'line': Color(0xFFD6DADE),
    'ink': Color(0xFF0F1113),
    'ink-muted': Color(0xFF58616B),
    'danger': Color(0xFFB3261E),
    'gain': Color(0xFF167346),
    'signal': Color(0xFFA07F00),
  };

  final theme = ChronusTheme.light();
  final scheme = theme.colorScheme;

  test('no colour is generated from a seed, and the old teal is gone', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains(
              RegExp(r'ColorScheme\.fromSeed\(|0xFF00696E'),
            ))
          file.path,
    ];
    expect(offenders, isEmpty);
  });

  test('every colour role is a token, or transparent', () {
    // Material fills any role it is not given with its own purple; listing
    // every role catches one that slipped back to a default.
    final roles = {
      'primary': scheme.primary,
      'onPrimary': scheme.onPrimary,
      'primaryContainer': scheme.primaryContainer,
      'onPrimaryContainer': scheme.onPrimaryContainer,
      'secondary': scheme.secondary,
      'onSecondary': scheme.onSecondary,
      'secondaryContainer': scheme.secondaryContainer,
      'onSecondaryContainer': scheme.onSecondaryContainer,
      'tertiary': scheme.tertiary,
      'onTertiary': scheme.onTertiary,
      'tertiaryContainer': scheme.tertiaryContainer,
      'onTertiaryContainer': scheme.onTertiaryContainer,
      'error': scheme.error,
      'onError': scheme.onError,
      'errorContainer': scheme.errorContainer,
      'onErrorContainer': scheme.onErrorContainer,
      'surface': scheme.surface,
      'onSurface': scheme.onSurface,
      'surfaceDim': scheme.surfaceDim,
      'surfaceBright': scheme.surfaceBright,
      'surfaceContainerLowest': scheme.surfaceContainerLowest,
      'surfaceContainerLow': scheme.surfaceContainerLow,
      'surfaceContainer': scheme.surfaceContainer,
      'surfaceContainerHigh': scheme.surfaceContainerHigh,
      'surfaceContainerHighest': scheme.surfaceContainerHighest,
      'onSurfaceVariant': scheme.onSurfaceVariant,
      'outline': scheme.outline,
      'outlineVariant': scheme.outlineVariant,
      'inverseSurface': scheme.inverseSurface,
      'onInverseSurface': scheme.onInverseSurface,
      'inversePrimary': scheme.inversePrimary,
      'primaryFixed': scheme.primaryFixed,
      'primaryFixedDim': scheme.primaryFixedDim,
      'onPrimaryFixed': scheme.onPrimaryFixed,
      'onPrimaryFixedVariant': scheme.onPrimaryFixedVariant,
      'secondaryFixed': scheme.secondaryFixed,
      'secondaryFixedDim': scheme.secondaryFixedDim,
      'onSecondaryFixed': scheme.onSecondaryFixed,
      'onSecondaryFixedVariant': scheme.onSecondaryFixedVariant,
      'tertiaryFixed': scheme.tertiaryFixed,
      'tertiaryFixedDim': scheme.tertiaryFixedDim,
      'onTertiaryFixed': scheme.onTertiaryFixed,
      'onTertiaryFixedVariant': scheme.onTertiaryFixedVariant,
      'shadow': scheme.shadow,
      'scrim': scheme.scrim,
      'surfaceTint': scheme.surfaceTint,
    };
    final allowed = {...tokens.values, Colors.transparent, Colors.black};
    final stray = {
      for (final MapEntry(:key, :value) in roles.entries)
        if (!allowed.contains(value)) key: value,
    };
    expect(stray, isEmpty);
  });

  test('the main roles carry the token the design names', () {
    expect(theme.scaffoldBackgroundColor, tokens['ground']);
    expect(scheme.surface, tokens['ground']);
    expect(theme.cardTheme.color, tokens['surface']);
    expect(theme.dialogTheme.backgroundColor, tokens['surface']);
    expect(scheme.onSurface, tokens['ink']);
    expect(scheme.onSurfaceVariant, tokens['ink-muted']);
    expect(theme.dividerTheme.color, tokens['line']);
    expect(scheme.error, tokens['danger']);
    // The primary button is filled ink.
    expect(scheme.primary, tokens['ink']);
  });

  test('every text role is Inter, with tabular figures', () {
    final t = theme.textTheme;
    final roles = {
      'displayLarge': t.displayLarge,
      'displayMedium': t.displayMedium,
      'displaySmall': t.displaySmall,
      'headlineLarge': t.headlineLarge,
      'headlineMedium': t.headlineMedium,
      'headlineSmall': t.headlineSmall,
      'titleLarge': t.titleLarge,
      'titleMedium': t.titleMedium,
      'titleSmall': t.titleSmall,
      'bodyLarge': t.bodyLarge,
      'bodyMedium': t.bodyMedium,
      'bodySmall': t.bodySmall,
      'labelLarge': t.labelLarge,
      'labelMedium': t.labelMedium,
      'labelSmall': t.labelSmall,
    };
    for (final MapEntry(key: name, value: style) in roles.entries) {
      expect(style?.fontFamily, 'Inter', reason: name);
      expect(
        style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
        reason: name,
      );
    }
  });

  test('Inter is bundled, with its licence beside it', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: Inter'));
    expect(pubspec, contains('asset: assets/fonts/InterVariable.ttf'));
    expect(File('assets/fonts/InterVariable.ttf').existsSync(), isTrue);
    expect(
      File('assets/fonts/LICENSE-Inter.txt').readAsStringSync(),
      contains('SIL Open Font License'),
    );
  });

  test('controls have 2 px corners', () {
    final shape =
        theme.filledButtonTheme.style!.shape!.resolve({})!
            as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(2));
  });

  test('each category is drawn in its token', () {
    expect(categoryColor(OperationCategory.setup), tokens['signal']);
    expect(categoryColor(OperationCategory.productive), tokens['gain']);
    expect(categoryColor(OperationCategory.unproductive), tokens['danger']);
  });

  test('a pace is drawn in the same palette', () {
    expect(paceColor(OperationPace.approaching), tokens['signal']);
    expect(paceColor(OperationPace.over), tokens['danger']);
    expect(paceColor(OperationPace.onTrack), isNull);
  });

  testWidgets('a category is a square, not a circle', (tester) async {
    await tester.pumpWidget(
      const Center(child: CategorySwatch(OperationCategory.setup)),
    );
    expect(tester.getSize(find.byType(CategorySwatch)), const Size(8, 8));
    final box = tester.widget<ColoredBox>(find.byType(ColoredBox));
    expect(box.color, tokens['signal']);
  });
}
