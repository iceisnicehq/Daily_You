import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/pages/settings/goals_settings.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/widgets/delete_confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Archived goals, which can be restored or deleted for good.
class GoalsArchivePage extends StatelessWidget {
  const GoalsArchivePage({super.key});

  Future<void> _confirmDelete(BuildContext context, Goal goal) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<GoalsProvider>();
    final completions = provider.completionCountForGoal(goal.id!);
    final confirmed = await showDeleteConfirmDialog(
      context,
      message: l10n.goalDeleteMessage(completions, goal.name),
    );
    if (confirmed) {
      await provider.remove(goal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = Provider.of<GoalsProvider>(context);
    final archivedGoals = provider.archivedGoals;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.goalArchiveTitle),
        centerTitle: true,
      ),
      body: archivedGoals.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: Text(l10n.goalArchiveEmpty),
              ),
            )
          : ListView.builder(
              itemCount: archivedGoals.length,
              itemBuilder: (context, index) {
                final goal = archivedGoals[index];
                return GoalListRow(
                  key: ValueKey('archived_goal_${goal.id}'),
                  goal: goal,
                  completions: provider.completionCountForGoal(goal.id!),
                  onTap: () => provider.restore(goal),
                  trailing: [
                    IconButton(
                      icon: const Icon(Icons.unarchive_rounded),
                      tooltip: l10n.goalRestoreAction,
                      onPressed: () => provider.restore(goal),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_forever_rounded),
                      tooltip:
                          MaterialLocalizations.of(context).deleteButtonTooltip,
                      onPressed: () => _confirmDelete(context, goal),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
