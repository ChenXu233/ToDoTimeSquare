import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../database/schema/task_dependencies.dart';

part 'task_dependency_repository.g.dart';

/// 任务依赖（DAG 边）仓储。
@DriftAccessor(tables: [TaskDependencies])
class TaskDependencyRepository
    extends DatabaseAccessor<AppDatabase>
    with _$TaskDependencyRepositoryMixin {
  TaskDependencyRepository(super.db);

  Future<List<TaskDependency>> getAllDependencies() =>
      (select(taskDependencies)..orderBy([
            (t) => OrderingTerm(expression: t.todoId),
            (t) => OrderingTerm(expression: t.dependsOnTodoId),
          ]))
          .get();

  /// 返回 todoId -> 前置任务 ID 集合。
  Future<Map<String, Set<String>>> getDependencyMap() async {
    final rows = await getAllDependencies();
    final map = <String, Set<String>>{};
    for (final row in rows) {
      map.putIfAbsent(row.todoId, () => <String>{}).add(row.dependsOnTodoId);
    }
    return map;
  }

  Future<Set<String>> getDependenciesFor(String todoId) async {
    final rows = await (select(taskDependencies)
          ..where((t) => t.todoId.equals(todoId)))
        .get();
    return rows.map((r) => r.dependsOnTodoId).toSet();
  }

  Future<void> addDependency(
    String todoId,
    String dependsOnTodoId, {
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    await into(taskDependencies).insert(
      TaskDependenciesCompanion.insert(
        todoId: todoId,
        dependsOnTodoId: dependsOnTodoId,
        createdAt: Value(timestamp),
        updatedAt: Value(timestamp),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> removeDependency(String todoId, String dependsOnTodoId) async {
    await (delete(taskDependencies)..where(
          (t) =>
              t.todoId.equals(todoId) &
              t.dependsOnTodoId.equals(dependsOnTodoId),
        ))
        .go();
  }

  /// 用给定集合覆盖一个任务的全部前置依赖。
  Future<void> replaceDependencies(
    String todoId,
    Set<String> dependsOnIds, {
    DateTime? now,
  }) async {
    await transaction(() async {
      await (delete(taskDependencies)..where((t) => t.todoId.equals(todoId)))
          .go();
      final timestamp = now ?? DateTime.now();
      for (final dependencyId in dependsOnIds) {
        await into(taskDependencies).insert(
          TaskDependenciesCompanion.insert(
            todoId: todoId,
            dependsOnTodoId: dependencyId,
            createdAt: Value(timestamp),
            updatedAt: Value(timestamp),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  /// 删除一个任务相关的所有依赖（作为任务本身或作为其他任务的前置）。
  Future<void> deleteForTask(String todoId) async {
    await (delete(taskDependencies)..where(
          (t) => t.todoId.equals(todoId) | t.dependsOnTodoId.equals(todoId),
        ))
        .go();
  }

  Future<void> deleteForTasks(Iterable<String> todoIds) async {
    final ids = todoIds.toSet();
    if (ids.isEmpty) return;
    await transaction(() async {
      for (final id in ids) {
        await (delete(taskDependencies)..where(
              (t) => t.todoId.equals(id) | t.dependsOnTodoId.equals(id),
            ))
            .go();
      }
    });
  }
}
