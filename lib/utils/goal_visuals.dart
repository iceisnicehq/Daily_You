import 'package:daily_you/models/goal.dart';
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
}
