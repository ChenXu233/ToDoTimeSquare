import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../models/database/database_initializer.dart';
import '../models/repositories/habit_repository.dart';
import '../models/repositories/habit_log_repository.dart';
import '../models/entities/habit_model.dart';
import '../models/entities/habit_log_model.dart';

/// 习惯领域唯一的状态与操作入口。
/// 打卡、CRUD、连续天数与今日完成情况都在这里维护，统计页只消费这里的只读数据。
class HabitProvider extends ChangeNotifier {
  List<HabitEntity> _habits = [];
  List<HabitEntity> _todayCheckedInHabits = [];
  Map<String, int> _habitStreaks = {};
  Map<String, int> _habitTotalCheckIns = {};

  late final HabitRepository _habitRepository;
  late final HabitLogRepository _logRepository;
  late final Future<void> _initialization;
  bool _isDisposed = false;

  List<HabitEntity> get habits => _habits;
  List<HabitEntity> get todayCheckedInHabits => _todayCheckedInHabits;
  List<HabitEntity> get habitsNotCheckedInToday => _habits
      .where((h) => !_todayCheckedInHabits.any((c) => c.id == h.id))
      .toList();
  int get checkedInTodayCount => _todayCheckedInHabits.length;
  int get totalActiveHabits => _habits.length;

  /// 可注入仓库方便测试；不传时使用全局数据库。
  HabitProvider({
    HabitRepository? habitRepository,
    HabitLogRepository? logRepository,
  }) {
    final db = (habitRepository == null || logRepository == null)
        ? DatabaseInitializer().database
        : null;
    _habitRepository = habitRepository ?? HabitRepository(db!);
    _logRepository = logRepository ?? HabitLogRepository(db!);
    _initialization = _loadHabits();
  }

