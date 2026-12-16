import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/focus_record_repository.dart';
import 'package:todo_time_square/models/repositories/statistics_repository.dart';

void main() {
  group('StatisticsRepository 聚合查询', () {
    late AppDatabase db;
    late FocusRecordRepository records;
    late StatisticsRepository stats;
    late DateTime now;
    late DateTime todayStart;

    Future<void> addRecord(
      String id,
      DateTime startTime,
      int durationSeconds, {
      double? efficiency,
      bool completed = false,
    }) async {
      await records.createRecord(FocusRecordModel(
        id: id,
        taskId: 'task-$id',
        taskTitle: 'Task $id',
        startTime: startTime,
        durationSeconds: durationSeconds,
        isCompleted: completed,
        interruptionCount: 0,
        efficiencyScore: efficiency,
        createdAt: startTime,
      ));
    }

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      records = FocusRecordRepository(db);
      stats = StatisticsRepository(db);
      now = DateTime.now();
      todayStart = DateTime(now.year, now.month, now.day);

      await addRecord('today-1', todayStart, 600, efficiency: 4.0, completed: true);
      await addRecord('today-2', todayStart.add(const Duration(minutes: 1)), 300);
      await addRecord(
        'yesterday',
        todayStart.subtract(const Duration(days: 1)).add(const Duration(hours: 12)),
        900,
        efficiency: 2.0,
        completed: true,
      );
      await addRecord(
        'old-10',
        todayStart.subtract(const Duration(days: 10)).add(const Duration(hours: 12)),
        1200,
      );
      await addRecord(
        'old-40',
        todayStart.subtract(const Duration(days: 40)).add(const Duration(hours: 12)),
        1800,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('overview aggregates all history in SQL and computes today/week windows', () async {
      final overview = await stats.getOverview();
      // 昨天属于本周，除非今天是周一；周一只有今天的 15 分钟
      final expectedWeekMinutes = now.weekday == DateTime.monday ? 15 : 30;
      expect(overview.totalFocusMinutes, 80);
      expect(overview.todayFocusMinutes, 15);
      expect(overview.thisWeekFocusMinutes, expectedWeekMinutes);
      expect(overview.todaySessions, 2);
      expect(overview.totalSessions, 5);
      expect(overview.avgEfficiency, closeTo(3.0, 0.0001));
      // 最后一条记录是今天 00:01 那条（Drift 秒级精度）
      final latest = todayStart.add(const Duration(minutes: 1));
      expect(
        overview.lastRecordTime!.millisecondsSinceEpoch ~/ 1000,
        latest.millisecondsSinceEpoch ~/ 1000,
      );
    });

    test('daily stats only loads requested recent days and groups correctly', () async {
      final daily = await stats.getDailyStats(days: 7);
      expect(daily, hasLength(2));
      expect(daily.first.date, todayStart);
      expect(daily.first.focusMinutes, 15);
      expect(daily.first.sessions, 2);
      expect(daily.first.completedSessions, 1);
      expect(daily.first.efficiency, 4.0);
      expect(daily.last.focusMinutes, 15);
      expect(daily.last.sessions, 1);

      final daily30 = await stats.getDailyStats(days: 30);
      expect(daily30, hasLength(3)); // 10 天前包含，40 天前不包含
    });

    test('weekly trend is derived from the last 7 days', () async {
      final trend = await stats.getWeeklyTrend();
      expect(trend.dailyData, hasLength(2));
      expect(trend.weekTotalMinutes, 30);
      expect(trend.bestDayMinutes, 15);
    });
  });
}
