import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../analysis/application/sampling_report.dart';
import '../../analysis/application/time_study_report.dart';
import '../../media/application/media_providers.dart';
import '../../studies/application/timing_model.dart';
import '../application/export_delivery.dart';
import '../application/export_payload.dart';
import '../application/export_providers.dart';
import '../data/pdf_export.dart';
import '../data/xlsx_export.dart';

/// The two artifacts a *report* can be exported as.
///
/// Distinct from [ExportFormat], which describes anything the app hands to the
/// platform — including the backup bundle, which this menu must never offer.
enum ReportFormat {
  pdf(ExportFormat.pdf),
  xlsx(ExportFormat.xlsx);

  const ReportFormat(this.delivery);

  final ExportFormat delivery;
}

/// The report's export affordance: pick a format, build the artifact, hand it
/// to the platform (share sheet on iOS, save dialog on Windows).
///
/// Building happens off the report data already in hand, so the export always
/// matches exactly what the analyst is looking at.
///
/// Either a Time Study report or a Sampling one — the menu, the busy state and
/// the delivery are identical, and only the two builders differ. Keeping one
/// widget is what stops the sampling path from quietly losing the share-popover
/// anchoring and locale plumbing the other one already got right.
class ExportButton extends ConsumerStatefulWidget {
  const ExportButton({
    super.key,
    required this.study,
    required this.report,
    required this.timing,
  })  : sampling = null,
        tests = const [];

  const ExportButton.sampling({
    super.key,
    required this.study,
    required SamplingReport this.sampling,
    required this.tests,
    required this.timing,
  }) : report = null;

  final Study study;
  final TimeStudyReport? report;
  final SamplingReport? sampling;
  final List<TestExport> tests;

  /// Used only to resolve the photos to embed, so it is the same either way.
  final Map<String, OperationTiming> timing;

  @override
  ConsumerState<ExportButton> createState() => _ExportButtonState();
}

class _ExportButtonState extends ConsumerState<ExportButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_busy) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<ReportFormat>(
      tooltip: l10n.exportAction,
      onSelected: _export,
      // A labelled button, the last one in the study header (DESIGN.md §12.3).
      child: Container(
        height: 36,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outline),
          borderRadius: const BorderRadius.all(Radius.circular(2)),
        ),
        child: Text(
          l10n.exportAction,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: scheme.onSurface),
        ),
      ),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: ReportFormat.pdf,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(l10n.exportPdf),
          ),
        ),
        PopupMenuItem(
          value: ReportFormat.xlsx,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.table_chart_outlined),
            title: Text(l10n.exportXlsx),
          ),
        ),
      ],
    );
  }

  Future<void> _export(ReportFormat format) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // Captured before the await: iPadOS anchors the share popover to this rect.
    final origin = _globalRect();
    // Drives number/date formatting in the artifact (DESIGN.md §5).
    final locale = Localizations.localeOf(context).toString();

    setState(() => _busy = true);
    try {
      final photos = await resolveOperationPhotos(
        media: ref.read(mediaRepositoryProvider),
        timing: widget.timing,
      );
      final sampling = widget.sampling;
      final Uint8List bytes;
      if (sampling != null) {
        final payload = SamplingExportPayload(
          study: widget.study,
          report: sampling,
          tests: widget.tests,
          photosByStudyOperationId: photos,
        );
        bytes = switch (format) {
          ReportFormat.pdf =>
            await buildSamplingPdf(payload, l10n, localeName: locale),
          ReportFormat.xlsx =>
            buildSamplingXlsx(payload, l10n, localeName: locale),
        };
      } else {
        final payload = StudyExportPayload(
          study: widget.study,
          report: widget.report!,
          photosByStudyOperationId: photos,
        );
        bytes = switch (format) {
          ReportFormat.pdf =>
            await buildStudyPdf(payload, l10n, localeName: locale),
          ReportFormat.xlsx => buildStudyXlsx(payload, l10n, localeName: locale),
        };
      }

      final result = await ref.read(exportDeliveryProvider).deliver(
            bytes: bytes,
            fileName: exportFileName(widget.study, format.delivery.extension),
            format: format.delivery,
            sharePositionOrigin: origin,
          );
      if (result == ExportResult.delivered) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.exportDone)));
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.exportFailed('$error'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Rect? _globalRect() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}
