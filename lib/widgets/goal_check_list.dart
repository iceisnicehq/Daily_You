import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/utils/goal_visuals.dart';
import 'package:daily_you/widgets/tag_icon_glyph.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// The goals due on [date], each with a checkbox.
///
/// Completions are keyed by day rather than by log, so a tap is written
/// straight through instead of being saved along with the surrounding entry.
class GoalCheckList extends StatelessWidget {
  final DateTime date;

  const GoalCheckList({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final goalsProvider = Provider.of<GoalsProvider>(context);
    final goals = goalsProvider.goalsForDate(date);
    if (goals.isEmpty) return const SizedBox.shrink();

    final completed = goalsProvider.completedGoalIdsForDate(date);

    return Card.filled(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                l10n.settingsGoalsTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final goal in goals)
              _GoalCheckRow(
                goal: goal,
                checked: completed.contains(goal.id),
                onChanged: (value) => goalsProvider.setCompleted(
                  goal.id!,
                  date,
                  value,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GoalCheckRow extends StatelessWidget {
  final Goal goal;
  final bool checked;
  final ValueChanged<bool> onChanged;

  const _GoalCheckRow({
    required this.goal,
    required this.checked,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goalColor = goal.resolvedColor(context);

    return InkWell(
      onTap: () => onChanged(!checked),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (value) => onChanged(value ?? false),
            ),
            SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: TagIconGlyph(
                  icon: goal.icon,
                  iconType: goal.iconType,
                  fallbackIcon: goal.fallbackIcon,
                  color: goalColor,
                  size: 20,
                  characterSize: 20,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                goal.name,
                overflow: TextOverflow.fade,
                softWrap: false,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15,
                  color: checked
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                  decoration: checked ? TextDecoration.lineThrough : null,
                  decorationColor: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
