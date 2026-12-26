import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/tokens.dart';
import '../../../common/duration_format.dart';
import '../../../common/figure_strip.dart';
import '../../../common/page_layout.dart';
import '../../../data/database/database.dart';
import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/presentation/classification_labels.dart';
import '../../export/application/export_payload.dart';
import '../../export/presentation/export_button.dart';
import '../../studies/application/studies_providers.dart';
import '../../studies/application/timing_model.dart';
import '../../studies/application/timing_providers.dart';
import '../../studies/presentation/study_formatting.dart';
import '../../studies/presentation/study_header.dart';
import '../application/sampling_report.dart';
import '../application/time_study_report.dart';
import 'timeline_gantt.dart';

/// The aggregate Sampling Study report (DESIGN.md §11.6).
///
/// No Gantt, no elapsed, no simultaneous — those describe one run and mean
/// nothing summed across tests. A single test keeps its own Time Study report,
/// opened from the test list.
class SamplingReportScreen extends ConsumerWidget {
  const SamplingReportScreen({
    super.key,
    required this.projectId,
    required this.studyId,
  });

  final String projectId;
  final String studyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final study = ref.watch(studyByIdProvider(studyId)).value;
    final operations = ref.watch(studyOperationsProvider(studyId)).value ??
        const <StudyOperation>[];
    final tests = ref.watch(testsProvider(studyId)).value ?? const [];
    final instances = ref.watch(studyInstancesProvider(studyId)).value ??
        const <OperationInstance>[];
    final segments = ref.watch(studySegmentsProvider(studyId)).value ??
        const <OperationTimeSegment>[];
    final subtypes = ref.watch(subtypesProvider).value ?? const [];

