const String goalLogsTable = 'goal_logs';

class GoalLogFields {
  static const List<String> values = [id, goalId, logDate, timeCreate];
  static const String id = 'id';
  static const String goalId = 'goal_id';

  /// The calendar day the goal was completed on, normalized to local midnight.
  static const String logDate = 'log_date';
  static const String timeCreate = 'time_create';
}

/// A single completion of a [Goal] on a given calendar day.
///
/// Completions are keyed by day rather than by entry, so a day holding two
/// logs cannot split or duplicate its completions, and deleting a log leaves
/// the habit history intact.
class GoalLog {
  final int? id;
  final int goalId;
  final DateTime logDate;
  final DateTime timeCreate;

  const GoalLog({
    this.id,
    required this.goalId,
    required this.logDate,
    required this.timeCreate,
  });

  /// Strips the time of day so a date can be used as a stable day key.
  static DateTime normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  GoalLog copy({
    int? id,
    int? goalId,
    DateTime? logDate,
    DateTime? timeCreate,
  }) =>
      GoalLog(
        id: id ?? this.id,
        goalId: goalId ?? this.goalId,
        logDate: logDate ?? this.logDate,
        timeCreate: timeCreate ?? this.timeCreate,
      );

  static GoalLog fromJson(Map<String, Object?> json) => GoalLog(
        id: json[GoalLogFields.id] as int?,
        goalId: json[GoalLogFields.goalId] as int,
        logDate:
            normalizeDate(DateTime.parse(json[GoalLogFields.logDate] as String)),
        timeCreate: DateTime.parse(json[GoalLogFields.timeCreate] as String),
      );

  Map<String, Object?> toJson() => {
        GoalLogFields.id: id,
        GoalLogFields.goalId: goalId,
        GoalLogFields.logDate: normalizeDate(logDate).toIso8601String(),
        GoalLogFields.timeCreate: timeCreate.toIso8601String(),
      };
}
