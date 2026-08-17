import 'package:daily_you/models/tag_icon_type.dart';

const String goalsTable = 'goals';

/// How often a goal is expected to be completed.
enum GoalFrequencyType {
  /// A weekly quota, e.g. "3 times per week". The goal is offered every day
  /// and the user decides which days to complete it on.
  timesPerWeek,

  /// A fixed set of weekdays, e.g. "Mondays and Tuesdays". The goal is only
  /// offered, and only counted, on those days.
  specificDays;

  int toInt() => index;

  static GoalFrequencyType fromInt(int? value) => value == null
      ? GoalFrequencyType.timesPerWeek
      : GoalFrequencyType.values[value];
}

enum GoalStatus {
  active,
  archived;

  int toInt() => index;

  static GoalStatus fromInt(int? value) =>
      value == null ? GoalStatus.active : GoalStatus.values[value];
}

class GoalFields {
  static const List<String> values = [
    id,
    name,
    icon,
    iconType,
    color,
    startDate,
    frequencyType,
    frequencyValue,
    reminderMinutes,
    reminderNote,
    status,
    sortOrder,
    timeCreate,
    timeModified,
  ];
  static const String id = 'id';
  static const String name = 'name';
  static const String icon = 'icon';
  static const String iconType = 'icon_type';
  static const String color = 'color';
  static const String startDate = 'start_date';
  static const String frequencyType = 'frequency_type';

  /// Dual purpose, read according to [frequencyType]: a count of days for
  /// [GoalFrequencyType.timesPerWeek], or a weekday bitmask for
  /// [GoalFrequencyType.specificDays].
  static const String frequencyValue = 'frequency_value';

  /// Minutes since midnight, or null when the goal has no reminder.
  static const String reminderMinutes = 'reminder_minutes';
  static const String reminderNote = 'reminder_note';
  static const String status = 'status';
  static const String sortOrder = 'sort_order';
  static const String timeCreate = 'time_create';
  static const String timeModified = 'time_modified';
}

/// A repeating habit the user tracks alongside their daily logs.
class Goal {
  final int? id;
  final String name;
  final String? icon;
  final TagIconType iconType;
  final int? color;

  /// The first day the goal applies. Days before this are never scheduled.
  final DateTime startDate;
  final GoalFrequencyType frequencyType;
  final int frequencyValue;

  /// Minutes since midnight for the reminder, or null for no reminder.
  final int? reminderMinutes;

  /// Body text of the reminder notification.
  final String? reminderNote;
  final GoalStatus status;
  final int sortOrder;
  final DateTime timeCreate;
  final DateTime timeModified;

  const Goal({
    this.id,
    required this.name,
    this.icon,
    this.iconType = TagIconType.character,
    this.color,
    required this.startDate,
    this.frequencyType = GoalFrequencyType.timesPerWeek,
    this.frequencyValue = 7,
    this.reminderMinutes,
    this.reminderNote,
    this.status = GoalStatus.active,
    this.sortOrder = 0,
    required this.timeCreate,
    required this.timeModified,
  });

  static const _unset = Object();

  Goal copy({
    int? id,
    String? name,
    Object? icon = _unset,
    TagIconType? iconType,
    Object? color = _unset,
    DateTime? startDate,
    GoalFrequencyType? frequencyType,
    int? frequencyValue,
    Object? reminderMinutes = _unset,
    Object? reminderNote = _unset,
    GoalStatus? status,
    int? sortOrder,
    DateTime? timeCreate,
    DateTime? timeModified,
  }) =>
      Goal(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon == _unset ? this.icon : icon as String?,
        iconType: iconType ?? this.iconType,
        color: color == _unset ? this.color : color as int?,
        startDate: startDate ?? this.startDate,
        frequencyType: frequencyType ?? this.frequencyType,
        frequencyValue: frequencyValue ?? this.frequencyValue,
        reminderMinutes: reminderMinutes == _unset
            ? this.reminderMinutes
            : reminderMinutes as int?,
        reminderNote:
            reminderNote == _unset ? this.reminderNote : reminderNote as String?,
        status: status ?? this.status,
        sortOrder: sortOrder ?? this.sortOrder,
        timeCreate: timeCreate ?? this.timeCreate,
        timeModified: timeModified ?? this.timeModified,
      );

