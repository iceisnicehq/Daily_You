import 'package:daily_you/config_provider.dart';
import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/pages/edit_goal_page.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/time_manager.dart';
import 'package:daily_you/utils/goal_stats.dart';
import 'package:daily_you/utils/goal_visuals.dart';
import 'package:daily_you/widgets/goal_month_calendar.dart';
import 'package:daily_you/widgets/tag_icon_glyph.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Everything recorded about one goal: its schedule, its statistics, and a
/// month calendar of when it was completed.
class GoalDetailPage extends StatelessWidget {
  final int goalId;

  const GoalDetailPage({super.key, required this.goalId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final goalsProvider = Provider.of<GoalsProvider>(context);
    final configProvider = Provider.of<ConfigProvider>(context);

    final goal =
        goalsProvider.goals.where((entry) => entry.id == goalId).firstOrNull;
    // The goal can vanish while this page is open, if it was deleted from the
    // editor pushed on top of it.
    if (goal == null) return const Scaffold();

    final logs = goalsProvider.logsForGoal(goalId);
    final firstDayIndex = configProvider.getFirstDayOfWeekIndex(context);
    final stats = GoalStats.calculate(
      goal,
      logs,
      firstDayOfWeek: firstDayIndex == 6 ? DateTime.sunday : firstDayIndex + 1,
    );

    final completedDays = {
      for (final entry in logs) GoalLog.normalizeDate(entry.logDate),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(goal.name, overflow: TextOverflow.ellipsis),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              allowSnapshotting: false,
              builder: (context) => AddEditGoalPage(goal: goal),
            )),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
            children: [
              _buildHeaderCard(context, l10n, goal),
              const SizedBox(height: 8),
              _buildStatsGrid(context, l10n, stats),
              const SizedBox(height: 8),
              GoalMonthCalendar(goal: goal, completedDays: completedDays),
              const SizedBox(height: 8),
              _buildMonthlyCard(context, l10n, goal, stats),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
      BuildContext context, AppLocalizations l10n, Goal goal) {
    final theme = Theme.of(context);
    final goalColor = goal.resolvedColor(context);

    return Card.filled(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: TagIconGlyph(
                  icon: goal.icon,
                  iconType: goal.iconType,
                  fallbackIcon: goal.fallbackIcon,
                  color: goalColor,
                  size: 32,
                  characterSize: 32,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    goal.frequencyDescription(context),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.goalStartedOn(
                        TimeManager.formatDate(goal.startDate, context)),
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (goal.isArchived)
              Chip(
                side: BorderSide.none,
                label: Text(l10n.goalArchivedLabel),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsGrid(
      BuildContext context, AppLocalizations l10n, GoalStats stats) {
    String streakValue(int count) => stats.streakInWeeks
        ? l10n.goalStreakWeeks(count)
        : l10n.dayCount(count);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              _StatTile(
                icon: Icons.history_rounded,
                label: l10n.goalStatLongestStreak,
                value: streakValue(stats.longestStreak),
              ),
              _StatTile(
                icon: Icons.bolt_rounded,
                label: l10n.goalStatCurrentStreak,
                value: streakValue(stats.currentStreak),
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              _StatTile(
                icon: Icons.percent_rounded,
                label: l10n.goalStatSuccessRate,
                value: stats.hasExpectations
                    ? '${(stats.successRate * 100).round()}%'
                    : '—',
              ),
              _StatTile(
                icon: Icons.check_circle_rounded,
                label: l10n.goalStatTotalCompletions,
                value: '${stats.totalCompletions}',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonthlyCard(BuildContext context, AppLocalizations l10n,
      Goal goal, GoalStats stats) {
    final theme = Theme.of(context);
    final goalColor = goal.resolvedColor(context);

    if (stats.monthly.isEmpty) {
      return Card.filled(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(l10n.goalNoCompletionsYet)),
        ),
      );
    }

    final maxCompletions = stats.monthly
        .map((month) => month.completions)
        .reduce((a, b) => a > b ? a : b);

    return Card.filled(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.goalMonthlyTitle,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            for (final month in stats.monthly)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 84,
                      child: Text(
                        TimeManager.formatMonthYear(month.month, context),
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: month.completions / maxCompletions,
                          minHeight: 12,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation(goalColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${month.completions}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 6),
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
