import 'package:daily_you/database/app_database.dart';
import 'package:daily_you/models/goal.dart';

class GoalDao {
  static Future<List<Goal>> getAll() async {
    final db = AppDatabase.instance.database!;
    final rows = await db.query(goalsTable,
        orderBy: '${GoalFields.sortOrder} ASC, ${GoalFields.name} ASC');
    return rows.map((json) => Goal.fromJson(json)).toList();
  }

  static Future<Goal?> get(int id) async {
    final db = AppDatabase.instance.database!;
    final maps = await db.query(
      goalsTable,
      columns: GoalFields.values,
      where: '${GoalFields.id} = ?',
      whereArgs: [id],
    );
    if (maps.isEmpty) return null;
    return Goal.fromJson(maps.first);
  }

  static Future<Goal> add(Goal goal) async {
    final db = AppDatabase.instance.database!;
    final id = await db.insert(goalsTable, goal.toJson());
    return goal.copy(id: id);
  }

  static Future<void> update(Goal goal) async {
    final db = AppDatabase.instance.database!;
    await db.update(
      goalsTable,
      goal.toJson(),
      where: '${GoalFields.id} = ?',
      whereArgs: [goal.id],
    );
  }

  static Future<void> remove(int id) async {
    final db = AppDatabase.instance.database!;
    await db.delete(
      goalsTable,
      where: '${GoalFields.id} = ?',
      whereArgs: [id],
    );
  }
}
