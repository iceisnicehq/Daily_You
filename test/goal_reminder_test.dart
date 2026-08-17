import 'package:daily_you/goal_notification_manager.dart';
import 'package:daily_you/models/goal.dart';
import 'package:flutter_test/flutter_test.dart';

Goal buildGoal({
  GoalFrequencyType frequencyType = GoalFrequencyType.timesPerWeek,
  int frequencyValue = 7,
  int? reminderMinutes = 9 * 60,
  GoalStatus status = GoalStatus.active,
  DateTime? startDate,
}) {
  final created = DateTime(2026, 1, 1);
  return Goal(
    id: 3,
    name: 'Exercise',
    startDate: startDate ?? DateTime(2026, 1, 1),
    frequencyType: frequencyType,
    frequencyValue: frequencyValue,
    reminderMinutes: reminderMinutes,
    status: status,
    timeCreate: created,
    timeModified: created,
  );
}

void main() {
  // January 2026 starts on a Thursday, so the 5th is a Monday.
  final tuesdayOnly = Goal.weekdayMask([DateTime.tuesday]);

  group('alarm ids', () {
    test('sit past the ids the existing notifications use', () {
      expect(goalAlarmId(1), greaterThan(1));
      expect(goalAlarmId(1), goalAlarmIdOffset + 1);
    });

    test('are distinct per goal', () {
      expect(goalAlarmId(1), isNot(goalAlarmId(2)));
    });
  });

  group('specific-day goals only remind on their days', () {
    final goal = buildGoal(
      frequencyType: GoalFrequencyType.specificDays,
      frequencyValue: tuesdayOnly,
    );

    test('skips ahead from a day the goal is not due', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 10, 0)), // Monday
        DateTime(2026, 1, 6, 9, 0), // Tuesday
      );
    });

    test('fires later the same day when the time has not passed', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 6, 8, 0)),
        DateTime(2026, 1, 6, 9, 0),
      );
    });

    test('rolls to the next week once the time has passed', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 6, 10, 0)),
        DateTime(2026, 1, 13, 9, 0),
      );
    });

    test('treats the exact reminder minute as already passed', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 6, 9, 0)),
        DateTime(2026, 1, 13, 9, 0),
      );
    });

    test('never fires for a goal with no days selected', () {
      final noDays = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: 0,
      );
      expect(
        GoalNotificationManager.nextReminderTime(noDays,
            from: DateTime(2026, 1, 5, 10, 0)),
        isNull,
      );
    });
  });

  group('weekly-quota goals remind daily', () {
    final goal = buildGoal(frequencyValue: 3);

    test('fires later today when the time has not passed', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 8, 0)),
        DateTime(2026, 1, 5, 9, 0),
      );
    });

    test('rolls to tomorrow once the time has passed', () {
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 10, 0)),
        DateTime(2026, 1, 6, 9, 0),
      );
    });
  });

  group('goals that should never remind', () {
    test('a goal with no reminder', () {
      expect(
        GoalNotificationManager.nextReminderTime(
            buildGoal(reminderMinutes: null),
            from: DateTime(2026, 1, 5, 8, 0)),
        isNull,
      );
    });

    test('an archived goal', () {
      expect(
        GoalNotificationManager.nextReminderTime(
            buildGoal(status: GoalStatus.archived),
            from: DateTime(2026, 1, 5, 8, 0)),
        isNull,
      );
    });
  });

  group('start date', () {
    test('waits until the goal begins', () {
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: Goal.weekdayMask([DateTime.monday]),
        startDate: DateTime(2026, 1, 12),
      );

      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 8, 0)), // a Monday, but too early
        DateTime(2026, 1, 12, 9, 0),
      );
    });

    test('returns null when the start is further out than a week', () {
      final goal = buildGoal(startDate: DateTime(2026, 3, 1));
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 8, 0)),
        isNull,
      );
    });
  });

  group('reminder times across the day', () {
    test('handles a midnight reminder', () {
      final goal = buildGoal(reminderMinutes: 0);
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 8, 0)),
        DateTime(2026, 1, 6, 0, 0),
      );
    });

    test('handles a late evening reminder', () {
      final goal = buildGoal(reminderMinutes: 23 * 60 + 30);
      expect(
        GoalNotificationManager.nextReminderTime(goal,
            from: DateTime(2026, 1, 5, 8, 0)),
        DateTime(2026, 1, 5, 23, 30),
      );
    });
  });
}