  /// 首次加载完成（测试与启动流程可等待）。
  Future<void> get initialized => _initialization;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _notifySafely() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _loadHabits() async {
    final habits = await _habitRepository.getActiveHabits();
    // 一次查询取回所有习惯的打卡记录，在内存中聚合，避免 3N 次数据库查询。
    final logs = await _logRepository.getLogsByHabitIds(
      habits.map((h) => h.id),
    );
    final logsByHabit = <String, List<HabitLogEntity>>{};
    for (final log in logs) {
      logsByHabit.putIfAbsent(log.habitId, () => []).add(log);
    }
    final streaks = <String, int>{};
    final totals = <String, int>{};
    final checkedIn = <HabitEntity>[];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final habit in habits) {
      final habitLogs = logsByHabit[habit.id] ?? const <HabitLogEntity>[];
      streaks[habit.id] = HabitLogRepository.calculateStreakDays(
        habitLogs.map((l) => l.date),
        now,
      );
      totals[habit.id] = habitLogs.length;
      final isCheckedInToday = habitLogs.any(
        (l) =>
            l.date.year == today.year &&
            l.date.month == today.month &&
            l.date.day == today.day,
      );
      if (isCheckedInToday) checkedIn.add(habit);
    }
    _habits = habits;
    _habitStreaks = streaks;
    _habitTotalCheckIns = totals;
    _todayCheckedInHabits = checkedIn;
    _notifySafely();
  }

  /// 重新加载（同步后刷新内存数据）。
  Future<void> reload() => _loadHabits();

  /// 添加习惯
  Future<String> addHabit({
    required String name,
    String? description,
    String? color,
    String? linkedTodoId,
  }) {
    return createHabit(
      name: name,
      description: description,
      color: color,
      linkedTodoId: linkedTodoId,
    );
  }

  /// 创建习惯（支持目标类型/关联任务等完整字段）。
  Future<String> createHabit({
    required String name,
    String? description,
    int targetType = 0,
    int targetValue = 1,
    String? color,
    String? icon,
    String? linkedTodoId,
  }) async {
    final now = DateTime.now();
    final habit = HabitEntity(
      id: const Uuid().v4(),
      name: name,
      description: description,
      targetType: targetType,
      targetValue: targetValue,
      color: color ?? '#4CAF50',
      icon: icon,
      isActive: true,
      createdAt: now,
      archivedAt: null,
      linkedTodoId: linkedTodoId,
    );
    await _habitRepository.createHabit(habit);
    await _loadHabits();
    return habit.id;
  }

  /// 更新习惯
  Future<void> updateHabit(HabitEntity habit) async {
    await _habitRepository.updateHabit(habit);
    await _loadHabits();
  }

  /// 删除习惯及其打卡记录
  Future<void> deleteHabit(String habitId) async {
    await _logRepository.deleteLogsByHabitId(habitId);
    await _habitRepository.deleteHabit(habitId);
    await _loadHabits();
  }

  /// 归档习惯
  Future<void> archiveHabit(String habitId) async {
    await _habitRepository.archiveHabit(habitId);
    await _loadHabits();
  }

  /// 打卡
  Future<void> checkInHabit(String habitId) async {
    final now = DateTime.now();
    final log = HabitLogEntity(
      id: const Uuid().v4(),
      habitId: habitId,
      date: now,
      completedValue: 1,
      notes: null,
      createdAt: now,
    );
    await _logRepository.checkIn(log);
    await _loadHabits();
  }

  /// 取消今日打卡（今日未打卡时安全返回）
  Future<void> uncheckHabit(String habitId) async {
    final logs = await _logRepository.getLogsByHabitId(habitId);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final index = logs.indexWhere(
      (l) =>
          l.date.year == today.year &&
          l.date.month == today.month &&
          l.date.day == today.day,
    );
    if (index == -1) return;
    await _logRepository.deleteLog(logs[index].id);
    await _loadHabits();
  }

  /// 获取当前周期未完成的习惯
  Future<List<HabitEntity>> getActiveHabitsForCurrentPeriod() async {
    final result = <HabitEntity>[];
    for (final habit in _habits) {
      if (habit.targetType == 0) {
        if (!await _isCheckedInToday(habit.id)) {
          result.add(habit);
        }
      } else {
        if (!await _isCheckedInThisWeek(habit.id)) {
          result.add(habit);
        }
      }
    }
    return result;
  }

  Future<bool> _isCheckedInToday(String habitId) async {
    return await _logRepository.isCheckedIn(habitId, DateTime.now());
  }

  Future<bool> _isCheckedInThisWeek(String habitId) async {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final startOfWeek = DateTime(weekStart.year, weekStart.month, weekStart.day);
    for (var i = 0; i < 7; i++) {
      final day = startOfWeek.add(Duration(days: i));
      if (await _logRepository.isCheckedIn(habitId, day)) {
        return true;
      }
    }
    return false;
  }

  /// 获取习惯的关联任务ID
  String? getLinkedTodoId(String habitId) {
    for (final habit in _habits) {
      if (habit.id == habitId) return habit.linkedTodoId;
    }
    return null;
  }

  /// 获取习惯信息通过关联的任务ID
  HabitEntity? getHabitByLinkedTodoId(String linkedTodoId) {
    for (final habit in _habits) {
      if (habit.linkedTodoId == linkedTodoId) return habit;
    }
    return null;
  }

  /// 获取任务关联的习惯信息 (isHabit, habitTargetType)
  (bool isHabit, int? habitTargetType) getHabitInfoByTodoId(String todoId) {
    final habit = getHabitByLinkedTodoId(todoId);
    return habit != null ? (true, habit.targetType) : (false, null);
  }

  int getHabitStreak(String habitId) => _habitStreaks[habitId] ?? 0;
  int getHabitTotalCheckIns(String habitId) => _habitTotalCheckIns[habitId] ?? 0;
  bool isHabitCheckedInToday(String habitId) =>
      _todayCheckedInHabits.any((h) => h.id == habitId);
}
