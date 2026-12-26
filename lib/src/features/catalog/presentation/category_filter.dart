import 'package:flutter/material.dart';

import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'classification_labels.dart';

/// All, or one category: the catalog's filter, and the operation picker's.
///
/// The fill says which is chosen, as surface-2 does everywhere; a check would
/// read as a state (DESIGN.md §7.1). Each category carries its square.
class CategoryFilter extends StatelessWidget {
  const CategoryFilter({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// Null for all.
  final OperationCategory? selected;
  final ValueChanged<OperationCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: Text(l10n.filterAll),
            showCheckmark: false,
            selected: selected == null,
            onSelected: (_) => onSelected(null),
          ),
          for (final c in OperationCategory.values) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: CategorySwatch(c),
              label: Text(categoryLabel(l10n, c)),
              showCheckmark: false,
              selected: selected == c,
              onSelected: (_) => onSelected(c),
            ),
          ],
        ],
      ),
    );
  }
}
