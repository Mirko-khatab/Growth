import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatters.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/gym_models.dart';

extension GymLabels on AppLocalizations {
  String muscle(String key) => switch (key) {
        'chest' => muscleChest,
        'back' => muscleBack,
        'shoulders' => muscleShoulders,
        'legs' => muscleLegs,
        'arms' => muscleArms,
        'core' => muscleCore,
        'cardio' => muscleCardio,
        _ => muscleFullBody,
      };

  String metric(Metric m) => switch (m) {
        Metric.weight_reps => metricWeightReps,
        Metric.reps => metricReps,
        Metric.duration => metricDuration,
      };
}

extension GymFmt on Fmt {
  String kg(double v) => decimal(v);

  /// "60×10", "12", "45s" — one set the way a lifter writes it.
  String setText(LoggedSet s) => n(switch (s) {
        LoggedSet(durationSec: final sec?) => '${sec}s',
        LoggedSet(weightKg: final w?) => '${kg(w)}×${s.reps ?? 0}',
        _ => '${s.reps ?? 0}',
      });

  /// "60×10, 60×9, 60×8" — last session's working sets.
  String setsLine(List<LoggedSet> sets) => sets.where((s) => !s.isWarmup).map(setText).join(', ');

  String suggestion(Suggestion s) => n(switch (s.kind) {
        SuggestionKind.increase => l10n.gymSuggestIncrease(kg(s.weightKg!), s.reps!),
        SuggestionKind.repeat => l10n.gymSuggestRepeat(kg(s.weightKg!), s.reps!),
        SuggestionKind.deload => l10n.gymSuggestDeload(kg(s.weightKg!), s.reps!),
        SuggestionKind.first_time => s.reps == 0 ? l10n.gymNoHistory : l10n.gymSuggestFirst(s.reps!),
        SuggestionKind.more_reps => l10n.gymSuggestMoreReps(s.reps!),
        SuggestionKind.more_time => l10n.gymSuggestMoreTime(s.durationSec!),
      });
}

IconData suggestionIcon(SuggestionKind k) => switch (k) {
      SuggestionKind.increase || SuggestionKind.more_reps || SuggestionKind.more_time => Icons.trending_up_rounded,
      SuggestionKind.deload => Icons.trending_down_rounded,
      SuggestionKind.repeat => Icons.trending_flat_rounded,
      SuggestionKind.first_time => Icons.flag_rounded,
    };

IconData muscleIcon(String key) => switch (key) {
      'cardio' => Icons.directions_run_rounded,
      'core' => Icons.self_improvement_rounded,
      'legs' => Icons.directions_walk_rounded,
      _ => Icons.fitness_center_rounded,
    };
