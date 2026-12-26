import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/application/settings_providers.dart';
import '../application/studies_providers.dart';

/// Asks for a name and a type and creates the study in [projectId], or returns
/// null when the user cancels.
///
/// One flow for the two places a study is started from, the project's page and
/// the sidebar's + (DESIGN.md §12.1); each decides where to go next.
Future<Study?> createStudy(
  BuildContext context,
  WidgetRef ref,
  String projectId,
) async {
  final result = await showDialog<(String, StudyType)>(
    context: context,
    builder: (context) => const _NewStudyDialog(),
  );
  if (result == null || result.$1.isEmpty) return null;
  final defaultAnalyst = ref.read(appSettingsProvider).value?.defaultAnalyst;
  return ref
      .read(studyRepositoryProvider)
      .create(
        projectId: projectId,
        name: result.$1,
        type: result.$2,
        analyst: defaultAnalyst,
      );
}

/// Collects a study name + type. Returns (name, type) or null if cancelled.
class _NewStudyDialog extends StatefulWidget {
  const _NewStudyDialog();

  @override
  State<_NewStudyDialog> createState() => _NewStudyDialogState();
}

class _NewStudyDialogState extends State<_NewStudyDialog> {
  final _nameController = TextEditingController();
  StudyType _type = StudyType.timeStudy;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.studyNewTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.studyNameLabel),
          ),
          const SizedBox(height: 16),
          SegmentedButton<StudyType>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: StudyType.timeStudy,
                label: Text(l10n.studyTypeTime),
              ),
              ButtonSegment(
                value: StudyType.samplingStudy,
                label: Text(l10n.studyTypeSampling),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (selection) =>
                setState(() => _type = selection.first),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop((_nameController.text.trim(), _type)),
          child: Text(l10n.actionCreate),
        ),
      ],
    );
  }
}
