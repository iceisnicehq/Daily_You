import 'package:daily_you/config_provider.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/providers/entries_provider.dart';
import 'package:daily_you/time_manager.dart';
import 'package:daily_you/utils/entry_navigation.dart';
import 'package:daily_you/utils/goal_visuals.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shamsi_date/shamsi_date.dart';

/// A month view of a goal's completions.
///
/// A completed day is filled in the goal's colour. Tapping a completed day, or
/// any day that already holds a log, opens that day's log the same way the
/// main calendar does. Days with neither are inert.
class GoalMonthCalendar extends StatefulWidget {
  final Goal goal;

  /// Days the goal was completed, normalized to local midnight.
  final Set<DateTime> completedDays;

  const GoalMonthCalendar({
    super.key,
    required this.goal,
    required this.completedDays,
  });

  @override
  State<GoalMonthCalendar> createState() => _GoalMonthCalendarState();
}

class _GoalMonthCalendarState extends State<GoalMonthCalendar> {
  /// Any day inside the visible month. The month is derived from it so the
  /// same field works for both calendar systems.
  DateTime _anchor = DateTime.now();

  bool _isJalali = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isJalali = TimeManager.isJalaliCalendar(context);
  }

  void _shiftMonth(int delta) {
    setState(() {
      if (_isJalali) {
        final jalali = Jalali.fromDateTime(_anchor);
        _anchor = Jalali(jalali.year, jalali.month, 1)
            .addMonths(delta)
            .toDateTime();
      } else {
        _anchor = DateTime(_anchor.year, _anchor.month + delta, 1);
      }
    });
  }

  /// The days of the visible month, in order.
  List<DateTime> _monthDays() {
    if (_isJalali) {
      final jalali = Jalali.fromDateTime(_anchor);
      final monthStart = Jalali(jalali.year, jalali.month, 1);
      return [
        for (var day = 1; day <= monthStart.monthLength; day++)
          Jalali(monthStart.year, monthStart.month, day).toDateTime(),
      ];
    }
    final monthStart = DateTime(_anchor.year, _anchor.month, 1);
    final nextMonth = DateTime(_anchor.year, _anchor.month + 1, 1);
    final length = nextMonth.difference(monthStart).inDays;
    return [
      for (var day = 1; day <= length; day++)
        DateTime(monthStart.year, monthStart.month, day),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final configProvider = Provider.of<ConfigProvider>(context);
    final entriesProvider = Provider.of<EntriesProvider>(context);

    final firstDayIndex = configProvider.getFirstDayOfWeekIndex(context);
    // Config indexes Monday as 0; DateTime.weekday numbers Monday as 1.
    final firstWeekday = firstDayIndex == 6 ? DateTime.sunday : firstDayIndex + 1;

    final days = _monthDays();
    final leadingBlanks =
        (days.first.weekday - firstWeekday + 7) % 7;

    final allLabels = TimeManager.daysOfWeekLabels(context);
    final dayLabels = [
      ...allLabels.sublist(firstDayIndex),
      ...allLabels.sublist(0, firstDayIndex),
    ];

    final today = GoalLog.normalizeDate(DateTime.now());

    return Card.filled(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => _shiftMonth(-1),
                ),
                Expanded(
                  child: Text(
                    TimeManager.formatMonthYear(days.first, context),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => _shiftMonth(1),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in dayLabels)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var index = 0; index < leadingBlanks; index++)
                  const SizedBox.shrink(),
                for (final day in days)
                  _GoalDayCell(
                    goal: widget.goal,
                    date: day,
                    isToday: TimeManager.isSameDay(day, today),
                    isJalali: _isJalali,
                    completed: widget.completedDays.contains(day),
                    hasEntry:
                        entriesProvider.getEntriesForDate(day).isNotEmpty,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalDayCell extends StatelessWidget {
  final Goal goal;
  final DateTime date;
  final bool isToday;
  final bool isJalali;
  final bool completed;
  final bool hasEntry;

  const _GoalDayCell({
    required this.goal,
    required this.date,
    required this.isToday,
    required this.isJalali,
    required this.completed,
    required this.hasEntry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final goalColor = goal.resolvedColor(context);
    final dayNumber = isJalali ? TimeManager.jalaliDayNumber(date) : date.day;

    // A due day in the past with no completion reads as missed.
    final missed = !completed &&
        goal.isScheduledOn(date) &&
        date.isBefore(GoalLog.normalizeDate(DateTime.now()));

    Color? background;
    Color textColor = theme.colorScheme.onSurface;
    BoxBorder? border;

    if (completed) {
      background = goalColor;
      textColor =
          goalColor.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    } else if (hasEntry) {
      background = theme.colorScheme.surfaceContainerHighest;
      textColor = theme.colorScheme.onSurfaceVariant;
    } else if (missed) {
      border = Border.all(
        color: theme.colorScheme.outlineVariant,
        width: 1,
      );
      textColor = theme.colorScheme.onSurfaceVariant;
    } else {
      textColor = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
    }

    // Only days that lead somewhere are tappable.
    final canOpen = completed || hasEntry;

    return Semantics(
      button: canOpen,
      child: InkResponse(
        onTap: canOpen ? () => openLogForDate(context, date) : null,
        radius: 22,
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: background,
              border: border,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$dayNumber',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 14,
                  // Today is tinted only when it has no fill of its own to
                  // read against.
                  color: isToday && !completed
                      ? theme.colorScheme.primary
                      : textColor,
                  fontWeight:
                      isToday || completed ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
