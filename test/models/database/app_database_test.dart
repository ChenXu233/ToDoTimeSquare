import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:todo_time_square/models/database/app_database.dart';

void main() {
  group('AppDatabase', () {
    test('closeDatabase 关闭实例并清空单例，不会无限递归', () async {
      final db = AppDatabase(NativeDatabase.memory());
      AppDatabase.setInstanceForTesting(db);
      expect(AppDatabase.instanceOrNull, same(db));

      await AppDatabase.closeDatabase();

      expect(AppDatabase.instanceOrNull, isNull);
      // 再次调用应为安全的空操作
      await AppDatabase.closeDatabase();
    });

    test('新库创建了 todos/focus_records/habit_logs 等真实索引', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final rows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final names = rows.map((r) => r.read<String>('name')).toSet();

      expect(
        names,
        containsAll([
          'todos_parent_id_idx',
          'todos_is_completed_idx',
          'todos_created_at_idx',
          'todos_planned_start_time_idx',
          'todos_updated_at_idx',
          'todos_completed_at_idx',
          'focus_records_task_id_idx',
          'focus_records_start_time_idx',
          'habits_is_active_idx',
          'habit_logs_habit_id_idx',
          'habit_logs_date_idx',
          'habit_logs_habit_id_date_idx',
          'sync_metadata_updated_at_idx',
          'task_tags_user_id_idx',
          'task_tag_relations_todo_id_idx',
          'task_dependencies_todo_id_idx',
          'task_dependencies_depends_on_id_idx',
        ]),
      );
    });

    test('v4 数据库迁移到 v5：新增 sort_order 列并补建索引', () async {
      final dir = await Directory.systemTemp.createTemp('todo_time_square_migration_');
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}${Platform.pathSeparator}test.db');

      // 先创建当前 schema 的数据库
      final initial = AppDatabase(NativeDatabase(file));
      await initial.customSelect('SELECT 1').get();
      await initial.close();

      // 降级为 v4：删除 v5 新增的列与索引（真实 v4 只有 task_tags 相关索引）
      const v5Indexes = [
        'todos_parent_id_idx',
        'todos_is_completed_idx',
        'todos_created_at_idx',
        'todos_planned_start_time_idx',
        'todos_updated_at_idx',
        'todos_completed_at_idx',
        'focus_records_task_id_idx',
        'focus_records_start_time_idx',
        'focus_records_created_at_idx',
        'habits_is_active_idx',
        'habits_created_at_idx',
        'habits_linked_todo_id_idx',
        'habit_logs_habit_id_idx',
        'habit_logs_date_idx',
        'habit_logs_habit_id_date_idx',
        'sync_metadata_sync_status_idx',
        'sync_metadata_updated_at_idx',
        'sync_metadata_entity_type_idx',
      ];
      final raw = sqlite.sqlite3.open(file.path);
      for (final indexName in v5Indexes) {
        raw.execute('DROP INDEX IF EXISTS $indexName');
      }
      raw.execute('DROP TABLE IF EXISTS task_dependencies');
      raw.execute('ALTER TABLE todos DROP COLUMN sort_order');
      raw.execute('PRAGMA user_version = 4');
      raw.dispose();

      // 用当前代码重新打开应自动执行 v4 -> v5 迁移
      final migrated = AppDatabase(NativeDatabase(file));
      addTearDown(migrated.close);
      final cols = await migrated.customSelect('PRAGMA table_info(todos)').get();
      final columnNames = cols.map((r) => r.read<String>('name')).toSet();
      expect(columnNames, contains('sort_order'));

      final indexes = await migrated
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final indexNames = indexes.map((r) => r.read<String>('name')).toSet();
      expect(
        indexNames,
        containsAll([
          'todos_parent_id_idx',
          'todos_updated_at_idx',
          'focus_records_task_id_idx',
          'habit_logs_habit_id_idx',
          'sync_metadata_updated_at_idx',
          'task_dependencies_todo_id_idx',
          'task_dependencies_depends_on_id_idx',
        ]),
      );
    });

    test('v5 数据库迁移到 v6：新增 task_dependencies 表与索引', () async {
      final dir = await Directory.systemTemp.createTemp(
        'todo_time_square_migration_v6_',
      );
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}${Platform.pathSeparator}test.db');

      final initial = AppDatabase(NativeDatabase(file));
      await initial.customSelect('SELECT 1').get();
      await initial.close();

      final raw = sqlite.sqlite3.open(file.path);
      raw.execute('DROP TABLE IF EXISTS task_dependencies');
      raw.execute('PRAGMA user_version = 5');
      raw.dispose();

      final migrated = AppDatabase(NativeDatabase(file));
      addTearDown(migrated.close);
      final cols = await migrated
          .customSelect('PRAGMA table_info(task_dependencies)')
          .get();
      final columnNames = cols.map((r) => r.read<String>('name')).toSet();
      expect(
        columnNames,
        containsAll(['todo_id', 'depends_on_todo_id', 'created_at', 'updated_at']),
      );
      final indexes = await migrated
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final indexNames = indexes.map((r) => r.read<String>('name')).toSet();
      expect(
        indexNames,
        containsAll([
          'task_dependencies_todo_id_idx',
          'task_dependencies_depends_on_id_idx',
        ]),
      );
    });

    test('v4 数据库已存在 sort_order 时仍可幂等迁移到 v6', () async {
      final dir = await Directory.systemTemp.createTemp(
        'todo_time_square_migration_v4_partial_',
      );
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}${Platform.pathSeparator}test.db');

      final initial = AppDatabase(NativeDatabase(file));
      await initial.customSelect('SELECT 1').get();
      await initial.close();

      // 模拟线上历史库：user_version 仍为 4，但 todos.sort_order 已存在，
      // habits 缺少 linked_todo_id，部分 v5 索引已存在，且缺少 v6 表。
      final raw = sqlite.sqlite3.open(file.path);
      raw.execute('DROP TABLE IF EXISTS task_dependencies');
      raw.execute('DROP TABLE IF EXISTS sync_metadata_table');
      raw.execute('DROP INDEX IF EXISTS todos_updated_at_idx');
      raw.execute('DROP INDEX IF EXISTS habits_linked_todo_id_idx');
      raw.execute('ALTER TABLE habits DROP COLUMN linked_todo_id');
      raw.execute('PRAGMA user_version = 4');
      raw.dispose();

      final migrated = AppDatabase(NativeDatabase(file));
      addTearDown(migrated.close);
      final columns = await migrated
          .customSelect('PRAGMA table_info(todos)')
          .get();
      expect(
        columns.where((r) => r.read<String>('name') == 'sort_order').length,
        1,
      );
      final habitColumns = await migrated
          .customSelect('PRAGMA table_info(habits)')
          .get();
      expect(
        habitColumns
            .where((r) => r.read<String>('name') == 'linked_todo_id')
            .length,
        1,
      );
      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 6);
      final indexes = await migrated
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final indexNames = indexes.map((r) => r.read<String>('name')).toSet();
      expect(
        indexNames,
        containsAll([
          'todos_updated_at_idx',
          'habits_linked_todo_id_idx',
          'focus_records_start_time_idx',
          'task_dependencies_todo_id_idx',
        ]),
      );
      final dependencies = await migrated
          .customSelect('PRAGMA table_info(task_dependencies)')
          .get();
      expect(
        dependencies.map((r) => r.read<String>('name')),
        containsAll(['todo_id', 'depends_on_todo_id']),
      );
      final syncColumns = await migrated
          .customSelect('PRAGMA table_info(sync_metadata_table)')
          .get();
      expect(
        syncColumns.map((r) => r.read<String>('name')),
        containsAll(['entity_type', 'entity_id', 'sync_status']),
      );
      expect(
        await migrated.customSelect('SELECT COUNT(*) AS c FROM todos').getSingle(),
        isNotNull,
      );
    });
  });
}
