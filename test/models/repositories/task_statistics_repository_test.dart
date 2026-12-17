import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_statistics_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';

void main() {
  group('TaskStatisticsRepository 聚合与趋势', () {
    late AppDatabase db;
    late TodoRepository todos;
    late TaskStatisticsRepository stats;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    TaskModel task(
      String id, {
      required DateTime createdAt,
      required int importance,
      bool completed = false,
      DateTime? completedAt,
    }) {
      return TaskModel(
        id: id,
        title: id,
        importance: importance,
        isCompleted: completed,
        createdAt: createdAt,
        updatedAt: createdAt,
        completedAt: completedAt,
      );
    }

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      todos = TodoRepository(db);
      stats = TaskStatisticsRepository(db);

      await todos.createTask(
        task(
          'today-high-done',
          createdAt: today.add(const Duration(hours: 1)),
          importance: 3,
          completed: true,
          completedAt: today.add(const Duration(hours: 2)),
        ),
      );
      await todos.createTask(
        task(
          'today-medium-open',
          createdAt: today.add(const Duration(hours: 1)),
          importance: 2,
        ),
      );
      // 较早创建、最近完成：属于今日完成，但不属于今日创建
      await todos.createTask(
        task(
          'old-low-done-today',
          createdAt: today.subtract(const Duration(days: 20)),
          importance: 1,
          completed: true,
          completedAt: today.add(const Duration(hours: 3)),
        ),
      );
      await todos.createTask(
        task(
          'old-high-done-before',
          createdAt: today.subtract(const Duration(days: 30)),
          importance: 3,
          completed: true,
          completedAt: today.subtract(const Duration(days: 3)),
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'completion stats computed in SQL with importance breakdown',
      () async {
        final result = await stats.getTaskCompletionStats();
        expect(result.totalTasks, 4);
        expect(result.completedTasks, 3);
        expect(result.createdToday, 2);
        expect(
          result.completedToday,
          2,
        ); // today-high-done + old-low-done-today
        expect(result.byImportance, {3: 2, 2: 1, 1: 1});
        expect(result.completionRate, closeTo(0.75, 0.0001));
      },
    );

    test(
      'completion trend includes tasks completed in range even if created earlier',
      () async {
        final trend = await stats.getCompletionTrend(days: 7);
        expect(trend, hasLength(7));
        final todayPoint = trend.firstWhere((p) => p.date == today);
        expect(todayPoint.created, 2);
        expect(todayPoint.completed, 2);
        final threeDaysAgo = DateTime(today.year, today.month, today.day - 3);
        expect(trend.firstWhere((p) => p.date == threeDaysAgo).completed, 1);
      },
    );
  });
}
