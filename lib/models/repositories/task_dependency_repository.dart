import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../database/schema/task_dependencies.dart';
import '../database/schema/sync_metadata.dart';

part 'task_dependency_repository.g.dart';

/// 任务依赖（DAG 边）仓储。
@DriftAccessor(tables: [TaskDependencies, SyncMetadataTable])
class TaskDependencyRepository extends DatabaseAccessor<AppDatabase>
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
    final rows = await (select(
      taskDependencies,
    )..where((t) => t.todoId.equals(todoId))).get();
    return rows.map((r) => r.dependsOnTodoId).toSet();
  }

  static String edgeEntityId(String todoId, String dependsOnTodoId) =>
      '$todoId|$dependsOnTodoId';

  Future<void> _recordDeletion(
    String todoId,
    String dependsOnTodoId,
    DateTime deletedAt,
  ) {
    return into(syncMetadataTable).insertOnConflictUpdate(
      SyncMetadataTableCompanion(
        entityType: const Value('task_dependency'),
        entityId: Value(edgeEntityId(todoId, dependsOnTodoId)),
        syncStatus: const Value('pending'),
        updatedAt: Value(deletedAt),
        deletedAt: Value(deletedAt),
      ),
    );
  }

  Future<void> _clearDeletion(String todoId, String dependsOnTodoId) async {
    await (delete(syncMetadataTable)..where(
          (m) =>
              m.entityType.equals('task_dependency') &
              m.entityId.equals(edgeEntityId(todoId, dependsOnTodoId)) &
              m.deletedAt.isNotNull(),
        ))
        .go();
  }

  Future<void> addDependency(
    String todoId,
    String dependsOnTodoId, {
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    await transaction(() async {
      await into(taskDependencies).insert(
        TaskDependenciesCompanion.insert(
          todoId: todoId,
          dependsOnTodoId: dependsOnTodoId,
          createdAt: Value(timestamp),
          updatedAt: Value(timestamp),
        ),
        mode: InsertMode.insertOrIgnore,
      );
      await _clearDeletion(todoId, dependsOnTodoId);
    });
  }

  Future<void> removeDependency(
    String todoId,
    String dependsOnTodoId, {
    DateTime? now,
  }) async {
    await transaction(() async {
      final existing =
          await (select(taskDependencies)..where(
                (t) =>
                    t.todoId.equals(todoId) &
                    t.dependsOnTodoId.equals(dependsOnTodoId),
              ))
              .getSingleOrNull();
      if (existing == null) return;
      await (delete(taskDependencies)..where(
            (t) =>
                t.todoId.equals(todoId) &
                t.dependsOnTodoId.equals(dependsOnTodoId),
          ))
          .go();
      await _recordDeletion(todoId, dependsOnTodoId, now ?? DateTime.now());
    });
  }

  /// 用给定集合覆盖一个任务的全部前置依赖。
  /// 只为真正被移除的边记录删除墓碑，不刷新保留边的 updated_at。
  Future<void> replaceDependencies(
    String todoId,
    Set<String> dependsOnIds, {
    DateTime? now,
  }) async {
    await transaction(() async {
      final timestamp = now ?? DateTime.now();
      final existingRows = await (select(
        taskDependencies,
      )..where((t) => t.todoId.equals(todoId))).get();
      final existingIds = existingRows.map((r) => r.dependsOnTodoId).toSet();
      final removedIds = existingIds.difference(dependsOnIds);
      for (final dependencyId in removedIds) {
        await (delete(taskDependencies)..where(
              (t) =>
                  t.todoId.equals(todoId) &
                  t.dependsOnTodoId.equals(dependencyId),
            ))
            .go();
        await _recordDeletion(todoId, dependencyId, timestamp);
      }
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
        await _clearDeletion(todoId, dependencyId);
      }
    });
  }

  /// 删除一个任务相关的所有依赖（作为任务本身或作为其他任务的前置）。
  Future<void> deleteForTask(String todoId, {DateTime? now}) =>
      deleteForTasks([todoId], now: now);

  Future<void> deleteForTasks(Iterable<String> todoIds, {DateTime? now}) async {
    final ids = todoIds.toSet().toList();
    if (ids.isEmpty) return;
    final timestamp = now ?? DateTime.now();
    await transaction(() async {
      final rows = await (select(
        taskDependencies,
      )..where((t) => t.todoId.isIn(ids) | t.dependsOnTodoId.isIn(ids))).get();
      if (rows.isEmpty) return;
      await (delete(
        taskDependencies,
      )..where((t) => t.todoId.isIn(ids) | t.dependsOnTodoId.isIn(ids))).go();
      for (final row in rows) {
        await _recordDeletion(row.todoId, row.dependsOnTodoId, timestamp);
      }
    });
  }
}