    if (study == null) {
      return Scaffold(
        appBar: StudyHeader(
          projectId: projectId,
          studyId: studyId,
          tab: StudyTab.sampling,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    // Instances and segments arrive as two flat lists for the whole study; the
    // per-test timing each test's column is built from is bucketed here, once.
    final segmentsByInstance = <String, List<OperationTimeSegment>>{};
    for (final segment in segments) {
      (segmentsByInstance[segment.operationInstanceId] ??= []).add(segment);
    }
    final instancesByTest = <String, List<OperationInstance>>{};
    for (final instance in instances) {
      (instancesByTest[instance.observationId] ??= []).add(instance);
    }

    final subtypeById = {for (final s in subtypes) s.id: s};

    // Built once and used twice: the aggregate report reads the timing, and the
    // export's per-test appendix reads the same Time Study reports the test
    // list would open — so the artifact cannot disagree with the screen.
    final perTest = [
      for (final test in tests)
        (
          observation: test.observation,
          instances: instancesByTest[test.id] ?? const <OperationInstance>[],
          segments: [
            for (final instance in instancesByTest[test.id] ?? const [])
              ...?segmentsByInstance[instance.id],
          ],
        ),
    ];
    final timingByTest = {
      for (final test in perTest)
        test.observation.id: timingByOperation(
          instances: test.instances,
          segments: test.segments,
        ),
    };

    final report = buildSamplingReport(
      operations: operations,
      tests: [
        for (final test in perTest)
          TestTiming(
            observation: test.observation,
            timingByOperation: timingByTest[test.observation.id]!,
          ),
      ],
      subtypeById: subtypeById,
      confidenceLevel: study.confidenceLevel,
      relativePrecision: study.relativePrecision,
      targetTests: study.targetPasses,
    );

    final hasAnything = report.rows.any((r) => r.statistics != null);

    return Scaffold(
      appBar: StudyHeader(
        projectId: projectId,
        studyId: studyId,
        tab: StudyTab.sampling,
        actions: [
          // Same gate as the body: nothing timed, nothing worth exporting.
          if (hasAnything)
            ExportButton.sampling(
              study: study,
              sampling: report,
              tests: [
                for (final test in perTest)
                  TestExport(
                    observation: test.observation,
                    report: buildTimeStudyReport(
                      operations: operations,
                      timing: timingByTest[test.observation.id]!,
                      subtypeById: subtypeById,
                      segments: test.segments,
                    ),
                  ),
              ],
              // Photos are resolved from timing; any test's map keys the same
              // operations, so the first is as good as another.
              timing: timingByTest.values.isEmpty
                  ? const {}
                  : timingByTest.values.first,
            ),
        ],
      ),
      body: !hasAnything
          ? Center(child: Text(l10n.samplingReportEmpty))
          // The Report's order: the finding, the figures it rests on, then the
          // evidence (DESIGN.md §12.6).
          : ListView(
              padding: PageHeader.bodyPadding,
              children: [
                _Adequacy(report: report),
                const SizedBox(height: 28),
                SectionTitle(l10n.samplingStatisticsTitle),
                _StatisticsTable(report: report),
                const SizedBox(height: 28),
                SectionTitle(l10n.samplingReadingsTitle),
                _ReadingsMatrix(report: report),
                if (report.wastePareto.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  SectionTitle(l10n.reportParetoTitle),
                  _WasteList(report: report),
                ],
              ],
            ),
    );
  }
}

/// The headline: tests taken, whether that is enough, and what decides.
class _Adequacy extends StatelessWidget {
  const _Adequacy({required this.report});

  final SamplingReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final adequacy = report.adequacy;

    final verdict = samplingVerdictLabel(l10n, adequacy);
    final colour = switch (adequacy.state) {
      AdequacyState.adequate => Palette.gain,
      AdequacyState.notAdequate => theme.colorScheme.error,
      AdequacyState.notDeterminable ||
      AdequacyState.nothingTimed =>
        theme.colorScheme.outline,
    };

    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    // On the page rather than on a card: the verdict is the largest thing on
    // it, as the value-added ratio is on the Report (issue #34).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.samplingCriteria(
            _trimZeroes(report.confidenceLevel * 100),
            _trimZeroes(report.relativePrecision * 100),
          ),
          style: muted,
        ),
        const SizedBox(height: 6),
        Text(
          l10n.samplingTestsTaken(adequacy.testsTaken),
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 8),
        Text(
          verdict,
          style: theme.textTheme.titleMedium?.copyWith(color: colour),
        ),
        // The analyst's plan, beside the verdict and never instead of it:
        // reaching it does not make the study adequate (§11.12).
        if (report.target != null)
          Text(samplingTargetLabel(l10n, report.target!)),
        // Naming the binding operation is what turns the verdict into an
        // instruction rather than a grade (§11.5).
        if (adequacy.governing != null)
          Text(l10n.samplingGovernedBy(adequacy.governing!.operation.name)),
        if (samplingTargetBelowNeedLabel(l10n, report) case final below?)
          Text(below, style: TextStyle(color: theme.colorScheme.error)),
        // Coverage, reported separately: incomplete is not inadequate.
        if (adequacy.neverTimed.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            l10n.samplingNeverTimed(
                adequacy.neverTimed.map((o) => o.name).join(', ')),
            style: muted,
          ),
        ],
        const SizedBox(height: 28),
        // Two figures, so held to the width the Report gives two of its five
        // rather than stretched across the page.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: FigureStrip(figures: [
            (
              l10n.samplingMeanWorkContent,
              formatHmsd(report.meanWorkContentMs.round()),
            ),
            if (report.efficiency != null)
              (
                l10n.reportEfficiency,
                '${(report.efficiency! * 100).round()}%',
              ),
          ]),
        ),
        // Disclosure, always — never a quietly shrunken n (§11.3, §11.4).
        if (report.excludedReadingCount > 0 ||
            report.manualReadingCount > 0) ...[
          const SizedBox(height: 8),
          Text(
            [
              if (report.excludedReadingCount > 0)
                l10n.samplingExcludedNote(report.excludedReadingCount),
              if (report.manualReadingCount > 0)
                l10n.samplingManualNote(report.manualReadingCount),
            ].join(' · '),
            style: muted,
          ),
        ],
      ],
    );
  }
}

class _StatisticsTable extends StatelessWidget {
  const _StatisticsTable({required this.report});

  final SamplingReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final governingId = report.adequacy.governing?.operation.id;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        columns: [
          DataColumn(label: Text(l10n.studyOperationsSection)),
          DataColumn(label: Text(l10n.samplingCount), numeric: true),
          DataColumn(label: Text(l10n.samplingMean), numeric: true),
          DataColumn(label: Text(l10n.samplingRange), numeric: true),
          DataColumn(label: Text(l10n.samplingStdDev), numeric: true),
          DataColumn(label: Text(l10n.samplingCv), numeric: true),
          DataColumn(label: Text(l10n.samplingRequired), numeric: true),
        ],
        rows: [
          for (final row in report.rows)
            DataRow(cells: [
              DataCell(Row(
                children: [
                  Text(row.operation.name),
                  if (row.operation.isUnplanned) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: l10n.samplingUnplannedNote,
                      child: Icon(Icons.info_outline,
                          size: 14, color: theme.colorScheme.outline),
                    ),
                  ],
                  if (row.operation.id == governingId) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.arrow_back,
                        size: 14, color: theme.colorScheme.error),
                  ],
                ],
              )),
              DataCell(Text(row.statistics == null
                  ? '—'
                  : '${row.statistics!.count}')),
              DataCell(Text(row.statistics == null
                  ? '—'
                  : formatHmsd(row.statistics!.mean.round()))),
              DataCell(Text(row.statistics == null
                  ? '—'
                  : formatHmsd(row.statistics!.range))),
              DataCell(Text(row.statistics?.standardDeviation == null
                  ? '—'
                  : formatHmsd(row.statistics!.standardDeviation!.round()))),
              DataCell(Text(row.statistics?.coefficientOfVariation == null
                  ? '—'
                  : '${(row.statistics!.coefficientOfVariation! * 100)
                      .toStringAsFixed(1)}%')),
              DataCell(Text(_requiredLabel(row))),
            ]),
        ],
      ),
    );
  }

  String _requiredLabel(SamplingReportRow row) {
    if (!row.countsTowardVerdict) return '—';
    final required = row.sampleSize?.required_;
    if (required == null) return '—';
    return '$required${row.includedCount >= required ? ' ✓' : ''}';
  }
}

