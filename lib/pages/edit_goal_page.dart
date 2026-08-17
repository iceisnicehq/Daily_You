import 'dart:io';

import 'package:daily_you/config_provider.dart';
import 'package:daily_you/l10n/generated/app_localizations.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/notification_manager.dart';
import 'package:daily_you/models/tag_icon_type.dart';
import 'package:daily_you/providers/goals_provider.dart';
import 'package:daily_you/time_manager.dart';
import 'package:daily_you/widgets/color_picker_dialog.dart';
import 'package:daily_you/widgets/color_swatch_row.dart';
import 'package:daily_you/widgets/confirm_dialog.dart';
import 'package:daily_you/widgets/connected_button_group.dart';
import 'package:daily_you/widgets/delete_confirm_dialog.dart';
import 'package:daily_you/widgets/icon_picker_dialog.dart';
import 'package:daily_you/widgets/tag_icon_glyph.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Creates or edits a [Goal]. Returns nothing; changes are written straight
/// through [GoalsProvider].
class AddEditGoalPage extends StatefulWidget {
  final Goal? goal;

  const AddEditGoalPage({super.key, this.goal});

  @override
  State<AddEditGoalPage> createState() => _AddEditGoalPageState();
}

class _AddEditGoalPageState extends State<AddEditGoalPage> {
  static const int _defaultReminderMinutes = 9 * 60;

  late final TextEditingController _nameController;
  late final TextEditingController _noteController;

  String? _icon;
  TagIconType _iconType = TagIconType.character;
  int? _color;
  late DateTime _startDate;
  late GoalFrequencyType _frequencyType;

  // Both frequency modes keep their own value so switching back and forth
  // doesn't lose what the user already picked.
  int _timesPerWeek = 7;
  Set<int> _weekdays = {};

  int? _reminderMinutes;

  bool get _isEditing => widget.goal != null;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _nameController = TextEditingController(text: goal?.name ?? '');
    _noteController = TextEditingController(text: goal?.reminderNote ?? '');
    _nameController.addListener(() => setState(() {}));

    _icon = goal?.icon;
    _iconType = goal?.iconType ?? TagIconType.character;
    _color = goal?.color;
    _startDate = goal?.startDate ?? DateTime.now();
    _frequencyType = goal?.frequencyType ?? GoalFrequencyType.timesPerWeek;
    _reminderMinutes = goal?.reminderMinutes;

