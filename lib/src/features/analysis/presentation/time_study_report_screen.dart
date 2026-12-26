import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/tokens.dart';
import '../../../common/duration_format.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/presentation/classification_labels.dart';
import '../../export/presentation/export_button.dart';
import '../../media/application/media_providers.dart';
import '../../media/presentation/media_gallery.dart';
import '../../studies/application/studies_providers.dart';
import '../../studies/application/timing_model.dart';
import '../../studies/application/timing_providers.dart';
import '../../studies/presentation/study_header.dart';
import '../application/time_study_report.dart';
import 'timeline_gantt.dart';

/// Time Study report: it leads with the finding (how much of the work adds
/// value, and the largest waste), then the run's figures, the timeline, the
/// waste Pareto and the operations against their references. Read-only —
/// timing is captured in the workspace. Percentages use work content; elapsed
/// and simultaneous totals are surfaced separately (DESIGN.md §3.5, §4).
class TimeStudyReportScreen extends ConsumerWidget {
  const TimeStudyReportScreen({
    super.key,
    required this.projectId,
    required this.studyId,
    this.observationId,
  });

  final String projectId;
  final String studyId;

  /// The test to report on. Null means the study's first — which for a Time
  /// Study is its only one.
  ///
  /// A single test **is** a time study (DESIGN.md §11.6), so a Sampling Study's
  /// per-test report is this same screen with the test named, rather than a
  /// parallel implementation that could drift from it.
  final String? observationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final operations = ref.watch(studyOperationsProvider(studyId)).value ??
        const <StudyOperation>[];
    final resolvedId = observationId ??
        ref.watch(observationProvider(studyId)).value?.id;
    final instances = resolvedId == null
        ? const <OperationInstance>[]
        : (ref.watch(operationInstancesProvider(resolvedId)).value ??
            const <OperationInstance>[]);
    final segments = resolvedId == null
        ? const <OperationTimeSegment>[]
        : (ref.watch(operationSegmentsProvider(resolvedId)).value ??
            const <OperationTimeSegment>[]);
    final study = ref.watch(studyByIdProvider(studyId)).value;
    final subtypes = ref.watch(subtypesProvider).value ?? const [];
    final mediaCounts =
        ref.watch(operationMediaCountsProvider).value ?? const <String, int>{};

    final timing = timingByOperation(instances: instances, segments: segments);
    final report = buildTimeStudyReport(
      operations: operations,
      timing: timing,
      subtypeById: {for (final s in subtypes) s.id: s},
      segments: segments,
    );

