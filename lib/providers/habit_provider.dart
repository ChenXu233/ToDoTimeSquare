import 'package:flutter/material.dart';
import '../models/database/database_initializer.dart';
import '../models/repositories/habit_repository.dart';
import '../models/repositories/habit_log_repository.dart';
import '../models/entities/habit_model.dart';
import '../models/entities/habit_log_model.dart';

class HabitProvider extends ChangeNotifier {
  List<HabitEntity> _habits = [];
  late final HabitRepository _habitRepository;
  late final HabitLogRepository _logRepository;

  List<HabitEntity> get habits => _habits;

  HabitProvider() {
    _initialize();
  }

  Future<void> _initialize() async {
    final db = DatabaseInitializer().database;
    _habitRepository = HabitRepository(db);
    _logRepository = HabitLogRepository(db);
    await _loadHabits();
  }

  Future<void> _loadHabits() async {
    _habits = await _habitRepository.getActiveHabits();
    notifyListeners();
  }

  /// 添加习惯
  Future<String> addHabit({
    required String name,
    String? description,
    String? color,
  }) async {
    final now = DateTime.now();
    final habit = HabitEntity(
      id: now.millisecondsSinceEpoch.toString(),
      name: name,
      description: description,
      targetType: 0, // 默认每日
      targetValue: 1,
      color: color,
      icon: null,
      isActive: true,
      createdAt: now,
      archivedAt: null,
      linkedTodoId: null,
    );

    await _habitRepository.createHabit(habit);
    await _loadHabits();
    return habit.id;
  }

  /// 获取当前周期未完成的习惯
  Future<List<HabitEntity>> getActiveHabitsForCurrentPeriod() async {
    final result = <HabitEntity>[];
    for (final habit in _habits) {
      if (habit.targetType == 0) {
        // 每日习惯 - 检查今天是否已打卡
        if (!await _isCheckedInToday(habit.id)) {
          result.add(habit);
        }
      } else {
        // 每周习惯 - 检查本周是否已打卡
        if (!await _isCheckedInThisWeek(habit.id)) {
          result.add(habit);
        }
      }
    }
    return result;
  }

  Future<bool> _isCheckedInToday(String habitId) async {
    final today = DateTime.now();
    return await _logRepository.isCheckedIn(habitId, today);
  }

  Future<bool> _isCheckedInThisWeek(String habitId) async {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final startOfWeek = DateTime(weekStart.year, weekStart.month, weekStart.day);

    // 检查本周任何一天是否已打卡
    for (var i = 0; i < 7; i++) {
      final day = startOfWeek.add(Duration(days: i));
      if (await _logRepository.isCheckedIn(habitId, day)) {
        return true;
      }
    }
    return false;
  }

  /// 打卡习惯并重置关联任务
  Future<void> checkInHabit(String habitId) async {
    final now = DateTime.now();

    // 1. 记录打卡日志
    final log = HabitLogEntity(
      id: now.millisecondsSinceEpoch.toString(),
      habitId: habitId,
      date: now,
      completedValue: 1,
      notes: null,
      createdAt: now,
    );
    await _logRepository.checkIn(log);

    // 2. 如果有关联的任务，重置它
    notifyListeners();
  }

  /// 获取习惯的关联任务ID
  String? getLinkedTodoId(String habitId) {
    try {
      final habit = _habits.firstWhere((h) => h.id == habitId);
      return habit.linkedTodoId;
    } catch (_) {
      return null;
    }
  }

  /// 获取习惯信息通过关联的任务ID
  HabitEntity? getHabitByLinkedTodoId(String linkedTodoId) {
    try {
      return _habits.firstWhere((h) => h.linkedTodoId == linkedTodoId);
    } catch (_) {
      return null;
    }
  }

  /// 获取任务关联的习惯信息 (isHabit, habitTargetType)
  (bool isHabit, int? habitTargetType) getHabitInfoByTodoId(String todoId) {
    try {
      final habit = _habits.firstWhere((h) => h.linkedTodoId == todoId);
      return (true, habit.targetType);
    } catch (_) {
      return (false, null);
    }
  }
}
