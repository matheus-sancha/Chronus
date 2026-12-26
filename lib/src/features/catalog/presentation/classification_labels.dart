import 'package:flutter/material.dart';

import '../../../app/tokens.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Each fixed category's colour on screen: signal = setup, gain = value-added,
/// danger = waste (DESIGN.md §3.4, §7.1). Fixed hues (not theme-derived) so the
/// meaning reads the same on any floor. The exports keep their own colours.
Color categoryColor(OperationCategory category) => switch (category) {
      OperationCategory.setup => Palette.signal,
      OperationCategory.productive => Palette.gain,
      OperationCategory.unproductive => Palette.danger,
    };

/// A category drawn where it sits beside a name: a small square, never a
/// circle or a check, so it cannot be read as a state (DESIGN.md §7.1).
class CategorySwatch extends StatelessWidget {
  const CategorySwatch(this.category, {super.key, this.size = 8});

  final OperationCategory category;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: ColoredBox(color: categoryColor(category)),
      );
}

/// A category named where it is chosen: its square, then its name.
class CategoryLabel extends StatelessWidget {
  const CategoryLabel(this.category, {super.key});

  final OperationCategory category;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CategorySwatch(category),
          const SizedBox(width: 8),
          Text(categoryLabel(AppLocalizations.of(context), category)),
        ],
      );
}

String categoryLabel(AppLocalizations l10n, OperationCategory category) =>
    switch (category) {
      OperationCategory.setup => l10n.categorySetup,
      OperationCategory.productive => l10n.categoryProductive,
      OperationCategory.unproductive => l10n.categoryUnproductive,
    };

/// Built-in subtypes are seeded with canonical English names, so localize those;
/// user-created subtypes display their stored name verbatim.
String subtypeName(AppLocalizations l10n, OperationSubtype subtype) {
  if (!subtype.isBuiltIn) return subtype.name;
  return switch (subtype.name) {
    'Waiting' => l10n.wasteWaiting,
    'Motion' => l10n.wasteMotion,
    'Transportation' => l10n.wasteTransportation,
    'Over-processing' => l10n.wasteOverProcessing,
    'Overproduction' => l10n.wasteOverproduction,
    'Inventory' => l10n.wasteInventory,
    'Defects' => l10n.wasteDefects,
    _ => subtype.name,
  };
}
