import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../database/schema/focus_records.dart';
import '../dtos/statistics_dto.dart';

part 'statistics_repository.g.dart';

// ========== 累加器类（避免重复创建对象） ==========

/// 每日统计累加器
class _DailyStatsAccumulator {
  DateTime date;
  int focusMinutes = 0;
  int sessions = 0;
  int completedSessions = 0;
  double totalEfficiency = 0;
  int efficiencyCount = 0;

  _DailyStatsAccumulator(this.date);
}

/// 统计仓储
/// 提供专注记录的聚合查询，为统计页面和云同步提供数据支持
@DriftAccessor(tables: [FocusRecords])
class StatisticsRepository extends DatabaseAccessor<AppDatabase>
    with _$StatisticsRepositoryMixin {
  StatisticsRepository(super.db);

  // ========== 概览统计 ==========

  /// 获取统计概览（单次查询优化版）
  Future<StatisticsOverviewDTO> getOverview() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final startOfWeek = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day,
    );
    final endOfWeek = startOfWeek.add(const Duration(days: 7));

    // SQL 聚合：只回传一行结果，不再把全部专注记录加载到 Dart 内存。
    final totalSecondsExp = focusRecords.durationSeconds.sum();
    final totalSessionsExp = focusRecords.id.count();
    final avgEfficiencyExp = focusRecords.efficiencyScore.avg();
    final lastRecordExp = focusRecords.startTime.max();
    final totalRow =
        await (selectOnly(focusRecords)..addColumns([
              totalSecondsExp,
              totalSessionsExp,
              avgEfficiencyExp,
              lastRecordExp,
            ]))
            .getSingle();

    final todaySecondsExp = focusRecords.durationSeconds.sum();
    final todaySessionsExp = focusRecords.id.count();
    final todayRow =
        await (selectOnly(focusRecords)
              ..addColumns([todaySecondsExp, todaySessionsExp])
              ..where(
                focusRecords.startTime.isBiggerOrEqualValue(today) &
                    focusRecords.startTime.isSmallerThanValue(tomorrow),
              ))
            .getSingle();

    final weekSecondsExp = focusRecords.durationSeconds.sum();
    final weekRow =
        await (selectOnly(focusRecords)
              ..addColumns([weekSecondsExp])
              ..where(
                focusRecords.startTime.isBiggerOrEqualValue(startOfWeek) &
                    focusRecords.startTime.isSmallerThanValue(endOfWeek),
              ))
            .getSingle();

    final totalSeconds = totalRow.read(totalSecondsExp) ?? 0;
    final todaySeconds = todayRow.read(todaySecondsExp) ?? 0;
    final weekSeconds = weekRow.read(weekSecondsExp) ?? 0;

    return StatisticsOverviewDTO(
      totalFocusMinutes: totalSeconds ~/ 60,
      todayFocusMinutes: todaySeconds ~/ 60,
      thisWeekFocusMinutes: weekSeconds ~/ 60,
      todaySessions: todayRow.read(todaySessionsExp) ?? 0,
      totalSessions: totalRow.read(totalSessionsExp) ?? 0,
      avgEfficiency: totalRow.read(avgEfficiencyExp),
      lastRecordTime: totalRow.read(lastRecordExp),
    );
  }

  // ========== 每日统计 ==========

  /// 获取最近 N 天每日统计（优化版：减少对象创建）
  Future<List<DailyStatisticsDTO>> getDailyStats({int days = 30}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // 连续日期：按自然日补零，保证图表日期与数值一一对应。
    final dates = List.generate(
      days,
      (i) => DateTime(today.year, today.month, today.day - (days - 1 - i)),
    );
    final startDate = dates.first;
    final endExclusive = DateTime(today.year, today.month, today.day + 1);
    final query = select(focusRecords)
      ..where(
        (r) =>
            r.startTime.isBiggerOrEqualValue(startDate) &
            r.startTime.isSmallerThanValue(endExclusive),
      )
      ..orderBy([
        (r) => OrderingTerm(expression: r.startTime, mode: OrderingMode.desc),
      ]);

    final rows = await query.get();

    // 按日期分组聚合（使用累加器避免重复创建对象）
    final statsMap = <DateTime, _DailyStatsAccumulator>{};
    for (final date in dates) {
      statsMap[date] = _DailyStatsAccumulator(date);
    }

    for (final row in rows) {
      final date = DateTime(
        row.startTime.year,
        row.startTime.month,
        row.startTime.day,
      );

      final accumulator = statsMap[date] ??= _DailyStatsAccumulator(date);
      accumulator.focusMinutes += row.durationSeconds ~/ 60;
      accumulator.sessions += 1;
      if (row.isCompleted) accumulator.completedSessions++;

      if (row.efficiencyScore != null) {
        accumulator.totalEfficiency += row.efficiencyScore!;
        accumulator.efficiencyCount++;
      }
    }

    return statsMap.values.map((acc) {
      return DailyStatisticsDTO(
        date: acc.date,
        focusMinutes: acc.focusMinutes,
        sessions: acc.sessions,
        completedSessions: acc.completedSessions,
        efficiency: acc.efficiencyCount > 0
            ? acc.totalEfficiency / acc.efficiencyCount
            : null,
      );
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  // ========== 周趋势统计 ==========

  /// 获取周趋势统计
  Future<WeeklyTrendDTO> getWeeklyTrend({int days = 7}) async {
    final dailyStats = await getDailyStats(days: days);

    final weekTotal = dailyStats.fold(0, (sum, d) => sum + d.focusMinutes);
    final avgDaily = dailyStats.isEmpty ? 0.0 : weekTotal / days;
    final bestDay = dailyStats.isEmpty
        ? 0
        : dailyStats.map((d) => d.focusMinutes).reduce((a, b) => a > b ? a : b);

    // 计算效率趋势
    final efficiencyWithData = dailyStats.where(
      (d) => d.efficiency != null && d.efficiency! > 0,
    );
    final efficiencyTrend = efficiencyWithData.isEmpty
        ? null
        : efficiencyWithData.map((d) => d.efficiency!).reduce((a, b) => a + b) /
              efficiencyWithData.length;

    return WeeklyTrendDTO(
      dailyData: dailyStats,
      weekTotalMinutes: weekTotal,
      avgDailyMinutes: avgDaily,
      efficiencyTrend: efficiencyTrend,
      bestDayMinutes: bestDay,
    );
  }

  // ========== 任务关联统计 ==========

  /// 获取按任务聚合的专注统计（优化版）
  Future<List<TaskFocusStatsDTO>> getTaskFocusStats({int limit = 20}) async {
    // 在 SQL 中按任务聚合全部历史记录，避免只统计最近 100 条导致总量失真。
    final totalSecondsExp = focusRecords.durationSeconds.sum();
    final sessionsExp = focusRecords.id.count();
    final lastStartExp = focusRecords.startTime.max();
    final aggregateQuery = selectOnly(focusRecords)
      ..addColumns([
        focusRecords.taskId,
        totalSecondsExp,
        sessionsExp,
        lastStartExp,
      ])
      ..where(focusRecords.taskId.isNotNull())
      ..groupBy([focusRecords.taskId])
      ..orderBy([
        OrderingTerm(expression: totalSecondsExp, mode: OrderingMode.desc),
        OrderingTerm(expression: sessionsExp, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    final rows = await aggregateQuery.get();
    if (rows.isEmpty) return [];

    // 取每个 Top 任务最近一次记录的标题；只查询命中的任务。
    final taskIds = rows
        .map((row) => row.read(focusRecords.taskId))
        .whereType<String>()
        .toList();
    final titleQuery = selectOnly(focusRecords)
      ..addColumns([focusRecords.taskId, focusRecords.taskTitle])
      ..where(focusRecords.taskId.isIn(taskIds))
      ..orderBy([
        OrderingTerm(
          expression: focusRecords.startTime,
          mode: OrderingMode.desc,
        ),
      ]);
    final titleRows = await titleQuery.get();
    final titles = <String, String?>{};
    for (final row in titleRows) {
      final id = row.read(focusRecords.taskId);
      if (id != null) {
        titles.putIfAbsent(id, () => row.read(focusRecords.taskTitle));
      }
    }

    final fallbackTime = DateTime.now();
    return rows.map((row) {
      final taskId = row.read(focusRecords.taskId)!;
      final totalSeconds = row.read(totalSecondsExp) ?? 0;
      return TaskFocusStatsDTO(
        taskId: taskId,
        taskTitle: titles[taskId] ?? '未知任务',
        totalMinutes: totalSeconds ~/ 60,
        sessions: row.read(sessionsExp) ?? 0,
        lastRecordTime: row.read(lastStartExp) ?? fallbackTime,
      );
    }).toList();
  }

  // ========== 辅助查询 ==========

  /// 获取总专注时长（分钟）
  Future<int> getTotalFocusMinutes() async {
    final totalSecondsExp = focusRecords.durationSeconds.sum();
    final row = await (selectOnly(
      focusRecords,
    )..addColumns([totalSecondsExp])).getSingle();
    return (row.read(totalSecondsExp) ?? 0) ~/ 60;
  }

  /// 获取总专注次数
  Future<int> getTotalSessions() async {
    final countExp = focusRecords.id.count();
    final row = await (selectOnly(
      focusRecords,
    )..addColumns([countExp])).getSingle();
    return row.read(countExp) ?? 0;
  }

  /// 获取指定日期范围的专注记录
  Future<List<FocusRecord>> getRecordsInRange(
    DateTime start,
    DateTime end,
  ) async {
    final query = select(focusRecords)
      ..where(
        (r) =>
            r.startTime.isBiggerOrEqualValue(start) &
            r.startTime.isSmallerThanValue(end),
      )
      ..orderBy([
        (r) => OrderingTerm(expression: r.startTime, mode: OrderingMode.desc),
      ]);
    return await query.get();
  }
}
