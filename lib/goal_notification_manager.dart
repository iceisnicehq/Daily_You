import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:daily_you/config_provider.dart';
import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/database/goal_dao.dart';
import 'package:daily_you/database/goal_log_dao.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Alarm and notification ids for goals start here, past the ids the daily
/// reminder (0) and the On This Day notification (1) already use.
const int goalAlarmIdOffset = 1000;

int goalAlarmId(int goalId) => goalAlarmIdOffset + goalId;

/// Fired by the alarm manager when a goal's reminder comes due.
///
/// Runs in a background isolate with no widget tree, so the notification's
/// text comes from the goal itself and the channel name from a localized
/// string stored at startup.
@pragma('vm:entry-point')
void goalReminderCallback(int alarmId) async {
  await ConfigProvider.instance.init();
  // Syncing and migration are foreground concerns, as in the app's other
  // alarm callbacks.
  final ready = await AppDatabase.instance
      .init(forceWithoutSync: true, allowMigration: false);
  if (!ready) return;

  final goalId = alarmId - goalAlarmIdOffset;
  final goal = await GoalDao.get(goalId);

  if (goal != null) {
    final now = DateTime.now();
    // The schedule may have changed since this alarm was set, so the decision
    // to notify is made here rather than when it was armed.
    final due = goal.isActive && goal.hasReminder && goal.isScheduledOn(now);
    // Nagging about something already ticked off would be noise, matching
    // how the daily reminder stays quiet once the day is logged.
    final today = GoalLog.normalizeDate(now);
    final alreadyDone = (await GoalLogDao.getForGoal(goalId))
        .any((log) => GoalLog.normalizeDate(log.logDate) == today);

    if (due && !alreadyDone) {
      await _showGoalNotification(goal);
    }

    await GoalNotificationManager.instance.schedule(goal);
  }

  await AppDatabase.instance.close();
}

Future<void> _showGoalNotification(Goal goal) async {
  final notifications = FlutterLocalNotificationsPlugin();
  await notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      linux: LinuxInitializationSettings(defaultActionName: 'Goals'),
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  final channelName = prefs.getString('goalReminderChannelName') ?? 'Goals';

  final androidDetails = AndroidNotificationDetails(
    'daily_you_goal_reminder',
    channelName,
    icon: '@drawable/ic_notification',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );

  final note = goal.reminderNote;
  await notifications.show(
    id: goalAlarmId(goal.id!),
    title: goal.name,
    body: note != null && note.isNotEmpty ? note : null,
    notificationDetails: NotificationDetails(android: androidDetails),
    payload: DateTime.now().toIso8601String(),
  );
}

/// Schedules one self-rescheduling alarm per goal that has a reminder,
/// mirroring how the daily reminder and On This Day notifications work.
class GoalNotificationManager {
  static final GoalNotificationManager instance =
      GoalNotificationManager._init();

  GoalNotificationManager._init();

  /// The next moment [goal] should remind, or null when it never should.
  ///
  /// Looks ahead a full week so a goal due on a single weekday still finds
  /// its next occurrence.
  static DateTime? nextReminderTime(Goal goal, {DateTime? from}) {
    if (!goal.hasReminder || !goal.isActive) return null;

    final now = from ?? DateTime.now();
    final minutes = goal.reminderMinutes!;

    for (var offset = 0; offset <= 7; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      if (!goal.isScheduledOn(day)) continue;

      final candidate = day.add(Duration(minutes: minutes));
      if (candidate.isAfter(now)) return candidate;
    }
    return null;
  }

  /// Arms [goal]'s next reminder, or clears it when the goal no longer has
  /// one. Safe to call after any edit.
  Future<void> schedule(Goal goal) async {
    if (!Platform.isAndroid || goal.id == null) return;

    await AndroidAlarmManager.cancel(goalAlarmId(goal.id!));

    final next = nextReminderTime(goal);
    if (next == null) return;

    await AndroidAlarmManager.oneShotAt(
      next,
      goalAlarmId(goal.id!),
      goalReminderCallback,
      allowWhileIdle: true,
      exact: true,
      rescheduleOnReboot: true,
    );
  }

  /// Cancels a goal's pending alarm and dismisses any notification it left.
  Future<void> cancel(int goalId) async {
    if (!Platform.isAndroid) return;
    await AndroidAlarmManager.cancel(goalAlarmId(goalId));
    try {
      await FlutterLocalNotificationsPlugin().cancel(id: goalAlarmId(goalId));
    } catch (_) {
      // The plugin is not initialized in every context; a stale notification
      // is not worth failing an edit over.
    }
  }

  /// Re-arms every goal's reminder. Called at startup so alarms lost to an
  /// app update or a cleared alarm table come back.
  Future<void> rescheduleAll(List<Goal> goals) async {
    if (!Platform.isAndroid) return;
    for (final goal in goals) {
      await schedule(goal);
    }
  }
}
