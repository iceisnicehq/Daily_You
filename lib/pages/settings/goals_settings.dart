import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/pages/edit_goal_page.dart';
import 'package:daily_you/pages/goal_detail_page.dart';
import 'package:daily_you/pages/settings/goals_archive_page.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/time_manager.dart';
import 'package:daily_you/utils/goal_visuals.dart';
import 'package:daily_you/widgets/tag_icon_glyph.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class GoalsSettings extends StatelessWidget {
  const GoalsSettings({super.key});

  Future<void> _openEditor(BuildContext context, Goal? goal) async {
    await Navigator.of(context).push(MaterialPageRoute(
      allowSnapshotting: false,
      builder: (context) => AddEditGoalPage(goal: goal),
    ));
  }

  Future<void> _openDetail(BuildContext context, Goal goal) async {
    await Navigator.of(context).push(MaterialPageRoute(
      allowSnapshotting: false,
      builder: (context) => GoalDetailPage(goalId: goal.id!),
    ));
  }

  Future<void> _openArchive(BuildContext context) async {
    await Navigator.of(context).push(MaterialPageRoute(
      allowSnapshotting: false,
      builder: (context) => const GoalsArchivePage(),
    ));
  }

  Future<void> _onReorder(
      GoalsProvider provider, List<Goal> activeGoals, int from, int to) async {
    if (from == to) return;
    final reordered = List<Goal>.from(activeGoals);
    final moved = reordered.removeAt(from);
    reordered.insert(to, moved);

    final updated = <Goal>[];
    for (var index = 0; index < reordered.length; index++) {
      final goal = reordered[index];
      if (goal.sortOrder != index) {
        updated.add(goal.copy(sortOrder: index));
      }
    }
    if (updated.isNotEmpty) {
      await provider.batchUpdateGoals(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = Provider.of<GoalsProvider>(context);
    final activeGoals = provider.activeGoals;
    final hasArchived = provider.archivedGoals.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsGoalsTitle),
        centerTitle: true,
        actions: [
          if (hasArchived)
            IconButton(
              icon: const Icon(Icons.archive_rounded),
              tooltip: l10n.goalArchiveTitle,
              onPressed: () => _openArchive(context),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(context, null),
        child: const Icon(Icons.add_rounded),
      ),
      body: activeGoals.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: Text(l10n.goalsEmpty),
              ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: activeGoals.length,
              onReorderItem: (from, to) =>
                  _onReorder(provider, activeGoals, from, to),
              itemBuilder: (context, index) {
                final goal = activeGoals[index];
                return GoalListRow(
                  key: ValueKey('goal_${goal.id}'),
                  goal: goal,
                  dragIndex: index,
                  completions: provider.completionCountForGoal(goal.id!),
                  onTap: () => _openDetail(context, goal),
                  onEdit: () => _openEditor(context, goal),
                );
              },
            ),
    );
  }
}

/// One goal row: icon, name, schedule summary, and completion count.
class GoalListRow extends StatelessWidget {
  final Goal goal;
  final int? dragIndex;
  final int completions;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final List<Widget> trailing;

  const GoalListRow({
    super.key,
    required this.goal,
    required this.completions,
    required this.onTap,
    this.dragIndex,
    this.onEdit,
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final goalColor = goal.resolvedColor(context);
    final reminder = goal.reminderMinutes;

    final subtitle = StringBuffer(goal.frequencyDescription(context));
    if (reminder != null) {
      subtitle.write(' · ');
      subtitle.write(TimeManager.timeOfDayString(
        context,
        TimeOfDay(hour: reminder ~/ 60, minute: reminder % 60),
      ));
    }

    return Material(
      key: key,
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              if (dragIndex != null)
                ReorderableDragStartListener(
                  index: dragIndex!,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12.0),
                    child: Icon(Icons.drag_handle_rounded, size: 20),
                  ),
                )
              else
                const SizedBox(width: 16),
              SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: TagIconGlyph(
                    icon: goal.icon,
                    iconType: goal.iconType,
                    fallbackIcon: goal.fallbackIcon,
                    color: goalColor,
                    size: 24,
                    characterSize: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      goal.name,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      subtitle.toString(),
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  l10n.goalCompletionCount(completions),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (onEdit != null)
                IconButton(
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: onEdit,
                ),
              ...trailing,
            ],
          ),
        ),
      ),
    );
  }
}
