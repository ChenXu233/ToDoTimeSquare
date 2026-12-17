import 'package:drift/drift.dart';

/// 专注记录表定义
@TableIndex(name: 'focus_records_task_id_idx', columns: {#taskId})
@TableIndex(name: 'focus_records_start_time_idx', columns: {#startTime})
@TableIndex(name: 'focus_records_created_at_idx', columns: {#createdAt})
class FocusRecords extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().nullable()();
  TextColumn get taskTitle => text().nullable()();
  DateTimeColumn get startTime => dateTime()();
  IntColumn get durationSeconds => integer()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get interruptionCount => integer().withDefault(const Constant(0))();
  RealColumn get efficiencyScore => real().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
