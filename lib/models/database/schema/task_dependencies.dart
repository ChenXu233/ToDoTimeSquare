import 'package:drift/drift.dart';

/// 任务依赖关系：todoId 依赖 dependsOnTodoId（前者必须在后者完成后开始）。
@TableIndex(name: 'task_dependencies_todo_id_idx', columns: {#todoId})
@TableIndex(
  name: 'task_dependencies_depends_on_id_idx',
  columns: {#dependsOnTodoId},
)
class TaskDependencies extends Table {
  TextColumn get todoId => text()();
  TextColumn get dependsOnTodoId => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {todoId, dependsOnTodoId};
}