/// Operations down, tests across — the shape of the paper form, and where a
/// reading is excluded from.
class _ReadingsMatrix extends ConsumerWidget {
  const _ReadingsMatrix({required this.report});

  final SamplingReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        columns: [
          DataColumn(label: Text(l10n.studyOperationsSection)),
          for (final test in report.tests)
            DataColumn(
              numeric: true,
              label: Text(
                '${test.number}',
                style: test.isExcluded
                    ? const TextStyle(decoration: TextDecoration.lineThrough)
                    : null,
              ),
            ),
        ],
        rows: [
          for (final row in report.rows)
            DataRow(cells: [
              DataCell(Text(row.operation.name)),
              for (final reading in row.readings)
                DataCell(
                  _ReadingCell(reading: reading),
                  onTap: reading.ms == null
                      ? null
                      : () => _toggle(context, ref, row, reading),
                ),
            ]),
        ],
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    SamplingReportRow row,
    Reading reading,
  ) async {
    final l10n = AppLocalizations.of(context);
    final timing = ref.read(timingRepositoryProvider);

    // A reading excluded because its whole test was cannot be rescued on its
    // own — putting it back means putting the test back, which is a test-list
    // action. Saying so beats a control that appears to do nothing.
    if (reading.excludedBy == ExcludedBy.test) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.readingExcludedByTest)),
      );
      return;
    }

    if (reading.excludedBy == ExcludedBy.reading) {
      await timing.setReadingExcluded(
        observationId: reading.observationId,
        studyOperationId: row.operation.id,
        excluded: false,
      );
      return;
    }

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ExcludeReadingDialog(
        title: l10n.readingExcludeTitle(row.operation.name, reading.testNumber),
      ),
    );
    if (reason == null) return;
    await timing.setReadingExcluded(
      observationId: reading.observationId,
      studyOperationId: row.operation.id,
      excluded: true,
      reason: reason,
    );
  }
}

class _ReadingCell extends StatelessWidget {
  const _ReadingCell({required this.reading});

  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (reading.ms == null) return const Text('—');

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatHmsd(reading.ms!),
          style: reading.isExcluded
              ? theme.textTheme.bodyMedium?.copyWith(
                  decoration: TextDecoration.lineThrough,
                  color: theme.colorScheme.outline,
                )
              : null,
        ),
        // Typed rather than measured — the same disclosure the Gantt makes by
        // hatching (§11.4).
        if (reading.isManual) ...[
          const SizedBox(width: 4),
          Icon(Icons.edit_outlined, size: 12, color: theme.colorScheme.outline),
        ],
      ],
    );
  }
}

class _ExcludeReadingDialog extends StatefulWidget {
  const _ExcludeReadingDialog({required this.title});

  final String title;

  @override
  State<_ExcludeReadingDialog> createState() => _ExcludeReadingDialogState();
}

class _ExcludeReadingDialogState extends State<_ExcludeReadingDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.readingExcludeMessage),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.testExcludeReasonHint),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.readingExclude),
        ),
      ],
    );
  }
}

/// Ranked waste bars in the waste colour, drawn as the Report draws its
/// Pareto, so the two read as one chart.
class _WasteList extends StatelessWidget {
  const _WasteList({required this.report});

  final SamplingReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final worst = report.wastePareto.first.ms;
    final label = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      children: [
        for (final bar in report.wastePareto)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(
                  width: TimelineGantt.labelWidth,
                  child: Text(
                    bar.subtype == null
                        ? categoryLabel(l10n, OperationCategory.unproductive)
                        : subtypeName(l10n, bar.subtype!),
                    style: label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: worst == 0 ? 0 : bar.ms / worst,
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: categoryColor(OperationCategory.unproductive),
                          borderRadius: Radii.all,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatHmsd(bar.ms.round()), style: label),
              ],
            ),
          ),
      ],
    );
  }
}

String _trimZeroes(double value) {
  final rounded = value.toStringAsFixed(1);
  return rounded.endsWith('.0') ? rounded.substring(0, rounded.length - 2) : rounded;
}
