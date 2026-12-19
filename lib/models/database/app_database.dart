import 'package:drift/drift.dart';
import 'database_factory.dart';
import 'schema/todos.dart';
import 'schema/focus_records.dart';
import 'schema/habits.dart';
import 'schema/habit_logs.dart';
import 'schema/task_tags.dart';
import 'schema/task_tag_relations.dart';
import 'schema/task_dependencies.dart';
import 'schema/sync_metadata.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Todos,
    FocusRecords,
    Habits,
    HabitLogs,
    TaskTags,
    TaskTagRelations,
    TaskDependencies,
    SyncMetadataTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  static AppDatabase? _instance;
  static AppDatabase get instance => _instance!;

  @override
  int get schemaVersion => 6;

  AppDatabase(super.executor);

  /// 当前单例（未初始化时为 null）。用于诊断与测试清理。
  static AppDatabase? get instanceOrNull => _instance;

  static Future<AppDatabase> getInstance() async {
    _instance ??= AppDatabase(await _createExecutor());
    return _instance!;
  }

  /// 仅供测试注入/替换单例，避免测试触碰真实磁盘数据库。
  static void setInstanceForTesting(AppDatabase? db) {
    _instance = db;
  }

  static Future<QueryExecutor> _createExecutor() async {
    // 工厂模式：使用 drift_flutter 隐藏平台差异
    return DatabaseFactory.createExecutor();
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.createTable(habits);
          await m.createTable(habitLogs);
        }
        if (from < 3) {
          await m.createTable(taskTags);
          await m.createTable(taskTagRelations);
          await m.createIndex(taskTagsUserIdIdx);
          await m.createIndex(taskTagsTypeIdx);
          await m.createIndex(taskTagRelationsTodoIdIdx);
          await m.createIndex(taskTagRelationsTagIdIdx);
        }
        if (from < 4) {
          await m.createTable(syncMetadataTable);
        }
        if (from < 5) {
          // v5: 手动排序字段 + 真实索引（此前 indexes getter 并未生效）
          await m.addColumn(todos, todos.sortOrder);
          await m.createIndex(todosParentIdIdx);
          await m.createIndex(todosIsCompletedIdx);
          await m.createIndex(todosCreatedAtIdx);
          await m.createIndex(todosPlannedStartTimeIdx);
          await m.createIndex(todosUpdatedAtIdx);
          await m.createIndex(todosCompletedAtIdx);
          await m.createIndex(focusRecordsTaskIdIdx);
          await m.createIndex(focusRecordsStartTimeIdx);
          await m.createIndex(focusRecordsCreatedAtIdx);
          await m.createIndex(habitsIsActiveIdx);
          await m.createIndex(habitsCreatedAtIdx);
          await m.createIndex(habitsLinkedTodoIdIdx);
          await m.createIndex(habitLogsHabitIdIdx);
          await m.createIndex(habitLogsDateIdx);
          await m.createIndex(habitLogsHabitIdDateIdx);
          await m.createIndex(syncMetadataSyncStatusIdx);
          await m.createIndex(syncMetadataUpdatedAtIdx);
          await m.createIndex(syncMetadataEntityTypeIdx);
        }
        if (from < 6) {
          // v6: DAG 任务依赖边（前置任务关系）
          await m.createTable(taskDependencies);
          await m.createIndex(taskDependenciesTodoIdIdx);
          await m.createIndex(taskDependenciesDependsOnIdIdx);
        }
      },
    );
  }

  static Future<void> closeDatabase() async {
    final instance = _instance;
    _instance = null;
    if (instance != null) {
      await instance.close();
    }
  }
}
