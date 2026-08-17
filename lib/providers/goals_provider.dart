import 'dart:math';

import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/database/goal_dao.dart';
import 'package:daily_you/database/goal_log_dao.dart';
import 'package:daily_you/goal_notification_manager.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:flutter/material.dart';

class GoalsProvider with ChangeNotifier {
  static final GoalsProvider instance = GoalsProvider._init();

  GoalsProvider._init();

  List<Goal> goals = List.empty();

  List<GoalLog> _goalLogs = List.empty();
  List<GoalLog> get goalLogs => _goalLogs;

  /// Completed goal ids keyed by normalized day, for O(1) calendar lookups.
  Map<DateTime, Set<int>> _completedIdsByDate = const {};

  /// Completions keyed by goal, newest day first, for stats and streaks.
  Map<int, List<GoalLog>> _logsByGoal = const {};

  List<Goal> get activeGoals =>
      goals.where((goal) => goal.status == GoalStatus.active).toList();

  List<Goal> get archivedGoals =>
      goals.where((goal) => goal.status == GoalStatus.archived).toList();

  void _setGoalLogs(List<GoalLog> updated) {
    _goalLogs = updated;
    final byDate = <DateTime, Set<int>>{};
    final byGoal = <int, List<GoalLog>>{};
    for (final log in updated) {
      final day = GoalLog.normalizeDate(log.logDate);
      (byDate[day] ??= <int>{}).add(log.goalId);
      (byGoal[log.goalId] ??= []).add(log);
    }
    for (final logs in byGoal.values) {
      logs.sort((a, b) => b.logDate.compareTo(a.logDate));
    }
    _completedIdsByDate = byDate;
    _logsByGoal = byGoal;
  }

  Future<void> load() async {
    goals = await GoalDao.getAll();
    _setGoalLogs(await GoalLogDao.getAll());
    notifyListeners();
  }

  /// Fills the provider from memory instead of the database, so the read-side
  /// lookups can be tested without opening one.
  @visibleForTesting
  void seedForTest({List<Goal> goals = const [], List<GoalLog> logs = const []}) {
    this.goals = goals;
    _setGoalLogs(logs);
  }

  // Goal CRUD

  Future<Goal> add(Goal goal) async {
    final nextOrder = goals.isEmpty
        ? 0
        : goals.map((existing) => existing.sortOrder).reduce(max) + 1;
    final goalWithId = await GoalDao.add(goal.copy(sortOrder: nextOrder));
    goals = [...goals, goalWithId];
    await AppDatabase.instance.updateExternalDatabase();
    // Reminders are armed here rather than at the call sites so no edit path
    // can leave a goal's alarm out of step with its schedule.
    await GoalNotificationManager.instance.schedule(goalWithId);
    notifyListeners();
    return goalWithId;
  }

  Future<void> update(Goal goal) async {
    await GoalDao.update(goal);
    goals = [
      for (final existing in goals) existing.id == goal.id ? goal : existing
    ];
    await AppDatabase.instance.updateExternalDatabase();
    // Also clears the alarm when the reminder was removed or the goal was
    // archived, since neither yields a next reminder time.
    await GoalNotificationManager.instance.schedule(goal);
    notifyListeners();
  }

  /// Deletes the goal along with its completion history.
  Future<void> remove(Goal goal) async {
    await GoalLogDao.removeAllForGoal(goal.id!);
    _setGoalLogs(_goalLogs.where((log) => log.goalId != goal.id).toList());
    await GoalDao.remove(goal.id!);
    goals = goals.where((existing) => existing.id != goal.id).toList();
    await AppDatabase.instance.updateExternalDatabase();
    await GoalNotificationManager.instance.cancel(goal.id!);
    notifyListeners();
  }

  /// Archives the goal, keeping its history so stats stay intact.
  Future<void> archive(Goal goal) async {
    await update(goal.copy(
      status: GoalStatus.archived,
      timeModified: DateTime.now(),
    ));
  }

