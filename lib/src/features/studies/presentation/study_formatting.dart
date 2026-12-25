import 'package:flutter/material.dart';

import '../../../data/database/enums.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../analysis/application/sampling_report.dart';
import '../application/timing_model.dart';

String studyTypeLabel(AppLocalizations l10n, StudyType type) => switch (type) {
      StudyType.timeStudy => l10n.studyTypeTime,
      StudyType.samplingStudy => l10n.studyTypeSampling,
    };

/// Colour for an operation's time against its reference standard: amber
/// approaching, red over, default on track or not applicable.
///
/// Fixed hues, matching `categoryColor` — the meaning has to read the same on
/// any floor and under any theme. Colour is never the only carrier: the figure
/// itself and the per-row reference standard are always on screen beside it.
Color? paceColor(OperationPace? pace) => switch (pace) {
      OperationPace.approaching => const Color(0xFFF59E0B),
      OperationPace.over => const Color(0xFFDC2626),
      OperationPace.onTrack || null => null,
    };

/// The Sampling Study verdict in words — one wording for the screen, the PDF
/// and the XLSX Summary, which all read the same [SamplingAdequacy] (§11.5).
String samplingVerdictLabel(AppLocalizations l10n, SamplingAdequacy a) =>
    switch (a.state) {
      AdequacyState.adequate => l10n.samplingAdequate(a.passesRequired!),
      AdequacyState.notAdequate => l10n.samplingNotAdequate(a.shortfall),
      AdequacyState.notDeterminable => l10n.samplingNotDeterminable,
      AdequacyState.nothingTimed => l10n.samplingNothingTimed,
    };

/// "Target: 3 of 5 passes", and "Target reached" once it is (DESIGN.md §11.12).
/// One wording for the pass list, the report screen and the PDF.
String samplingTargetLabel(AppLocalizations l10n, PassTarget t) => [
      l10n.samplingTarget(t.taken, t.passes),
      if (t.isReached) l10n.samplingTargetReached,
    ].join(' · ');

/// That the target was reached and is below what the governing operation
/// calls for, naming it as §11.5 does — or null when that is not the case.
String? samplingTargetBelowNeedLabel(AppLocalizations l10n, SamplingReport r) =>
    r.targetIsBelowNeed
        ? l10n.samplingTargetBelowNeed(
            r.target!.passes,
            r.adequacy.passesRequired!,
            r.adequacy.governing!.operation.name,
          )
        : null;
