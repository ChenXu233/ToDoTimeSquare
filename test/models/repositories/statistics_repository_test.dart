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
      String taskId = '',
      String? taskTitle,
    }) async {
      await records.createRecord(
        FocusRecordModel(
          id: id,
          taskId: taskId.isEmpty ? 'task-$id' : taskId,
          taskTitle: taskTitle ?? 'Task $id',
          startTime: startTime,
          durationSeconds: durationSeconds,
          isCompleted: completed,
          interruptionCount: 0,
          efficiencyScore: efficiency,
          createdAt: startTime,
        ),
      );
    }

    DateTime dayOffset(int offset) =>
        DateTime(todayStart.year, todayStart.month, todayStart.day - offset);

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      records = FocusRecordRepository(db);
      stats = StatisticsRepository(db);
      now = DateTime.now();
      todayStart = DateTime(now.year, now.month, now.day);

      await addRecord(
        'today-1',
        todayStart,
        600,
        efficiency: 4.0,
        completed: true,
      );
      await addRecord(
        'today-2',
        todayStart.add(const Duration(minutes: 1)),
        300,
      );
      await addRecord(
        'yesterday',
        todayStart
            .subtract(const Duration(days: 1))
            .add(const Duration(hours: 12)),
        900,
        efficiency: 2.0,
        completed: true,
      );
      await addRecord(
        'old-10',
        todayStart
            .subtract(const Duration(days: 10))
            .add(const Duration(hours: 12)),
        1200,
      );
      await addRecord(
        'old-40',
        todayStart
            .subtract(const Duration(days: 40))
            .add(const Duration(hours: 12)),
        1800,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'overview aggregates all history in SQL and computes today/week windows',
      () async {
        final overview = await stats.getOverview();
        final expectedWeekMinutes = now.weekday == DateTime.monday ? 15 : 30;
        expect(overview.totalFocusMinutes, 80);
        expect(overview.todayFocusMinutes, 15);
        expect(overview.thisWeekFocusMinutes, expectedWeekMinutes);
        expect(overview.todaySessions, 2);
        expect(overview.totalSessions, 5);
        expect(overview.avgEfficiency, closeTo(3.0, 0.0001));
        final latest = todayStart.add(const Duration(minutes: 1));
        expect(
          overview.lastRecordTime!.millisecondsSinceEpoch ~/ 1000,
          latest.millisecondsSinceEpoch ~/ 1000,
        );
      },
    );

    test(
      'daily stats zero-fills every calendar day in range and excludes older records',
      () async {
        final daily = await stats.getDailyStats(days: 7);
        expect(daily, hasLength(7));
        expect(daily.first.date, dayOffset(0));
        expect(daily.first.focusMinutes, 15);
        expect(daily.first.sessions, 2);
        expect(daily.first.completedSessions, 1);
        expect(daily.first.efficiency, 4.0);

        expect(daily[1].date, dayOffset(1));
        expect(daily[1].focusMinutes, 15);
        expect(daily[1].sessions, 1);
        expect(daily[1].efficiency, 2.0);

        // 没有记录的日子补零且保持日期连续
        for (var i = 2; i < 7; i++) {
          expect(daily[i].date, dayOffset(i));
          expect(daily[i].focusMinutes, 0);
          expect(daily[i].sessions, 0);
        }

        final daily30 = await stats.getDailyStats(days: 30);
        expect(daily30, hasLength(30));
        final tenDaysAgo = daily30.firstWhere((d) => d.date == dayOffset(10));
        expect(tenDaysAgo.focusMinutes, 20);
        expect(daily30.any((d) => d.focusMinutes == 30), isFalse); // 40 天前不在范围内
      },
    );

    test(
      'weekly trend derives total/average/best from zero-filled days',
      () async {
        final trend = await stats.getWeeklyTrend();
        expect(trend.dailyData, hasLength(7));
        expect(trend.weekTotalMinutes, 30);
        expect(trend.avgDailyMinutes, closeTo(30 / 7, 0.0001));
        expect(trend.bestDayMinutes, 15);
        expect(trend.efficiencyTrend, closeTo(3.0, 0.0001));

        final monthTrend = await stats.getWeeklyTrend(days: 30);
        expect(monthTrend.dailyData, hasLength(30));
        expect(monthTrend.weekTotalMinutes, 50);
      },
    );

    test(
      'task focus stats group all history in SQL instead of only latest 100 rows',
      () async {
        final bulkStart = todayStart.add(const Duration(hours: 1));
        for (var i = 0; i < 105; i++) {
          await addRecord(
            'bulk-$i',
            bulkStart.add(Duration(minutes: i)),
            60,
            taskId: 'bulk',
            taskTitle: i == 104 ? 'Bulk latest' : 'Bulk old',
          );
        }
        await addRecord(
          'other-1',
          bulkStart,
          600,
          taskId: 'other',
          taskTitle: 'Other task',
        );

        final ranking = await stats.getTaskFocusStats(limit: 20);
        final bulk = ranking.firstWhere((r) => r.taskId == 'bulk');
        final other = ranking.firstWhere((r) => r.taskId == 'other');
        expect(bulk.sessions, 105);
        expect(bulk.totalMinutes, 105);
        expect(bulk.taskTitle, 'Bulk latest');
        expect(other.sessions, 1);
        expect(other.totalMinutes, 10);
        expect(ranking.first.taskId, 'bulk');

        final limited = await stats.getTaskFocusStats(limit: 1);
        expect(limited, hasLength(1));
        expect(limited.single.taskId, 'bulk');
      },
    );

    test('total helpers use aggregate queries', () async {
      expect(await stats.getTotalSessions(), 5);
      expect(await stats.getTotalFocusMinutes(), 80);
    });
  });
}