  static Goal fromJson(Map<String, Object?> json) => Goal(
        id: json[GoalFields.id] as int?,
        name: json[GoalFields.name] as String,
        icon: json[GoalFields.icon] as String?,
        iconType: TagIconType.fromInt(json[GoalFields.iconType] as int?),
        color: json[GoalFields.color] as int?,
        startDate: DateTime.parse(json[GoalFields.startDate] as String),
        frequencyType:
            GoalFrequencyType.fromInt(json[GoalFields.frequencyType] as int?),
        frequencyValue: (json[GoalFields.frequencyValue] as int?) ?? 7,
        reminderMinutes: json[GoalFields.reminderMinutes] as int?,
        reminderNote: json[GoalFields.reminderNote] as String?,
        status: GoalStatus.fromInt(json[GoalFields.status] as int?),
        sortOrder: (json[GoalFields.sortOrder] as int?) ?? 0,
        timeCreate: DateTime.parse(json[GoalFields.timeCreate] as String),
        timeModified: DateTime.parse(json[GoalFields.timeModified] as String),
      );

  Map<String, Object?> toJson() => {
        GoalFields.id: id,
        GoalFields.name: name,
        GoalFields.icon: icon,
        GoalFields.iconType: iconType.toInt(),
        GoalFields.color: color,
        GoalFields.startDate: startDate.toIso8601String(),
        GoalFields.frequencyType: frequencyType.toInt(),
        GoalFields.frequencyValue: frequencyValue,
        GoalFields.reminderMinutes: reminderMinutes,
        GoalFields.reminderNote: reminderNote,
        GoalFields.status: status.toInt(),
        GoalFields.sortOrder: sortOrder,
        GoalFields.timeCreate: timeCreate.toIso8601String(),
        GoalFields.timeModified: timeModified.toIso8601String(),
      };

  // Frequency helpers

  /// Bit for [weekday], using [DateTime.weekday] numbering (Mon = 1 … Sun = 7).
  static int weekdayBit(int weekday) => 1 << (weekday - 1);

  /// Builds a [GoalFields.frequencyValue] bitmask from a set of weekdays.
  static int weekdayMask(Iterable<int> weekdays) =>
      weekdays.fold(0, (mask, weekday) => mask | weekdayBit(weekday));

  /// The weekdays this goal is scheduled on, using [DateTime.weekday]
  /// numbering. A weekly quota is offered on every day of the week.
  Set<int> get scheduledWeekdays {
    if (frequencyType == GoalFrequencyType.timesPerWeek) {
      return const {1, 2, 3, 4, 5, 6, 7};
    }
    return {
      for (var weekday = 1; weekday <= 7; weekday++)
        if (frequencyValue & weekdayBit(weekday) != 0) weekday,
    };
  }

  /// How many completions a full week of this goal calls for.
  int get weeklyTarget {
    if (frequencyType == GoalFrequencyType.timesPerWeek) {
      return frequencyValue.clamp(1, 7);
    }
    return scheduledWeekdays.length;
  }

  /// Whether the goal has begun by [date], ignoring the time of day.
  bool hasStartedBy(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    return !day.isBefore(start);
  }

  /// Whether the goal should be offered for completion on [date]. A weekly
  /// quota is offered every day; specific-day goals only on their weekdays.
  bool isScheduledOn(DateTime date) {
    if (!hasStartedBy(date)) return false;
    if (status == GoalStatus.archived) return false;
    if (frequencyType == GoalFrequencyType.timesPerWeek) return true;
    return frequencyValue & weekdayBit(date.weekday) != 0;
  }

  bool get isActive => status == GoalStatus.active;
  bool get isArchived => status == GoalStatus.archived;

  bool get hasReminder => reminderMinutes != null;
  int? get reminderHour =>
      reminderMinutes == null ? null : reminderMinutes! ~/ 60;
  int? get reminderMinute =>
      reminderMinutes == null ? null : reminderMinutes! % 60;

  /// True when the frequency is a valid, completable schedule. A
  /// specific-days goal with no weekdays selected can never be completed.
  bool get hasValidFrequency => weeklyTarget > 0;
}
