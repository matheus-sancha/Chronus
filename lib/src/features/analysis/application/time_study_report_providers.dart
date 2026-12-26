import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../studies/application/studies_providers.dart';
import '../../studies/application/timing_model.dart';
import '../../studies/application/timing_providers.dart';
import 'time_study_report.dart';

/// Which report: a study's, and the test in it. A null [observationId] means
/// the study's first test, which for a Time Study is its only one (§11.1).
typedef TimeStudyReportKey = ({String studyId, String? observationId});

/// A Time Study report with what it was built from, as every page that shows
/// or exports one needs it.
class TimeStudyReportData {
  const TimeStudyReportData({
    required this.study,
    required this.report,
    required this.timing,
  });

  /// Null until the study's row has loaded.
  final Study? study;
  final TimeStudyReport report;

  /// Per operation; what the export resolves photos through.
  final Map<String, OperationTiming> timing;
}

/// One test's report, built in one place for the Report tab and for Export on
/// the Timing tab (DESIGN.md §12.3), so the two can never disagree on what
/// goes into it.
///
/// Rebuilt when the data changes, not as a clock ticks: a running operation
/// counts up to the moment of the last change, exactly as the Report tab
/// always has.
final timeStudyReportProvider =
    Provider.family<TimeStudyReportData, TimeStudyReportKey>((ref, key) {
      final operations =
          ref.watch(studyOperationsProvider(key.studyId)).value ??
          const <StudyOperation>[];
      final resolvedId =
          key.observationId ??
          ref.watch(observationProvider(key.studyId)).value?.id;
      final instances = resolvedId == null
          ? const <OperationInstance>[]
          : (ref.watch(operationInstancesProvider(resolvedId)).value ??
                const <OperationInstance>[]);
      final segments = resolvedId == null
          ? const <OperationTimeSegment>[]
          : (ref.watch(operationSegmentsProvider(resolvedId)).value ??
                const <OperationTimeSegment>[]);
      final subtypes = ref.watch(subtypesProvider).value ?? const [];

      final timing = timingByOperation(
        instances: instances,
        segments: segments,
      );
      return TimeStudyReportData(
        study: ref.watch(studyByIdProvider(key.studyId)).value,
        report: buildTimeStudyReport(
          operations: operations,
          timing: timing,
          subtypeById: {for (final s in subtypes) s.id: s},
          segments: segments,
        ),
        timing: timing,
      );
    });