  Future<void> restore(Goal goal) async {
    await update(goal.copy(
      status: GoalStatus.active,
      timeModified: DateTime.now(),
    ));
  }

  Future<void> batchUpdateGoals(List<Goal> updatedGoals) async {
    // Apply in-memory first so a reorderable list doesn't snap back while the
    // DB writes below are still in flight.
    final updatedMap = {for (final goal in updatedGoals) goal.id: goal};
    goals = [for (final existing in goals) updatedMap[existing.id] ?? existing]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    notifyListeners();
    for (final goal in updatedGoals) {
      await GoalDao.update(goal);
    }
    await AppDatabase.instance.updateExternalDatabase();
  }

  // Completions

  /// Goal ids completed on [date].
  Set<int> completedGoalIdsForDate(DateTime date) =>
      _completedIdsByDate[GoalLog.normalizeDate(date)] ?? const {};

  bool isCompleted(int goalId, DateTime date) =>
      completedGoalIdsForDate(date).contains(goalId);

  /// Completions for [goalId], newest day first.
  List<GoalLog> logsForGoal(int goalId) => _logsByGoal[goalId] ?? const [];

  int completionCountForGoal(int goalId) => logsForGoal(goalId).length;

  /// Active goals that should be offered for completion on [date].
  List<Goal> goalsScheduledForDate(DateTime date) =>
      activeGoals.where((goal) => goal.isScheduledOn(date)).toList();

  /// Active goals to show on a log for [date]: those scheduled that day, plus
  /// any already completed then. Editing a goal's weekdays afterwards would
  /// otherwise strand a completion with no way to undo it.
  List<Goal> goalsForDate(DateTime date) {
    final completed = completedGoalIdsForDate(date);
    return activeGoals
        .where((goal) =>
            goal.isScheduledOn(date) || completed.contains(goal.id))
        .toList();
  }

  /// Marks [goalId] complete or incomplete on [date].
  Future<void> setCompleted(int goalId, DateTime date, bool completed) async {
    final day = GoalLog.normalizeDate(date);
    final alreadyCompleted = isCompleted(goalId, day);
    if (alreadyCompleted == completed) return;

    if (completed) {
      final added = await GoalLogDao.add(GoalLog(
        goalId: goalId,
        logDate: day,
        timeCreate: DateTime.now(),
      ));
      _setGoalLogs([..._goalLogs, added]);
    } else {
      await GoalLogDao.removeForGoalOnDate(goalId, day);
      _setGoalLogs(_goalLogs
          .where((log) =>
              log.goalId != goalId ||
              GoalLog.normalizeDate(log.logDate) != day)
          .toList());
    }

    await AppDatabase.instance.updateExternalDatabase();
    notifyListeners();
  }

  /// Reconciles the completions stored for [date] with [goalIds], adding and
  /// removing rows so the database matches.
  Future<void> setCompletionsForDate(DateTime date, Set<int> goalIds) async {
    final day = GoalLog.normalizeDate(date);
    final current = completedGoalIdsForDate(day);
    final toAdd = goalIds.difference(current);
    final toRemove = current.difference(goalIds);
    if (toAdd.isEmpty && toRemove.isEmpty) return;

    for (final goalId in toRemove) {
      await GoalLogDao.removeForGoalOnDate(goalId, day);
    }

    final added = <GoalLog>[];
    for (final goalId in toAdd) {
      added.add(await GoalLogDao.add(GoalLog(
        goalId: goalId,
        logDate: day,
        timeCreate: DateTime.now(),
      )));
    }

    final retained = _goalLogs
        .where((log) =>
            GoalLog.normalizeDate(log.logDate) != day ||
            !toRemove.contains(log.goalId))
        .toList();
    _setGoalLogs([...retained, ...added]);
    await AppDatabase.instance.updateExternalDatabase();
    notifyListeners();
  }
}
