import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';

/// Completions recorded in one calendar month.
class MonthlyCompletions {
  /// First day of the month, in local time.
  final DateTime month;
  final int completions;

  const MonthlyCompletions({required this.month, required this.completions});
}

/// Statistics for a single goal.
///
/// Streaks are measured in the goal's own rhythm. A goal with a fixed set of
/// due days (specific weekdays, or a quota of seven) streaks in days, counting
/// only the days it was actually due. A flexible quota such as "3 times per
/// week" cannot streak in days, since skipping days is the point, so it
/// streaks in whole weeks that met the quota.
class GoalStats {
  final int totalCompletions;
  final int longestStreak;
  final int currentStreak;

  /// True when [longestStreak] and [currentStreak] count weeks, not days.
  final bool streakInWeeks;

  /// Completions divided by expected occurrences, from 0 to 1. Clamped at 1
  /// so beating a weekly quota never reads as more than a full success.
  final double successRate;

  /// How many completions were expected between the start date and today.
  final int expectedCompletions;

  /// Completions per calendar month, most recent month first.
  final List<MonthlyCompletions> monthly;

  const GoalStats({
    required this.totalCompletions,
    required this.longestStreak,
    required this.currentStreak,
    required this.streakInWeeks,
    required this.successRate,
    required this.expectedCompletions,
    required this.monthly,
  });

  /// True once the goal has been running long enough to expect anything, so
  /// the UI can hide a success rate that would otherwise read 0% on day one.
  bool get hasExpectations => expectedCompletions > 0;

  static const GoalStats empty = GoalStats(
    totalCompletions: 0,
    longestStreak: 0,
    currentStreak: 0,
    streakInWeeks: false,
    successRate: 0,
    expectedCompletions: 0,
    monthly: [],
  );

  /// Day arithmetic is done in UTC so a daylight-saving shift can never make
  /// two calendar days sit less or more than 24 hours apart.
  static DateTime _utcDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static DateTime _startOfWeek(DateTime day, int firstDayOfWeek) {
    final offset = (day.weekday - firstDayOfWeek + 7) % 7;
    return day.subtract(Duration(days: offset));
  }

  /// Computes statistics for [goal] from its [logs].
  ///
  /// [now] defaults to the current date, and [firstDayOfWeek] uses
  /// [DateTime.weekday] numbering so week streaks line up with the calendar
  /// the user sees.
  static GoalStats calculate(
    Goal goal,
    List<GoalLog> logs, {
    DateTime? now,
    int firstDayOfWeek = DateTime.monday,
  }) {
    final today = _utcDay(now ?? DateTime.now());
    final start = _utcDay(goal.startDate);

    final completedDays = <DateTime>{
      for (final entry in logs) _utcDay(entry.logDate),
    };

    final monthly = _monthlyCompletions(completedDays);
    final totalCompletions = completedDays.length;

    if (today.isBefore(start)) {
      // The goal has not begun, so nothing is expected of it yet.
      return GoalStats(
        totalCompletions: totalCompletions,
        longestStreak: 0,
        currentStreak: 0,
        streakInWeeks: !_usesDayStreak(goal),
        successRate: 0,
        expectedCompletions: 0,
        monthly: monthly,
      );
    }

    return _usesDayStreak(goal)
        ? _dayBased(goal, completedDays, start, today, monthly)
        : _weekBased(
            goal, completedDays, start, today, monthly, firstDayOfWeek);
  }

  /// A goal streaks in days when its due days are fixed, rather than being a
  /// quota the user spreads across the week however they like.
  static bool _usesDayStreak(Goal goal) =>
      goal.frequencyType == GoalFrequencyType.specificDays ||
      goal.weeklyTarget == 7;

  static GoalStats _dayBased(
    Goal goal,
    Set<DateTime> completedDays,
    DateTime start,
    DateTime today,
    List<MonthlyCompletions> monthly,
  ) {
    final dueWeekdays = goal.scheduledWeekdays;

    var longest = 0;
    var run = 0;
    var expected = 0;
    var completedWhenDue = 0;
    var currentStreak = 0;

    for (var day = start;
        !day.isAfter(today);
        day = day.add(const Duration(days: 1))) {
      if (!dueWeekdays.contains(day.weekday)) continue;

      expected += 1;
      final done = completedDays.contains(day);
      if (done) {
        completedWhenDue += 1;
        run += 1;
        if (run > longest) longest = run;
      } else if (day == today) {
        // Today is still in progress, so a missing completion does not end
        // the streak yet; it just stops extending it.
        expected -= 1;
        break;
      } else {
        run = 0;
      }
      currentStreak = run;
    }

    return GoalStats(
      totalCompletions: completedDays.length,
      longestStreak: longest,
      currentStreak: currentStreak,
      streakInWeeks: false,
      successRate: expected == 0 ? 0 : (completedWhenDue / expected).clamp(0, 1),
      expectedCompletions: expected,
      monthly: monthly,
    );
  }

  static GoalStats _weekBased(
    Goal goal,
    Set<DateTime> completedDays,
    DateTime start,
    DateTime today,
    List<MonthlyCompletions> monthly,
    int firstDayOfWeek,
  ) {
    final target = goal.weeklyTarget;

    var longest = 0;
    var run = 0;
    var currentStreak = 0;

    final firstWeek = _startOfWeek(start, firstDayOfWeek);
    final currentWeek = _startOfWeek(today, firstDayOfWeek);

    for (var weekStart = firstWeek;
        !weekStart.isAfter(currentWeek);
        weekStart = weekStart.add(const Duration(days: 7))) {
      var completedThisWeek = 0;
      for (var offset = 0; offset < 7; offset++) {
        final day = weekStart.add(Duration(days: offset));
        if (day.isBefore(start) || day.isAfter(today)) continue;
        if (completedDays.contains(day)) completedThisWeek += 1;
      }

      if (completedThisWeek >= target) {
        run += 1;
        if (run > longest) longest = run;
      } else if (weekStart == currentWeek) {
        // The current week is not over, so falling short of the quota does
        // not end the streak yet.
        break;
      } else {
        run = 0;
      }
      currentStreak = run;
    }

    // Expectations are prorated by elapsed days, so a partial first or
    // current week is not counted as if it were whole.
    final elapsedDays = today.difference(start).inDays + 1;
    final expected = (elapsedDays * target / 7).round();

    return GoalStats(
      totalCompletions: completedDays.length,
      longestStreak: longest,
      currentStreak: currentStreak,
      streakInWeeks: true,
      successRate:
          expected == 0 ? 0 : (completedDays.length / expected).clamp(0, 1),
      expectedCompletions: expected,
      monthly: monthly,
    );
  }

  static List<MonthlyCompletions> _monthlyCompletions(
      Set<DateTime> completedDays) {
    final counts = <DateTime, int>{};
    for (final day in completedDays) {
      final month = DateTime(day.year, day.month);
      counts[month] = (counts[month] ?? 0) + 1;
    }
    final months = counts.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final month in months)
        MonthlyCompletions(month: month, completions: counts[month]!),
    ];
  }
}