    if (goal != null) {
      if (goal.frequencyType == GoalFrequencyType.timesPerWeek) {
        _timesPerWeek = goal.weeklyTarget;
        _weekdays = {};
      } else {
        _weekdays = goal.scheduledWeekdays;
        _timesPerWeek = goal.weeklyTarget.clamp(1, 7);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Color _effectiveColor(BuildContext context) =>
      _color != null ? Color(_color!) : Theme.of(context).colorScheme.primary;

  bool get _canSave {
    if (_nameController.text.trim().isEmpty) return false;
    if (_frequencyType == GoalFrequencyType.specificDays &&
        _weekdays.isEmpty) {
      return false;
    }
    return true;
  }

  int get _frequencyValue => _frequencyType == GoalFrequencyType.timesPerWeek
      ? _timesPerWeek
      : Goal.weekdayMask(_weekdays);

  Future<void> _save() async {
    if (!_canSave) return;
    final now = DateTime.now();
    final note = _noteController.text.trim();
    final goalsProvider = context.read<GoalsProvider>();
    final navigator = Navigator.of(context);

    if (_isEditing) {
      await goalsProvider.update(widget.goal!.copy(
        name: _nameController.text.trim(),
        icon: _icon,
        iconType: _iconType,
        color: _color,
        startDate: _startDate,
        frequencyType: _frequencyType,
        frequencyValue: _frequencyValue,
        reminderMinutes: _reminderMinutes,
        reminderNote: _reminderMinutes == null || note.isEmpty ? null : note,
        timeModified: now,
      ));
    } else {
      await goalsProvider.add(Goal(
        name: _nameController.text.trim(),
        icon: _icon,
        iconType: _iconType,
        color: _color,
        startDate: _startDate,
        frequencyType: _frequencyType,
        frequencyValue: _frequencyValue,
        reminderMinutes: _reminderMinutes,
        reminderNote: _reminderMinutes == null || note.isEmpty ? null : note,
        timeCreate: now,
        timeModified: now,
      ));
    }

    navigator.pop();
  }

  Future<void> _confirmArchive() async {
    final goal = widget.goal;
    if (goal == null) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.goalArchiveAction,
      message: l10n.goalArchiveMessage(goal.name),
      confirmLabel: l10n.goalArchiveAction,
    );
    if (!confirmed || !mounted) return;
    await context.read<GoalsProvider>().archive(goal);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmDelete() async {
    final goal = widget.goal;
    if (goal == null) return;
    final l10n = AppLocalizations.of(context)!;
    final goalsProvider = context.read<GoalsProvider>();
    final completions = goalsProvider.completionCountForGoal(goal.id!);
    final confirmed = await showDeleteConfirmDialog(
      context,
      message: l10n.goalDeleteMessage(completions, goal.name),
    );
    if (!confirmed || !mounted) return;
    await goalsProvider.remove(goal);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _showIconPicker() async {
    final result = await showDialog<IconPickerResult>(
      context: context,
      builder: (context) =>
          IconPickerDialog(previewColor: _effectiveColor(context)),
    );
    if (result != null) {
      setState(() {
        _icon = result.value;
        _iconType = result.type;
      });
    }
  }

  Future<void> _showColorPicker() async {
    final result = await showDialog<ColorPickerResult>(
      context: context,
      builder: (context) => ColorPickerDialog(
        initialColor: _color != null ? Color(_color!) : null,
        showNoneOption: true,
      ),
    );
    if (result != null) {
      setState(() => _color = result.color?.toARGB32());
    }
  }

  Future<void> _pickStartDate() async {
    final picked = await TimeManager.pickDate(
      context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
    );
    if (picked != null) {
      setState(() => _startDate = picked);
    }
  }

  /// Turning a reminder on needs notification and exact-alarm permission, so
  /// the switch only moves once the user has granted them.
  Future<void> _setReminderEnabled(bool enabled) async {
    if (!enabled) {
      setState(() => _reminderMinutes = null);
      return;
    }

    if (Platform.isAndroid &&
        !await NotificationManager.instance.hasNotificationPermission()) {
      return;
    }

    if (mounted) {
      setState(() => _reminderMinutes = _defaultReminderMinutes);
    }
  }

  Future<void> _pickReminderTime() async {
    final current = _reminderMinutes ?? _defaultReminderMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null) {
      setState(() => _reminderMinutes = picked.hour * 60 + picked.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? l10n.editGoalTitle : l10n.newGoalTitle),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.check_rounded),
            tooltip: MaterialLocalizations.of(context).saveButtonLabel,
            onPressed: _canSave ? _save : null,
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
            children: [
              _buildIdentityCard(context, l10n, theme),
              const SizedBox(height: 8),
              _buildScheduleCard(context, l10n, theme),
              const SizedBox(height: 8),
              _buildReminderCard(context, l10n, theme),
              if (_isEditing) ...[
                const SizedBox(height: 16),
                _buildManagementActions(context, l10n, theme),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Icon, name, and color.
  Widget _buildIdentityCard(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final hasIcon = _icon != null && _icon!.isNotEmpty;
    final goalColor = _effectiveColor(context);

    return Card.filled(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          onTap: _showIconPicker,
                          child: Card.filled(
                            margin: EdgeInsets.zero,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: Center(
                              child: TagIconGlyph(
                                icon: _icon,
                                iconType: _iconType,
                                fallbackIcon: Icons.flag_rounded,
                                color: goalColor,
                                size: 28,
                              ),
                            ),
                          ),
                        ),
                        if (hasIcon)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _icon = null;
                                _iconType = TagIconType.character;
                              }),
                              child: const Icon(Icons.close, size: 14),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Card.filled(
                      margin: EdgeInsets.zero,
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0),
                        child: TextField(
                          autofocus: !_isEditing,
                          controller: _nameController,
                          maxLines: 1,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: l10n.nameHint,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ColorSwatchRow(
              label: l10n.tagColorLabel,
              color: goalColor,
              onTap: _showColorPicker,
            ),
          ],
        ),
      ),
    );
  }

