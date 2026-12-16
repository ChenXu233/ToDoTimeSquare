import 'package:drift/drift.dart';

/// 任务重要性枚举
enum TodoImportance { low, medium, high }

/// 任务表定义
@TableIndex(name: 'todos_parent_id_idx', columns: {#parentId})
@TableIndex(name: 'todos_is_completed_idx', columns: {#isCompleted})
@TableIndex(name: 'todos_created_at_idx', columns: {#createdAt})
@TableIndex(name: 'todos_planned_start_time_idx', columns: {#plannedStartTime})
@TableIndex(name: 'todos_updated_at_idx', columns: {#updatedAt})
@TableIndex(name: 'todos_completed_at_idx', columns: {#completedAt})
class Todos extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get description => text().nullable()();
  IntColumn get estimatedDuration => integer().nullable()();
  IntColumn get importance => integer().withDefault(const Constant(1))();
  DateTimeColumn get plannedStartTime => dateTime().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  TextColumn get parentId => text().nullable()();

  /// 手动排序序号：同一父任务下越小越靠前。
  /// 0 是迁移旧数据时的默认值，同值回退到 createdAt 倒序。
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
