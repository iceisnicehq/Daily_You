import 'package:daily_you/config_provider.dart';
import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/time_manager.dart';
import 'package:flutter/material.dart';

extension GoalVisuals on Goal {
  /// Icon shown when the goal has no icon of its own set.
  IconData get fallbackIcon => Icons.flag_rounded;

  /// Resolves the goal's color against the theme; a null [Goal.color] means
  /// no color has been chosen, so the theme default applies instead.
  Color resolvedColor(BuildContext context, {Color? fallback}) {
    if (color != null) return Color(color!);
    return fallback ?? Theme.of(context).colorScheme.primary;
  }

  /// A short human description of the schedule, e.g. "3 days a week" or
  /// "Mon, Thu". Weekdays are listed starting from the user's first day of
  /// the week.
  String frequencyDescription(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (frequencyType == GoalFrequencyType.timesPerWeek) {
      return weeklyTarget == 7
          ? l10n.goalEveryDayValue
          : l10n.goalTimesPerWeekValue(weeklyTarget);
    }

    final selected = scheduledWeekdays;
    if (selected.isEmpty) return l10n.goalSpecificDaysEmpty;
    if (selected.length == 7) return l10n.goalEveryDayValue;

    // daysOfWeekLabels is Monday-first, so weekday N sits at index N - 1.
    final labels = TimeManager.daysOfWeekLabels(context);
    final firstDayIndex =
        ConfigProvider.instance.getFirstDayOfWeekIndex(context);
    final ordered = [
      for (var offset = 0; offset < 7; offset++)
        (firstDayIndex + offset) % 7,
    ].where((index) => selected.contains(index + 1));

    return ordered.map((index) => labels[index]).join(', ');
  }
}
