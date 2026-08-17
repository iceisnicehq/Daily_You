import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/utils/goal_stats.dart';
import 'package:flutter_test/flutter_test.dart';

Goal buildGoal({
  GoalFrequencyType frequencyType = GoalFrequencyType.timesPerWeek,
  int frequencyValue = 7,
  DateTime? startDate,
}) {
  final created = DateTime(2026, 1, 5);
  return Goal(
    id: 1,
    name: 'Exercise',
    startDate: startDate ?? DateTime(2026, 1, 5),
    frequencyType: frequencyType,
    frequencyValue: frequencyValue,
    timeCreate: created,
    timeModified: created,
  );
}

List<GoalLog> logsOn(List<DateTime> days) => [
      for (final day in days)
        GoalLog(goalId: 1, logDate: day, timeCreate: day),
    ];

void main() {
  // January 2026 starts on a Thursday, so the 5th is a Monday.
  DateTime jan(int day) => DateTime(2026, 1, day);

  final monThu = Goal.weekdayMask([DateTime.monday, DateTime.thursday]);

  group('specific-day goals streak in days', () {
    test('a perfect run streaks over due days only', () {
      final stats = GoalStats.calculate(
        buildGoal(
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: monThu,
        ),
        // Mondays and Thursdays from the 5th to the 18th.
        logsOn([jan(5), jan(8), jan(12), jan(15)]),
        now: jan(18),
      );

      expect(stats.streakInWeeks, isFalse);
      expect(stats.expectedCompletions, 4);
      expect(stats.longestStreak, 4);
      expect(stats.currentStreak, 4);
      expect(stats.successRate, 1.0);
      expect(stats.totalCompletions, 4);
    });

    test('a missed due day breaks the streak', () {
      final stats = GoalStats.calculate(
        buildGoal(
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: monThu,
        ),
        logsOn([jan(5), jan(12), jan(15)]), // the 8th was missed
        now: jan(18),
      );

      expect(stats.expectedCompletions, 4);
      expect(stats.longestStreak, 2);
      expect(stats.currentStreak, 2);
      expect(stats.successRate, closeTo(0.75, 1e-9));
    });

    test('completions on days the goal is not due do not count toward the '
        'rate, but do count toward the total', () {
      final stats = GoalStats.calculate(
        buildGoal(
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: monThu,
        ),
        logsOn([jan(5), jan(6), jan(7)]), // Mon due, Tue and Wed are not
        now: jan(7),
      );

      expect(stats.expectedCompletions, 1);
      expect(stats.successRate, 1.0);
      expect(stats.totalCompletions, 3);
    });

    test('a due day still in progress neither breaks the streak nor counts '
        'against the rate', () {
      final stats = GoalStats.calculate(
        buildGoal(
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: monThu,
        ),
        logsOn([jan(5), jan(8)]),
        now: jan(12), // a Monday, not yet completed
      );

      expect(stats.expectedCompletions, 2);
      expect(stats.currentStreak, 2);
      expect(stats.successRate, 1.0);
    });

    test('an everyday quota also streaks in days', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 7),
        logsOn([jan(5), jan(6), jan(7)]),
        now: jan(7),
      );

      expect(stats.streakInWeeks, isFalse);
      expect(stats.longestStreak, 3);
      expect(stats.expectedCompletions, 3);
    });

    test('reports nothing achieved when there are no completions', () {
      final stats = GoalStats.calculate(
        buildGoal(
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: monThu,
        ),
        const [],
        now: jan(18),
      );

      expect(stats.longestStreak, 0);
      expect(stats.currentStreak, 0);
      expect(stats.successRate, 0);
      expect(stats.expectedCompletions, 4);
      expect(stats.hasExpectations, isTrue);
    });
  });

  group('weekly-quota goals streak in weeks', () {
    test('counts consecutive weeks that met the quota', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 3),
        logsOn([
          jan(5), jan(6), jan(7), // week of the 5th: 3 of 3
          jan(12), jan(13), jan(14), // week of the 12th: 3 of 3
        ]),
        now: jan(18),
      );

      expect(stats.streakInWeeks, isTrue);
      expect(stats.longestStreak, 2);
      expect(stats.currentStreak, 2);
      expect(stats.expectedCompletions, 6); // 14 days at 3 per week
      expect(stats.successRate, 1.0);
    });

    test('a week short of the quota breaks the streak', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 3),
        logsOn([
          jan(5), jan(6), jan(7), // met
          jan(12), // short
          jan(19), jan(20), jan(21), // met
        ]),
        now: jan(25),
      );

      expect(stats.longestStreak, 1);
      expect(stats.currentStreak, 1);
    });

    test('the current week falling short does not break the streak yet', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 3),
        logsOn([
          jan(5), jan(6), jan(7), // met
          jan(12), // current week so far, short of 3
        ]),
        now: jan(14),
      );

      expect(stats.currentStreak, 1);
      expect(stats.longestStreak, 1);
    });

    test('beating the quota never reads above a full success rate', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 2),
        logsOn([jan(5), jan(6), jan(7), jan(8), jan(9)]),
        now: jan(11),
      );

      expect(stats.totalCompletions, 5);
      expect(stats.expectedCompletions, 2); // 7 days at 2 per week
      expect(stats.successRate, 1.0);
    });

    test('respects a Sunday-first week', () {
      // Sun 11th and Mon 12th land in the same week only when weeks start on
      // Sunday, so the quota of 2 is met once rather than never.
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 2, startDate: jan(11)),
        logsOn([jan(11), jan(12)]),
        now: jan(17),
        firstDayOfWeek: DateTime.sunday,
      );

      expect(stats.currentStreak, 1);

      final mondayFirst = GoalStats.calculate(
        buildGoal(frequencyValue: 2, startDate: jan(11)),
        logsOn([jan(11), jan(12)]),
        now: jan(17),
        firstDayOfWeek: DateTime.monday,
      );

      // Monday-first splits them across two weeks, so neither reaches 2.
      expect(mondayFirst.currentStreak, 0);
    });
  });

  group('goals that have not started', () {
    test('expect nothing before the start date', () {
      final stats = GoalStats.calculate(
        buildGoal(startDate: DateTime(2026, 3, 1)),
        const [],
        now: jan(18),
      );

      expect(stats.expectedCompletions, 0);
      expect(stats.hasExpectations, isFalse);
      expect(stats.successRate, 0);
      expect(stats.longestStreak, 0);
    });
  });

  group('monthly completions', () {
    test('groups by calendar month, most recent first', () {
      final stats = GoalStats.calculate(
        buildGoal(startDate: DateTime(2025, 12, 1)),
        logsOn([
          DateTime(2025, 12, 30),
          DateTime(2025, 12, 31),
          DateTime(2026, 1, 5),
          DateTime(2026, 2, 2),
          DateTime(2026, 2, 3),
          DateTime(2026, 2, 4),
        ]),
        now: DateTime(2026, 2, 10),
      );

      expect(stats.monthly.map((m) => m.month).toList(), [
        DateTime(2026, 2),
        DateTime(2026, 1),
        DateTime(2025, 12),
      ]);
      expect(stats.monthly.map((m) => m.completions).toList(), [3, 1, 2]);
      expect(stats.totalCompletions, 6);
    });

    test('is empty when nothing has been completed', () {
      final stats =
          GoalStats.calculate(buildGoal(), const [], now: jan(18));
      expect(stats.monthly, isEmpty);
    });
  });

  group('duplicate protection', () {
    test('two logs on the same day count once', () {
      final stats = GoalStats.calculate(
        buildGoal(frequencyValue: 7),
        logsOn([jan(5), DateTime(2026, 1, 5, 18, 0)]),
        now: jan(5),
      );

      expect(stats.totalCompletions, 1);
    });
  });
}
