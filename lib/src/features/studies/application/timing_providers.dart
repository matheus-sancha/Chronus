import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database.dart';
import '../../../data/database/database_providers.dart';
import '../data/observation_repository.dart';
import '../data/timing_repository.dart';

part 'timing_providers.g.dart';

@riverpod
TimingRepository timingRepository(Ref ref) {
  return TimingRepository(ref.watch(appDatabaseProvider));
}

@riverpod
ObservationRepository observationRepository(Ref ref) {
  return ObservationRepository(ref.watch(appDatabaseProvider));
}

/// Every test of a study, in order, each with its completeness (§11.1).
final testsProvider =
    StreamProvider.family<List<TestSummary>, String>((ref, studyId) {
  return ref.watch(observationRepositoryProvider).watchTests(studyId);
});

/// One test by id — what a test workspace titles itself from.
final testProvider =
    StreamProvider.family<Observation, String>((ref, observationId) {
  return ref.watch(observationRepositoryProvider).watchById(observationId);
});

/// Every instance in a study, across its tests — the sampling report's input.
final studyInstancesProvider =
    StreamProvider.family<List<OperationInstance>, String>((ref, studyId) {
  return ref.watch(timingRepositoryProvider).watchInstancesForStudy(studyId);
});

/// Every segment in a study, across its tests.
final studySegmentsProvider =
    StreamProvider.family<List<OperationTimeSegment>, String>((ref, studyId) {
  return ref.watch(timingRepositoryProvider).watchSegmentsForStudy(studyId);
});

// Hand-written (Drift-typed) providers — see projects_providers.dart.

/// A study's first test, or null before any timing.
///
/// Keyed by study, unlike the two below — it is how a Time Study screen finds
/// the one test it works in. §11.1 replaces it with a test the route carries.
final observationProvider =
    StreamProvider.family<Observation?, String>((ref, studyId) {
  return ref.watch(timingRepositoryProvider).watchObservation(studyId);
});

/// Per-operation timing records within one test.
final operationInstancesProvider =
    StreamProvider.family<List<OperationInstance>, String>((ref, observationId) {
  return ref.watch(timingRepositoryProvider).watchInstances(observationId);
});

/// Every timed segment in one test (across all its operations).
final operationSegmentsProvider =
    StreamProvider.family<List<OperationTimeSegment>, String>(
        (ref, observationId) {
  return ref.watch(timingRepositoryProvider).watchSegments(observationId);
});
