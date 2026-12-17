import 'package:material_ui/material_ui.dart';
import '../models/database/database_initializer.dart';
import '../models/repositories/statistics_repository.dart';
import '../models/repositories/task_statistics_repository.dart';
import '../models/repositories/focus_record_repository.dart';
import '../models/dtos/statistics_dto.dart';

/// 专注趋势的时间范围
enum StatisticsRange {
  week(7),
  month(30);

  const StatisticsRange(this.days);
  final int days;
}

/// 统计页面 Provider
/// 只负责专注记录与任务统计；习惯数据统一由 HabitProvider 提供，避免双份缓存/重复 CRUD。
class StatisticsProvider extends ChangeNotifier {
  StatisticsOverviewDTO? _overview;
  List<DailyStatisticsDTO> _dailyStats = [];
  WeeklyTrendDTO? _weeklyTrend;
  TaskCompletionStatsDTO? _taskStats;
  List<TaskFocusStatsDTO> _taskFocusList = [];
  List<TaskCompletionTrendDTO> _completionTrend = [];
  StatisticsRange _range = StatisticsRange.week;

  bool _isLoading = true;
  String? _error;
  bool _isDisposed = false;

  // Getters
  StatisticsOverviewDTO? get overview => _overview;
  List<DailyStatisticsDTO> get dailyStats => _dailyStats;
  WeeklyTrendDTO? get weeklyTrend => _weeklyTrend;
  TaskCompletionStatsDTO? get taskStats => _taskStats;
  List<TaskFocusStatsDTO> get taskFocusList => _taskFocusList;
  List<TaskCompletionTrendDTO> get completionTrend => _completionTrend;
  StatisticsRange get range => _range;
  int get rangeDays => _range.days;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // 向后兼容：records 列表
  List<FocusRecordModel> _records = [];
  List<FocusRecordModel> get records => _records;
  List<FocusRecordModel> get recentRecords => _records.take(20).toList();

  late final StatisticsRepository _statsRepository;
  late final TaskStatisticsRepository _taskStatsRepository;
  late final FocusRecordRepository _focusRecordRepository;
  late final Future<void> _initialization;

  /// 可注入仓库方便测试；不传的仓库使用全局数据库。
  StatisticsProvider({
    StatisticsRepository? statisticsRepository,
    TaskStatisticsRepository? taskStatisticsRepository,
    FocusRecordRepository? focusRecordRepository,
  }) {
    final needsDatabase =
        statisticsRepository == null ||
        taskStatisticsRepository == null ||
        focusRecordRepository == null;
    final db = needsDatabase ? DatabaseInitializer().database : null;
    _statsRepository = statisticsRepository ?? StatisticsRepository(db!);
    _taskStatsRepository =
        taskStatisticsRepository ?? TaskStatisticsRepository(db!);
    _focusRecordRepository =
        focusRecordRepository ?? FocusRecordRepository(db!);
    _initialization = loadAllData();
  }

  /// 首次加载完成（测试可等待）。
  Future<void> get initialized => _initialization;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _notifySafely() {
    if (!_isDisposed) notifyListeners();
  }

  /// 加载所有统计数据
  Future<void> loadAllData() async {
    _isLoading = true;
    _error = null;
    _notifySafely();

    try {
      await Future.wait([
        loadOverview(notify: false),
        loadDailyStats(days: rangeDays, notify: false),
        loadWeeklyTrend(days: rangeDays, notify: false),
        loadTaskStats(notify: false),
        loadTaskFocusList(notify: false),
        loadCompletionTrend(days: rangeDays, notify: false),
        loadRecords(notify: false),
      ]);
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  /// 切换专注趋势范围（7 天 / 30 天），只重载趋势相关数据。
  Future<void> setRange(StatisticsRange range) async {
    if (_range == range || _isLoading) return;
    _range = range;
    _isLoading = true;
    _error = null;
    _notifySafely();
    try {
      await Future.wait([
        loadDailyStats(days: rangeDays, notify: false),
        loadWeeklyTrend(days: rangeDays, notify: false),
        loadCompletionTrend(days: rangeDays, notify: false),
      ]);
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      _notifySafely();
    }
  }

  // ========== 数据加载方法（统一通知控制） ==========

  /// 加载统计概览
  Future<void> loadOverview({bool notify = true}) async {
    _overview = await _statsRepository.getOverview();
    if (notify) _notifySafely();
  }

  /// 加载每日统计
  Future<void> loadDailyStats({int? days, bool notify = true}) async {
    _dailyStats = await _statsRepository.getDailyStats(days: days ?? rangeDays);
    if (notify) _notifySafely();
  }

  /// 加载趋势统计
  Future<void> loadWeeklyTrend({int? days, bool notify = true}) async {
    _weeklyTrend = await _statsRepository.getWeeklyTrend(
      days: days ?? rangeDays,
    );
    if (notify) _notifySafely();
  }

  /// 加载任务统计
  Future<void> loadTaskStats({bool notify = true}) async {
    _taskStats = await _taskStatsRepository.getTaskCompletionStats();
    if (notify) _notifySafely();
  }

  /// 加载任务专注排行
  Future<void> loadTaskFocusList({int limit = 20, bool notify = true}) async {
    _taskFocusList = await _statsRepository.getTaskFocusStats(limit: limit);
    if (notify) _notifySafely();
  }

  /// 加载完成趋势
  Future<void> loadCompletionTrend({int? days, bool notify = true}) async {
    _completionTrend = await _taskStatsRepository.getCompletionTrend(
      days: days ?? rangeDays,
    );
    if (notify) _notifySafely();
  }

  /// 加载记录列表（向后兼容）
  Future<void> loadRecords({bool notify = true}) async {
    _records = await _focusRecordRepository.getRecentRecords(200);
    _records.sort((a, b) => b.startTime.compareTo(a.startTime));
    if (notify) _notifySafely();
  }

  // ========== 向后兼容方法 ==========

  /// 添加专注记录（向后兼容方法）
  Future<void> addRecord(FocusRecordModel record) async {
    _records.insert(0, record);
    _notifySafely();
    await _focusRecordRepository.createRecord(record);
  }

  // ========== 计算属性 ==========

  /// 获取今日专注时长（分钟）
  int get todayFocusMinutes => _overview?.todayFocusMinutes ?? 0;

  /// 获取累计专注时长（分钟）
  int get totalFocusMinutes => _overview?.totalFocusMinutes ?? 0;

  /// 获取本周专注时长（分钟）
  int get thisWeekFocusMinutes => _overview?.thisWeekFocusMinutes ?? 0;

  /// 获取今日专注次数
  int get todaySessions => _overview?.todaySessions ?? 0;

  /// 获取累计专注次数
  int get totalSessions => _overview?.totalSessions ?? 0;

  /// 获取平均效率（无评分时为 null）
  double? get avgEfficiency => _overview?.avgEfficiency;

  /// 获取任务完成率
  double get taskCompletionRate => _taskStats?.completionRate ?? 0.0;

  /// 获取任务完成率百分比
  String get taskCompletionRatePercent =>
      '${(taskCompletionRate * 100).toStringAsFixed(1)}%';

  /// 获取最高重要性任务数
  int get highImportanceTaskCount => _taskStats?.byImportance[3] ?? 0;

  /// 获取最近范围的数据用于图表（兼容旧接口）
  List<DailyStatisticsDTO> get last7DaysData {
    if (_dailyStats.length >= 7) {
      return _dailyStats.sublist(0, 7);
    }
    return _dailyStats;
  }
}
