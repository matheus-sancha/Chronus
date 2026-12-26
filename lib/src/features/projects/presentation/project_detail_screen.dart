import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../common/confirm_dialog.dart';
import '../../../common/page_layout.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../studies/application/studies_providers.dart';
import '../../studies/presentation/new_study.dart';
import '../../studies/presentation/study_formatting.dart';
import '../application/projects_providers.dart';

class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final projectAsync = ref.watch(projectByIdProvider(projectId));
    final studiesAsync = ref.watch(studiesByProjectProvider(projectId));

    return Scaffold(
      appBar: PageHeader(
        path: [
          HeaderStep(l10n.navAllProjects, onTap: () => context.go('/projects')),
          HeaderStep(projectAsync.value?.name ?? ''),
        ],
        actions: [
          // Comparison is scoped to one project for v1 (§4), so the project is
          // where it belongs — and it only appears once there is more than one
          // study, since comparing a study with itself is not a thing.
          if ((studiesAsync.value?.length ?? 0) > 1)
            TextButton(
              onPressed: () => context.push('/projects/$projectId/compare'),
              child: Text(l10n.compareAction),
            ),
          FilledButton(
            onPressed: () => _createStudy(context, ref),
            child: Text(l10n.studyNewTitle),
          ),
          // Destructive and rare, so behind the ⋯ rather than beside the main
          // action, as a study's Delete is (DESIGN.md §12.3).
          RowMenu<String>(
            onSelected: (_) => _deleteProject(context, ref),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'delete',
                child: Text(l10n.deleteProjectTitle),
              ),
            ],
          ),
        ],
      ),
      body: studiesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (studies) {
          if (studies.isEmpty) {
            return Center(child: Text(l10n.studiesEmpty));
          }
          final dateFmt = MaterialLocalizations.of(context);
          return ListView.builder(
            padding: PageHeader.bodyPadding,
            itemCount: studies.length,
            itemBuilder: (context, index) {
              final study = studies[index];
              return PageRow(
                title: Text(study.name),
                subtitle: '${studyTypeLabel(l10n, study.type)} · '
                    '${dateFmt.formatShortDate(study.performedAt)}',
                onTap: () => context.push(
                  '/projects/$projectId/studies/${study.id}',
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _createStudy(BuildContext context, WidgetRef ref) async {
    final study = await createStudy(context, ref, projectId);
    // Flow straight into the details form to fill the rest of the header.
    if (study != null && context.mounted) {
      context.push('/projects/$projectId/studies/${study.id}/edit');
    }
  }

  Future<void> _deleteProject(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final project = ref.read(projectByIdProvider(projectId)).value;
    if (project == null) return;
    final confirmed = await confirmDelete(
      context,
      title: l10n.deleteProjectTitle,
      message: l10n.deleteProjectMessage(project.name),
    );
    if (!confirmed) return;
    await ref.read(projectRepositoryProvider).delete(projectId);
    if (context.mounted) context.pop();
  }
}
