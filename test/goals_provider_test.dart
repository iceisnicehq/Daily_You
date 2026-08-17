import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:flutter_test/flutter_test.dart';

Goal goal({
  required int id,
  String name = 'Goal',
  GoalFrequencyType frequencyType = GoalFrequencyType.timesPerWeek,
  int frequencyValue = 7,
  GoalStatus status = GoalStatus.active,
  DateTime? startDate,
}) {
  final now = DateTime(2026, 1, 1);
  return Goal(
    id: id,
    name: name,
    startDate: startDate ?? DateTime(2026, 1, 1),
    frequencyType: frequencyType,
    frequencyValue: frequencyValue,
    status: status,
    timeCreate: now,
    timeModified: now,
  );
}

GoalLog log(int goalId, DateTime date) =>
    GoalLog(goalId: goalId, logDate: date, timeCreate: date);

void main() {
  final provider = GoalsProvider.instance;
  // 2026-01-05 is a Monday.
  final monday = DateTime(2026, 1, 5);
  final tuesday = DateTime(2026, 1, 6);

  tearDown(() => provider.seedForTest());

  group('completion index', () {
    test('groups completions by day', () {
      provider.seedForTest(
        goals: [goal(id: 1), goal(id: 2)],
        logs: [log(1, monday), log(2, monday), log(1, tuesday)],
      );

      expect(provider.completedGoalIdsForDate(monday), {1, 2});
      expect(provider.completedGoalIdsForDate(tuesday), {1});
    });

    test('indexes by day even when a log carries a time of day', () {
      provider.seedForTest(
        goals: [goal(id: 1)],
        logs: [log(1, DateTime(2026, 1, 5, 22, 45))],
      );

      expect(provider.isCompleted(1, monday), isTrue);
      expect(provider.isCompleted(1, DateTime(2026, 1, 5, 6, 0)), isTrue);
    });

    test('reports an empty set for a day with no completions', () {
      provider.seedForTest(goals: [goal(id: 1)]);
      expect(provider.completedGoalIdsForDate(monday), isEmpty);
      expect(provider.isCompleted(1, monday), isFalse);
    });

    test('orders a goal\'s completions newest day first', () {
      provider.seedForTest(
        goals: [goal(id: 1)],
        logs: [
          log(1, DateTime(2026, 1, 5)),
          log(1, DateTime(2026, 1, 9)),
          log(1, DateTime(2026, 1, 7)),
        ],
      );

      expect(
        provider.logsForGoal(1).map((entry) => entry.logDate).toList(),
        [DateTime(2026, 1, 9), DateTime(2026, 1, 7), DateTime(2026, 1, 5)],
      );
      expect(provider.completionCountForGoal(1), 3);
      expect(provider.completionCountForGoal(99), 0);
    });
  });

  group('goalsForDate', () {
    test('offers a weekly-quota goal every day', () {
      provider.seedForTest(goals: [goal(id: 1, frequencyValue: 3)]);
      expect(provider.goalsForDate(monday).map((g) => g.id), [1]);
      expect(provider.goalsForDate(tuesday).map((g) => g.id), [1]);
    });

    test('offers a specific-days goal only on its weekdays', () {
      provider.seedForTest(goals: [
        goal(
          id: 1,
          frequencyType: GoalFrequencyType.specificDays,
          frequencyValue: Goal.weekdayMask([DateTime.monday]),
        )
      ]);

      expect(provider.goalsForDate(monday).map((g) => g.id), [1]);
      expect(provider.goalsForDate(tuesday), isEmpty);
    });

    test('excludes archived goals', () {
      provider.seedForTest(
        goals: [goal(id: 1, status: GoalStatus.archived)],
        logs: [log(1, monday)],
      );
      expect(provider.goalsForDate(monday), isEmpty);
    });

    test('excludes goals that have not started yet', () {
      provider.seedForTest(
          goals: [goal(id: 1, startDate: DateTime(2026, 2, 1))]);
      expect(provider.goalsForDate(monday), isEmpty);
    });

    test('still offers a goal completed on a day it is no longer scheduled',
        () {
      // The goal was completed on Tuesday, then edited to Mondays only.
      provider.seedForTest(
        goals: [
          goal(
            id: 1,
            frequencyType: GoalFrequencyType.specificDays,
            frequencyValue: Goal.weekdayMask([DateTime.monday]),
          )
        ],
        logs: [log(1, tuesday)],
      );

      // Without this the completion would be stranded with no way to undo it.
      expect(provider.goalsForDate(tuesday).map((g) => g.id), [1]);
      expect(provider.isCompleted(1, tuesday), isTrue);
    });
  });

  group('active and archived partitions', () {
    test('splits goals by status', () {
      provider.seedForTest(goals: [
        goal(id: 1, name: 'Active'),
        goal(id: 2, name: 'Archived', status: GoalStatus.archived),
      ]);

      expect(provider.activeGoals.map((g) => g.id), [1]);
      expect(provider.archivedGoals.map((g) => g.id), [2]);
    });
  });
}
