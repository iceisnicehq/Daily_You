import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/models/goal.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:daily_you/models/tag_icon_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Exercises the real goal DDL from [AppDatabase.createGoalTables] against an
/// in-memory SQLite database, so a mismatch between the model's column names
/// and the schema fails here instead of on a user's device.
void main() {
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await AppDatabase.createGoalTables(db);
  });

  tearDown(() async {
    await db.close();
  });

  Goal sampleGoal() {
    final now = DateTime(2026, 1, 5, 9, 30);
    return Goal(
      name: 'Exercise',
      icon: 'fitnessCenter',
      iconType: TagIconType.materialIcon,
      color: 0xff62A0EA,
      startDate: DateTime(2026, 1, 5),
      frequencyType: GoalFrequencyType.specificDays,
      frequencyValue: Goal.weekdayMask([DateTime.monday, DateTime.thursday]),
      reminderMinutes: 8 * 60,
      reminderNote: 'Time to move',
      timeCreate: now,
      timeModified: now,
    );
  }

  Future<Set<String>> columnsOf(String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((row) => row['name'] as String).toSet();
  }

  group('goals table', () {
    test('has exactly the columns the model writes', () async {
      expect(await columnsOf(goalsTable), GoalFields.values.toSet());
    });

    test('round-trips a goal through insert and read', () async {
      final goal = sampleGoal();
      final id = await db.insert(goalsTable, goal.toJson());

      final rows = await db.query(goalsTable,
          where: '${GoalFields.id} = ?', whereArgs: [id]);
      final restored = Goal.fromJson(rows.single);

      expect(restored.id, id);
      expect(restored.name, 'Exercise');
      expect(restored.icon, 'fitnessCenter');
      expect(restored.iconType, TagIconType.materialIcon);
      expect(restored.color, 0xff62A0EA);
      expect(restored.startDate, DateTime(2026, 1, 5));
      expect(restored.frequencyType, GoalFrequencyType.specificDays);
      expect(restored.scheduledWeekdays,
          {DateTime.monday, DateTime.thursday});
      expect(restored.reminderMinutes, 8 * 60);
      expect(restored.reminderNote, 'Time to move');
      expect(restored.status, GoalStatus.active);
    });

    test('applies defaults for a minimal insert', () async {
      final id = await db.insert(goalsTable, {
        GoalFields.name: 'Read',
        GoalFields.startDate: DateTime(2026, 1, 5).toIso8601String(),
        GoalFields.timeCreate: DateTime(2026, 1, 5).toIso8601String(),
        GoalFields.timeModified: DateTime(2026, 1, 5).toIso8601String(),
      });

      final rows = await db.query(goalsTable,
          where: '${GoalFields.id} = ?', whereArgs: [id]);
      final restored = Goal.fromJson(rows.single);

      expect(restored.status, GoalStatus.active);
      expect(restored.frequencyType, GoalFrequencyType.timesPerWeek);
      expect(restored.frequencyValue, 7);
      expect(restored.iconType, TagIconType.character);
      expect(restored.sortOrder, 0);
      expect(restored.reminderMinutes, isNull);
    });
  });

  group('goal_logs table', () {
    test('has exactly the columns the model writes', () async {
      expect(await columnsOf(goalLogsTable), GoalLogFields.values.toSet());
    });

    test('rejects a second completion for the same goal on the same day',
        () async {
      final goalId = await db.insert(goalsTable, sampleGoal().toJson());
      final log = GoalLog(
        goalId: goalId,
        logDate: DateTime(2026, 1, 5),
        timeCreate: DateTime(2026, 1, 5, 20, 0),
      );

      await db.insert(goalLogsTable, log.toJson());

      expect(
        () => db.insert(goalLogsTable, log.toJson()),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('a differing time of day still collides, because the key is the day',
        () async {
      final goalId = await db.insert(goalsTable, sampleGoal().toJson());
      final morning = GoalLog(
        goalId: goalId,
        logDate: DateTime(2026, 1, 5, 7, 0),
        timeCreate: DateTime(2026, 1, 5, 7, 0),
      );
      final evening = GoalLog(
        goalId: goalId,
        logDate: DateTime(2026, 1, 5, 22, 30),
        timeCreate: DateTime(2026, 1, 5, 22, 30),
      );

      await db.insert(goalLogsTable, morning.toJson());
      expect(
        () => db.insert(goalLogsTable, evening.toJson()),
        throwsA(isA<DatabaseException>()),
      );

      final rows = await db.query(goalLogsTable);
      expect(rows, hasLength(1));
    });

    test('allows the same day for different goals', () async {
      final firstId = await db.insert(goalsTable, sampleGoal().toJson());
      final secondId = await db.insert(
          goalsTable, sampleGoal().copy(name: 'Read').toJson());
      final day = DateTime(2026, 1, 5);

      await db.insert(
          goalLogsTable,
          GoalLog(goalId: firstId, logDate: day, timeCreate: day).toJson());
      await db.insert(
          goalLogsTable,
          GoalLog(goalId: secondId, logDate: day, timeCreate: day).toJson());

      expect(await db.query(goalLogsTable), hasLength(2));
    });

    test('allows different days for the same goal', () async {
      final goalId = await db.insert(goalsTable, sampleGoal().toJson());

      for (final day in [
        DateTime(2026, 1, 5),
        DateTime(2026, 1, 6),
        DateTime(2026, 1, 7),
      ]) {
        await db.insert(
            goalLogsTable,
            GoalLog(goalId: goalId, logDate: day, timeCreate: day).toJson());
      }

      expect(await db.query(goalLogsTable), hasLength(3));
    });
  });
}
