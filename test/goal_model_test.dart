import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/models/tag_icon_type.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a goal with sensible defaults so each test only states what it cares
/// about. Start date defaults to a Monday.
Goal buildGoal({
  int? id = 1,
  String name = 'Exercise',
  DateTime? startDate,
  GoalFrequencyType frequencyType = GoalFrequencyType.timesPerWeek,
  int frequencyValue = 7,
  int? reminderMinutes,
  String? reminderNote,
  GoalStatus status = GoalStatus.active,
}) {
  final now = DateTime(2026, 1, 5, 9, 30);
  return Goal(
    id: id,
    name: name,
    startDate: startDate ?? DateTime(2026, 1, 5),
    frequencyType: frequencyType,
    frequencyValue: frequencyValue,
    reminderMinutes: reminderMinutes,
    reminderNote: reminderNote,
    status: status,
    timeCreate: now,
    timeModified: now,
  );
}

void main() {
  // 2026-01-05 is a Monday, so the week below runs Mon..Sun.
  final monday = DateTime(2026, 1, 5);
  final tuesday = DateTime(2026, 1, 6);
  final wednesday = DateTime(2026, 1, 7);
  final sunday = DateTime(2026, 1, 11);

  group('weekday mask', () {
    test('bit numbering follows DateTime.weekday (Mon = 1 … Sun = 7)', () {
      expect(Goal.weekdayBit(DateTime.monday), 1);
      expect(Goal.weekdayBit(DateTime.tuesday), 2);
      expect(Goal.weekdayBit(DateTime.sunday), 64);
    });

    test('mask round-trips through scheduledWeekdays', () {
      final mask = Goal.weekdayMask([DateTime.monday, DateTime.thursday]);
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: mask,
      );
      expect(goal.scheduledWeekdays, {DateTime.monday, DateTime.thursday});
    });

    test('an empty mask schedules nothing and is not a valid frequency', () {
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: 0,
      );
      expect(goal.scheduledWeekdays, isEmpty);
      expect(goal.hasValidFrequency, isFalse);
    });
  });

  group('weeklyTarget', () {
    test('is the quota for a times-per-week goal', () {
      expect(buildGoal(frequencyValue: 3).weeklyTarget, 3);
    });

    test('clamps an out-of-range quota into 1..7', () {
      expect(buildGoal(frequencyValue: 0).weeklyTarget, 1);
      expect(buildGoal(frequencyValue: 99).weeklyTarget, 7);
    });

    test('counts the selected days for a specific-days goal', () {
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: Goal.weekdayMask(
            [DateTime.monday, DateTime.tuesday, DateTime.friday]),
      );
      expect(goal.weeklyTarget, 3);
    });
  });

  group('hasStartedBy', () {
    test('is false before the start date', () {
      final goal = buildGoal(startDate: tuesday);
      expect(goal.hasStartedBy(monday), isFalse);
    });

    test('is true on the start date itself', () {
      final goal = buildGoal(startDate: tuesday);
      expect(goal.hasStartedBy(tuesday), isTrue);
    });

    test('ignores the time of day on both sides', () {
      final goal = buildGoal(startDate: DateTime(2026, 1, 6, 23, 59));
      expect(goal.hasStartedBy(DateTime(2026, 1, 6, 0, 1)), isTrue);
    });
  });

  group('isScheduledOn', () {
    test('a times-per-week goal is offered every day', () {
      final goal = buildGoal(frequencyValue: 3);
      for (final day in [monday, tuesday, wednesday, sunday]) {
        expect(goal.isScheduledOn(day), isTrue, reason: '$day');
      }
    });

    test('a specific-days goal is only offered on its weekdays', () {
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue:
            Goal.weekdayMask([DateTime.monday, DateTime.tuesday]),
      );
      expect(goal.isScheduledOn(monday), isTrue);
      expect(goal.isScheduledOn(tuesday), isTrue);
      expect(goal.isScheduledOn(wednesday), isFalse);
      expect(goal.isScheduledOn(sunday), isFalse);
    });

    test('is false before the start date even on a scheduled weekday', () {
      final goal = buildGoal(
        startDate: DateTime(2026, 1, 12), // the following Monday
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: Goal.weekdayMask([DateTime.monday]),
      );
      expect(goal.isScheduledOn(monday), isFalse);
      expect(goal.isScheduledOn(DateTime(2026, 1, 12)), isTrue);
    });

    test('is false for an archived goal', () {
      final goal = buildGoal(status: GoalStatus.archived);
      expect(goal.isScheduledOn(monday), isFalse);
    });
  });

  group('reminder', () {
    test('splits minutes-since-midnight into hour and minute', () {
      final goal = buildGoal(reminderMinutes: 8 * 60 + 45);
      expect(goal.hasReminder, isTrue);
      expect(goal.reminderHour, 8);
      expect(goal.reminderMinute, 45);
    });

    test('reports no reminder when unset', () {
      final goal = buildGoal();
      expect(goal.hasReminder, isFalse);
      expect(goal.reminderHour, isNull);
      expect(goal.reminderMinute, isNull);
    });

    test('handles midnight', () {
      final goal = buildGoal(reminderMinutes: 0);
      expect(goal.hasReminder, isTrue);
      expect(goal.reminderHour, 0);
      expect(goal.reminderMinute, 0);
    });
  });

  group('serialization', () {
    test('round-trips every field', () {
      final goal = buildGoal(
        frequencyType: GoalFrequencyType.specificDays,
        frequencyValue: Goal.weekdayMask([DateTime.wednesday]),
        reminderMinutes: 1200,
        reminderNote: 'Time to move',
        status: GoalStatus.archived,
      ).copy(icon: 'fitnessCenter', iconType: TagIconType.materialIcon);

      final restored = Goal.fromJson(goal.toJson());

      expect(restored.id, goal.id);
      expect(restored.name, goal.name);
      expect(restored.icon, 'fitnessCenter');
      expect(restored.iconType, TagIconType.materialIcon);
      expect(restored.startDate, goal.startDate);
      expect(restored.frequencyType, GoalFrequencyType.specificDays);
      expect(restored.frequencyValue, goal.frequencyValue);
      expect(restored.reminderMinutes, 1200);
      expect(restored.reminderNote, 'Time to move');
      expect(restored.status, GoalStatus.archived);
    });

    test('round-trips null icon, color, and reminder', () {
      final restored = Goal.fromJson(buildGoal().toJson());
      expect(restored.icon, isNull);
      expect(restored.color, isNull);
      expect(restored.reminderMinutes, isNull);
      expect(restored.reminderNote, isNull);
    });
  });

  group('copy', () {
    test('leaves untouched nullable fields alone', () {
      final goal = buildGoal(reminderMinutes: 600, reminderNote: 'go');
      final renamed = goal.copy(name: 'Walk');
      expect(renamed.name, 'Walk');
      expect(renamed.reminderMinutes, 600);
      expect(renamed.reminderNote, 'go');
    });

    test('can clear a nullable field explicitly', () {
      final goal = buildGoal(reminderMinutes: 600, reminderNote: 'go');
      final cleared = goal.copy(reminderMinutes: null, reminderNote: null);
      expect(cleared.reminderMinutes, isNull);
      expect(cleared.reminderNote, isNull);
      expect(cleared.name, goal.name);
    });
  });

  group('GoalLog', () {
    test('normalizeDate strips the time of day', () {
      expect(
        GoalLog.normalizeDate(DateTime(2026, 1, 5, 23, 59, 59)),
        DateTime(2026, 1, 5),
      );
    });

    test('normalizeDate is idempotent', () {
      final once = GoalLog.normalizeDate(DateTime(2026, 1, 5, 13, 0));
      expect(GoalLog.normalizeDate(once), once);
    });

    test('serializes the day key normalized, whatever time it was built with',
        () {
      final log = GoalLog(
        goalId: 7,
        logDate: DateTime(2026, 1, 5, 18, 22),
        timeCreate: DateTime(2026, 1, 5, 18, 22),
      );
      expect(log.toJson()[GoalLogFields.logDate],
          DateTime(2026, 1, 5).toIso8601String());

      final restored = GoalLog.fromJson(log.toJson());
      expect(restored.goalId, 7);
      expect(restored.logDate, DateTime(2026, 1, 5));
    });
  });
}
