import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/tokens.dart';
import '../../../common/confirm_dialog.dart';
import '../../../common/duration_format.dart';
import '../../../common/page_layout.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/catalog_providers.dart';
import 'category_filter.dart';
import 'classification_labels.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  OperationCategory? _filter; // null = all types

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final operations = ref.watch(catalogListProvider);
    final subtypes = ref.watch(subtypesProvider).value ?? const [];
    final subtypeById = {for (final s in subtypes) s.id: s};

    return Scaffold(
      appBar: PageHeader(
        path: [HeaderStep(l10n.navOperationCatalog)],
        actions: [
          FilledButton(
            onPressed: () => context.push('/catalog/new'),
            child: Text(l10n.catalogNewTitle),
          ),
        ],
      ),
      body: operations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (items) {
          if (items.isEmpty) {
            return Center(child: Text(l10n.catalogEmpty));
          }
          final filtered = _filter == null
              ? items
              : items.where((o) => o.category == _filter).toList();
          return ListView(
            padding: PageHeader.bodyPadding,
            children: [
              CategoryFilter(
                selected: _filter,
                onSelected: (c) => setState(() => _filter = c),
              ),
              const SizedBox(height: 20),
              PageTableHeader(
                children: [
                  const SizedBox(width: _swatchGutter),
                  Expanded(child: Text(l10n.workspaceColOperation)),
                  SizedBox(
                    width: _referenceWidth,
                    child: Text(l10n.colReference, textAlign: TextAlign.end),
                  ),
                  const SizedBox(width: _menuWidth),
                ],
              ),
              for (final op in filtered)
                PageRow(
                  leading: SizedBox(
                    width: _swatchGutter,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CategorySwatch(op.category),
                    ),
                  ),
                  title: Text(op.name),
                  subtitle: _subtitle(l10n, op, subtypeById[op.subtypeId]),
                  trailing: [
                    SizedBox(
                      width: _referenceWidth,
                      child: Text(
                        op.referenceStandardMs == null
                            ? '—'
                            : formatHmsd(op.referenceStandardMs!),
                        textAlign: TextAlign.end,
                        style: const TextStyle(color: Palette.inkMuted),
                      ),
                    ),
                    SizedBox(
                      width: _menuWidth,
                      child: RowMenu<_Action>(
                        onSelected: (action) => switch (action) {
                          _Action.edit =>
                            context.push('/catalog/edit/${op.id}'),
                          _Action.delete => _delete(context, op),
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: _Action.edit,
                            child: Text(l10n.actionEdit),
                          ),
                          PopupMenuItem(
                            value: _Action.delete,
                            child: Text(l10n.actionDelete),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  // The table's fixed columns; the name takes what is left.
  static const _swatchGutter = 18.0;
  static const _referenceWidth = 120.0;
  static const _menuWidth = 48.0;

  /// The category in words and the subtype; the reference time has a column.
  String _subtitle(
    AppLocalizations l10n,
    CatalogOperation op,
    OperationSubtype? subtype,
  ) {
    final parts = <String>[categoryLabel(l10n, op.category)];
    if (subtype != null) parts.add(subtypeName(l10n, subtype));
    return parts.join(' · ');
  }

  Future<void> _delete(BuildContext context, CatalogOperation op) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteOperationTitle,
      message: l10n.deleteOperationMessage(op.name),
    );
    if (!confirmed) return;
    await ref.read(catalogRepositoryProvider).delete(op.id);
  }
}

enum _Action { edit, delete }