  // Start date and frequency.
  Widget _buildScheduleCard(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    return Card.filled(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.goalStartDateLabel,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickStartDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: Text(TimeManager.formatDate(_startDate, context)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              l10n.goalFrequencyLabel,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ConnectedButtonGroup(
              labels: [
                l10n.goalFrequencyTimesPerWeek,
                l10n.goalFrequencySpecificDays,
              ],
              selectedIndex:
                  _frequencyType == GoalFrequencyType.timesPerWeek ? 0 : 1,
              onSelectionChanged: (selectedIndex) => setState(() {
                _frequencyType = selectedIndex == 0
                    ? GoalFrequencyType.timesPerWeek
                    : GoalFrequencyType.specificDays;
              }),
            ),
            const SizedBox(height: 12),
            if (_frequencyType == GoalFrequencyType.timesPerWeek)
              _buildTimesPerWeekPicker(context, l10n, theme)
            else
              _buildWeekdayPicker(context, l10n, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildTimesPerWeekPicker(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var count = 1; count <= 7; count++)
              ChoiceChip(
                label: Text('$count'),
                selected: _timesPerWeek == count,
                onSelected: (_) => setState(() => _timesPerWeek = count),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _timesPerWeek == 7
              ? l10n.goalEveryDayValue
              : l10n.goalTimesPerWeekValue(_timesPerWeek),
          style: TextStyle(
            fontSize: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildWeekdayPicker(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final configProvider = Provider.of<ConfigProvider>(context);
    final firstDayIndex = configProvider.getFirstDayOfWeekIndex(context);
    // Index 0 is Monday, matching DateTime.weekday numbering offset by one.
    final labels = TimeManager.daysOfWeekLabels(context);
    final orderedIndices = [
      for (var offset = 0; offset < 7; offset++) (firstDayIndex + offset) % 7,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final index in orderedIndices)
              FilterChip(
                label: Text(labels[index]),
                selected: _weekdays.contains(index + 1),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _weekdays = {..._weekdays, index + 1};
                  } else {
                    _weekdays = {..._weekdays}..remove(index + 1);
                  }
                }),
              ),
          ],
        ),
        if (_weekdays.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l10n.goalSpecificDaysEmpty,
            style: TextStyle(fontSize: 14, color: theme.colorScheme.error),
          ),
        ],
      ],
    );
  }

  // Optional reminder time and the note used as the notification body.
  Widget _buildReminderCard(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final hasReminder = _reminderMinutes != null;

    return Card.filled(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.goalReminderLabel,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                Switch(
                  value: hasReminder,
                  onChanged: (enabled) => _setReminderEnabled(enabled),
                ),
              ],
            ),
            if (hasReminder) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.settingsReminderTime,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickReminderTime,
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(TimeManager.timeOfDayString(
                      context,
                      TimeOfDay(
                        hour: _reminderMinutes! ~/ 60,
                        minute: _reminderMinutes! % 60,
                      ),
                    )),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Card.filled(
                margin: EdgeInsets.zero,
                color: theme.colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: TextField(
                    controller: _noteController,
                    maxLines: 2,
                    minLines: 1,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: l10n.goalReminderNoteLabel,
                      hintText: l10n.goalReminderNoteHint,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildManagementActions(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.goal!.isActive)
          TextButton.icon(
            onPressed: _confirmArchive,
            icon: const Icon(Icons.archive_rounded),
            label: Text(l10n.goalArchiveAction),
          )
        else
          TextButton.icon(
            onPressed: () async {
              final goalsProvider = context.read<GoalsProvider>();
              await goalsProvider.restore(widget.goal!);
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.unarchive_rounded),
            label: Text(l10n.goalRestoreAction),
          ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: _confirmDelete,
          icon: const Icon(Icons.delete_rounded),
          label: Text(MaterialLocalizations.of(context).deleteButtonTooltip),
          style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error),
        ),
      ],
    );
  }
}
