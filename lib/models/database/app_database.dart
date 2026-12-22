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
  int get schemaVersion => 7;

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
          await _createIndexIfNotExists(m, taskTagsUserIdIdx);
          await _createIndexIfNotExists(m, taskTagsTypeIdx);
          await _createIndexIfNotExists(m, taskTagRelationsTodoIdIdx);
          await _createIndexIfNotExists(m, taskTagRelationsTagIdIdx);
        }
        if (from < 4) {
          await m.createTable(syncMetadataTable);
        }
        if (from < 5) {
          // v5: 手动排序字段 + 真实索引（此前 indexes getter 并未生效）
          // 某些历史库 user_version=4 但缺少后建的表（如 sync_metadata）。
          // createTable 使用 IF NOT EXISTS，不会影响已有表。
          await m.createTable(taskTags);
          await m.createTable(taskTagRelations);
          await m.createTable(syncMetadataTable);
          // 某些历史 v4 数据库已经带有 sort_order（但 user_version 仍为 4），
          // 无条件 ADD COLUMN 会报 duplicate column name 并让所有后续查询失败。
          await _addColumnIfMissing(
            m,
            todos,
            'todos',
            'sort_order',
            todos.sortOrder,
          );
          // 历史 v4 习惯表还可能缺少后加的 linked_todo_id。
          await _addColumnIfMissing(
            m,
            habits,
            'habits',
            'linked_todo_id',
            habits.linkedTodoId,
          );
          await _createIndexIfNotExists(m, todosParentIdIdx);
          await _createIndexIfNotExists(m, todosIsCompletedIdx);
          await _createIndexIfNotExists(m, todosCreatedAtIdx);
          await _createIndexIfNotExists(m, todosPlannedStartTimeIdx);
          await _createIndexIfNotExists(m, todosUpdatedAtIdx);
          await _createIndexIfNotExists(m, todosCompletedAtIdx);
          await _createIndexIfNotExists(m, focusRecordsTaskIdIdx);
          await _createIndexIfNotExists(m, focusRecordsStartTimeIdx);
          await _createIndexIfNotExists(m, focusRecordsCreatedAtIdx);
          await _createIndexIfNotExists(m, habitsIsActiveIdx);
          await _createIndexIfNotExists(m, habitsCreatedAtIdx);
          await _createIndexIfNotExists(m, habitsLinkedTodoIdIdx);
          await _createIndexIfNotExists(m, habitLogsHabitIdIdx);
          await _createIndexIfNotExists(m, habitLogsDateIdx);
          await _createIndexIfNotExists(m, habitLogsHabitIdDateIdx);
          await _createIndexIfNotExists(m, syncMetadataSyncStatusIdx);
          await _createIndexIfNotExists(m, syncMetadataUpdatedAtIdx);
          await _createIndexIfNotExists(m, syncMetadataEntityTypeIdx);
        }
        if (from < 6) {
          // v6: DAG 任务依赖边（前置任务关系）
          await m.createTable(taskDependencies);
          await _createIndexIfNotExists(m, taskDependenciesTodoIdIdx);
          await _createIndexIfNotExists(m, taskDependenciesDependsOnIdIdx);
        }
        if (from < 7) {
          // v7: 习惯修改时间（可空列，历史行在同步时回退 created_at）
          await _addColumnIfMissing(
            m,
            habits,
            'habits',
            'updated_at',
            habits.updatedAt,
          );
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

/// Drift 的 `createIndex` 生成不带 `IF NOT EXISTS` 的 DDL；历史库可能存在
/// 已建好的索引，因此迁移时统一改写为幂等创建。
Future<void> _createIndexIfNotExists(Migrator m, Index index) async {
  for (final sql in index.createStatementsByDialect.values.toSet()) {
    final normalized = sql.replaceFirstMapped(
      RegExp(r'^CREATE (UNIQUE )?INDEX '),
      (match) => 'CREATE ${match.group(1) ?? ''}INDEX IF NOT EXISTS ',
    );
    await m.database.customStatement(normalized);
  }
}

/// 仅在列缺失时执行 `ALTER TABLE ... ADD COLUMN`，兼容列已存在但
/// `user_version` 仍为旧版本的历史数据库。
Future<void> _addColumnIfMissing(
  Migrator m,
  TableInfo table,
  String tableName,
  String columnName,
  GeneratedColumn column,
) async {
  final columns = await m.database
      .customSelect("PRAGMA table_info('$tableName')")
      .get();
  final exists = columns.any((row) => row.data['name'] == columnName);
  if (!exists) {
    await m.addColumn(table, column);
  }
}
