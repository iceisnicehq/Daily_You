import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/models/goal_log.dart';
import 'package:sqflite/sqflite.dart';

class GoalLogDao {
  static Future<List<GoalLog>> getAll() async {
    final db = AppDatabase.instance.database!;
    final rows =
        await db.query(goalLogsTable, orderBy: '${GoalLogFields.logDate} DESC');
    return rows.map((json) => GoalLog.fromJson(json)).toList();
  }

  static Future<List<GoalLog>> getForGoal(int goalId) async {
    final db = AppDatabase.instance.database!;
    final rows = await db.query(
      goalLogsTable,
      columns: GoalLogFields.values,
      where: '${GoalLogFields.goalId} = ?',
      whereArgs: [goalId],
      orderBy: '${GoalLogFields.logDate} DESC',
    );
    return rows.map((json) => GoalLog.fromJson(json)).toList();
  }

  /// Inserts a completion, replacing any existing row for the same goal and
  /// day so the unique day key is never violated.
  static Future<GoalLog> add(GoalLog log) async {
    final db = AppDatabase.instance.database!;
    final id = await db.insert(goalLogsTable, log.toJson(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    return log.copy(id: id, logDate: GoalLog.normalizeDate(log.logDate));
  }

  static Future<void> remove(int id) async {
    final db = AppDatabase.instance.database!;
    await db.delete(
      goalLogsTable,
      where: '${GoalLogFields.id} = ?',
      whereArgs: [id],
    );
  }

  static Future<void> removeForGoalOnDate(int goalId, DateTime date) async {
    final db = AppDatabase.instance.database!;
    await db.delete(
      goalLogsTable,
      where: '${GoalLogFields.goalId} = ? AND ${GoalLogFields.logDate} = ?',
      whereArgs: [goalId, GoalLog.normalizeDate(date).toIso8601String()],
    );
  }

  static Future<void> removeAllForGoal(int goalId) async {
    final db = AppDatabase.instance.database!;
    await db.delete(
      goalLogsTable,
      where: '${GoalLogFields.goalId} = ?',
      whereArgs: [goalId],
    );
  }
}