    return Scaffold(
      appBar: StudyHeader(
        projectId: projectId,
        studyId: studyId,
        observationId: observationId,
        tab: StudyTab.report,
        actions: [
          // Same gate as the body: nothing timed, nothing worth exporting.
          if (study != null && report.totalWorkContentMs > 0)
            ExportButton(
              study: study,
              report: report,
              timing: timing,
            ),
        ],
      ),
      body: report.totalWorkContentMs == 0
          ? Center(child: Text(l10n.reportEmpty))
          : ListView(
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 32),
              children: [
                // The finding first, then the figures it rests on, then the
                // evidence (issue #33, DESIGN.md §4).
                _Headline(report: report),
                const SizedBox(height: 28),
                _FigureStrip(report: report),
                if (report.timeline.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  _sectionTitle(context, l10n.reportTimelineTitle),
                  TimelineGantt(report: report),
                ],
                if (report.wastePareto.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  _sectionTitle(context, l10n.reportParetoTitle),
                  _ParetoChart(report: report),
                ],
                const SizedBox(height: 28),
                _sectionTitle(context, l10n.studyOperationsSection),
                _breakdown(context, ref, l10n, report, timing, mediaCounts),
              ],
            ),
    );
  }

  // Column flex weights, shared by header and body so they stay aligned.
  static const _flexName = 3;
  static const _flexObserved = 2;
  static const _flexReference = 2;
  static const _flexEfficiency = 2;
  static const _flexNotes = 3;
  static const _flexImages = 2;

  Widget _breakdown(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    TimeStudyReport r,
    Map<String, OperationTiming> timing,
    Map<String, int> mediaCounts,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    String t(int? ms) => ms == null ? '—' : formatHmsd(ms);

    // Figures right-aligned so their digits line up; names and notes read
    // from the left. Text columns read left, as in FlowMap (DESIGN.md §7.1).
    Widget headerCell(String label, int flex, TextAlign align) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(label,
                textAlign: align,
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        );

    Widget cell(Widget child, int flex, Alignment align) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Align(alignment: align, child: child),
          ),
        );

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Row(
            children: [
              headerCell(l10n.colOperation, _flexName, TextAlign.start),
              headerCell(l10n.colObserved, _flexObserved, TextAlign.end),
              headerCell(l10n.colReference, _flexReference, TextAlign.end),
              headerCell(l10n.reportEfficiency, _flexEfficiency, TextAlign.end),
              headerCell(l10n.colNotes, _flexNotes, TextAlign.start),
              headerCell(l10n.colImages, _flexImages, TextAlign.center),
            ],
          ),
        ),
        for (final row in r.rows)
          Container(
            // Rows part on the lighter step; the header's line is the only
            // full hairline, so the table reads as one block.
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: scheme.surfaceContainerHighest)),
            ),
            child: Row(
              children: [
                cell(
                  Row(
                    children: [
                      CategorySwatch(row.operation.category),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(row.operation.name,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                  _flexName,
                  Alignment.centerLeft,
                ),
                cell(Text(t(row.observedMs)), _flexObserved,
                    Alignment.centerRight),
                cell(Text(t(row.referenceStandardMs), style: muted),
                    _flexReference, Alignment.centerRight),
                cell(_efficiency(theme, row.efficiency), _flexEfficiency,
                    Alignment.centerRight),
                cell(
                  Text(
                    (row.notes != null && row.notes!.isNotEmpty)
                        ? row.notes!
                        : '—',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                  _flexNotes,
                  Alignment.centerLeft,
                ),
                cell(
                  _imagesButton(
                      context, ref, row, _photoCount(timing, mediaCounts, row)),
                  _flexImages,
                  Alignment.center,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _imagesButton(BuildContext context, WidgetRef ref,
      OperationReportRow row, int count) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => _openPhotos(context, ref, row.operation),
      borderRadius: Radii.all,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              count > 0 ? Icons.photo_library : Icons.add_photo_alternate_outlined,
              size: 18,
              color: count > 0
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            if (count > 0) ...[
              const SizedBox(width: 4),
              Text('$count', style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openPhotos(
      BuildContext context, WidgetRef ref, StudyOperation op) async {
    final timing = ref.read(timingRepositoryProvider);
    final instanceId = await timing.ensureInstanceId(
      observationId: observationId ?? await timing.ensureObservationId(studyId),
      studyOperationId: op.id,
    );
    if (!context.mounted) return;
    await showMediaGallery(
      context,
      ownerType: MediaOwnerType.operationInstance,
      ownerId: instanceId,
      title: op.name,
    );
  }

  int _photoCount(Map<String, OperationTiming> timing,
      Map<String, int> mediaCounts, OperationReportRow row) {
    final id = timing[row.operation.id]?.instance?.id;
    return id == null ? 0 : (mediaCounts[id] ?? 0);
  }

  Widget _efficiency(ThemeData theme, double? efficiency) {
    if (efficiency == null) {
      return Text('—',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant));
    }
    final pct = efficiency * 100;
    // ≥100% = met/beat the reference standard (favourable).
    final color = pct >= 100
        ? categoryColor(OperationCategory.productive)
        : categoryColor(OperationCategory.unproductive);
    return Text('${pct.toStringAsFixed(0)}%', style: TextStyle(color: color));
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
      );
}

// --- widgets -----------------------------------------------------------------

/// The report's finding (issue #33): how much of the work adds value, as the
/// largest figure on the page, the largest waste named under it, and the
/// category bar it comes from beside it.
///
/// The ratio is the Pareto's complement told the other way round: the bar
/// shows all three categories, the figure says the one that matters, and the
/// waste line says where to look first. A study with no waste has no waste
/// line, rather than a line saying there is none.
class _Headline extends StatelessWidget {
  const _Headline({required this.report});

  final TimeStudyReport report;

  /// Below this the bar goes under the figure instead of beside it.
  static const _sideBySideFrom = 720.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final top = report.wastePareto.isEmpty ? null : report.wastePareto.first;

    final finding = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The label the old tile carried, kept for whoever hovers or reads
        // the screen aloud.
        Tooltip(
          message: l10n.timingValueAddedRatio,
          child: Text(
            '${(report.valueAddedRatio * 100).toStringAsFixed(1)}%',
            style: theme.textTheme.displayLarge,
          ),
        ),
        const SizedBox(height: 8),
        Text(l10n.reportHeadlineCaption, style: theme.textTheme.bodyLarge),
        if (top != null && top.ms > 0) ...[
          const SizedBox(height: 4),
          Text(
            l10n.reportTopWaste(
              top.subtype != null
                  ? subtypeName(l10n, top.subtype!)
                  : l10n.wasteUnlabeled,
              formatHmsd(top.ms),
            ),
            style: theme.textTheme.bodySmall?.copyWith(color: Palette.danger),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= _sideBySideFrom
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    finding,
                    const SizedBox(width: 56),
                    Expanded(child: _RollupBar(report: report)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    finding,
                    const SizedBox(height: 20),
                    _RollupBar(report: report),
                  ],
                ),
    );
  }
}

/// 100% stacked bar of work content by category, its legend inline under it.
/// Each entry names its category, so identity never rests on colour alone
/// (the amber/green/red are semantic status colours).
class _RollupBar extends StatelessWidget {
  const _RollupBar({required this.report});

  final TimeStudyReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final total = report.totalWorkContentMs;
    final cats = [
      for (final c in OperationCategory.values)
        if ((report.workContentByCategory[c] ?? 0) > 0)
          (c, report.workContentByCategory[c]!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 28,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cats.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: cats[i].$2,
                  child: ColoredBox(color: categoryColor(cats[i].$1)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 22,
          runSpacing: 6,
          children: [
            for (final (c, ms) in cats)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CategorySwatch(c),
                  const SizedBox(width: 8),
                  Text(
                    l10n.reportCategoryLegend(
                      categoryLabel(l10n, c),
                      formatHmsd(ms),
                      '${(ms / total * 100).toStringAsFixed(1)}%',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// The run's figures in one row, divided by hairlines rather than set on grey
/// cards (DESIGN.md §7.1). The value-added ratio is not here: it is the
/// headline.
class _FigureStrip extends StatelessWidget {
  const _FigureStrip({required this.report});

  final TimeStudyReport report;

  /// Narrower than this per figure and the row wraps instead.
  static const _minFigureWidth = 132.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final r = report;
    final figures = [
      (l10n.reportTotalElapsed, formatHmsd(r.totalElapsedMs)),
      (l10n.reportWorkContent, formatHmsd(r.totalWorkContentMs)),
      // Real overlap (swept from the segments) — not work content, which
      // sums operations and double-counts it.
      (l10n.reportSimultaneous, formatHmsd(r.simultaneousMs)),
      (l10n.reportUnattributed, formatHmsd(r.unattributedMs)),
      (
        l10n.reportEfficiency,
        r.efficiency == null
            ? '—'
            : '${(r.efficiency! * 100).toStringAsFixed(0)}%'
      ),
    ];
    final line = BorderSide(color: theme.colorScheme.outlineVariant);

    Widget figure(int i, {double? width}) => Container(
          width: width,
          padding: EdgeInsets.fromLTRB(i == 0 ? 0 : 18, 14, 18, 14),
          decoration: BoxDecoration(
            border: i == 0 ? null : Border(left: line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(figures[i].$1,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(figures[i].$2, style: theme.textTheme.titleLarge),
            ],
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: line, bottom: line)),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= _minFigureWidth * figures.length
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < figures.length; i++)
                          Expanded(child: figure(i)),
                      ],
                    ),
                  )
                : Wrap(
                    children: [
                      for (var i = 0; i < figures.length; i++)
                        figure(i, width: _minFigureWidth + 18),
                    ],
                  ),
      ),
    );
  }
}

/// Ranked waste bars — a single-series magnitude chart, so one hue (the waste
/// status colour) for every bar; identity is carried by the text label.
class _ParetoChart extends StatelessWidget {
  const _ParetoChart({required this.report});

  final TimeStudyReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final color = categoryColor(OperationCategory.unproductive);
    final max = report.wastePareto.first.ms;
    final label = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      children: [
        for (final bar in report.wastePareto)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                // The timeline's gutter, so the two charts share an edge.
                SizedBox(
                  width: TimelineGantt.labelWidth,
                  child: Text(
                    bar.subtype != null
                        ? subtypeName(l10n, bar.subtype!)
                        : l10n.wasteUnlabeled,
                    style: label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: max == 0 ? 0 : bar.ms / max,
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: Radii.all,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatHmsd(bar.ms), style: label),
              ],
            ),
          ),
      ],
    );
  }
}
