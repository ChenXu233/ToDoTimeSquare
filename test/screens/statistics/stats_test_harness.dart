import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/entities/habit_log_model.dart';
import 'package:todo_time_square/models/entities/habit_model.dart';
import 'package:todo_time_square/models/repositories/focus_record_repository.dart';
import 'package:todo_time_square/models/repositories/habit_log_repository.dart';
import 'package:todo_time_square/models/repositories/habit_repository.dart';
import 'package:todo_time_square/models/repositories/statistics_repository.dart';
import 'package:todo_time_square/models/repositories/task_statistics_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/habit_provider.dart';
import 'package:todo_time_square/providers/statistics_provider.dart';
import 'package:todo_time_square/screens/statistics/statistics.dart';

class StatsTestFixture {
  late AppDatabase db;
  late StatisticsProvider stats;
  late HabitProvider habits;

  Future<void> init({bool withData = true}) async {
    db = AppDatabase(NativeDatabase.memory());
    final focusRepo = FocusRecordRepository(db);
    final todoRepo = TodoRepository(db);
    final habitRepo = HabitRepository(db);
    final habitLogRepo = HabitLogRepository(db);
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);

    if (withData) {
      final durations = [1500, 300, 600, 900, 1200, 600, 300];
      final dayOffsets = [0, 0, 1, 3, 9, 2, 4];
      for (var i = 0; i < durations.length; i++) {
        final taskId = 'task-$i';
        await todoRepo.createTask(
          TaskModel(
            id: taskId,
            title: 'Task $i',
            importance: i == 0 ? 3 : (i == 1 ? 2 : 1),
            isCompleted: i == 0,
            completedAt: i == 0 ? today : null,
            createdAt: todayStart.add(const Duration(hours: 1)),
            updatedAt: todayStart.add(const Duration(hours: 1)),
          ),
        );
        await focusRepo.createRecord(
          FocusRecordModel(
            id: 'focus-$i',
            taskId: taskId,
            taskTitle: 'Task $i',
            startTime: DateTime(
              todayStart.year,
              todayStart.month,
              todayStart.day - dayOffsets[i],
            ).add(const Duration(hours: 10, minutes: 5)),
            durationSeconds: durations[i],
            isCompleted: i.isEven,
            interruptionCount: 0,
            efficiencyScore: i.isEven ? 4.0 : null,
            createdAt: todayStart,
          ),
        );
      }
      await habitRepo.createHabit(
        HabitEntity(
          id: 'habit-1',
          name: 'Read',
          description: '20 pages',
          targetType: 0,
          targetValue: 1,
          color: '#4CAF50',
          icon: null,
          isActive: true,
          createdAt: today,
          archivedAt: null,
          linkedTodoId: null,
        ),
      );
      await habitRepo.createHabit(
        HabitEntity(
          id: 'habit-2',
          name: 'Walk',
          targetType: 0,
          targetValue: 1,
          color: '#FF9800',
          icon: null,
          isActive: true,
          createdAt: today,
          archivedAt: null,
          linkedTodoId: null,
        ),
      );
      await habitLogRepo.checkIn(
        HabitLogEntity(
          id: 'log-1',
          habitId: 'habit-2',
          date: today,
          completedValue: 1,
          createdAt: today,
        ),
      );
    }

    stats = StatisticsProvider(
      statisticsRepository: StatisticsRepository(db),
      taskStatisticsRepository: TaskStatisticsRepository(db),
      focusRecordRepository: focusRepo,
    );
    await stats.initialized;
    habits = HabitProvider(
      habitRepository: habitRepo,
      logRepository: habitLogRepo,
    );
    await habits.initialized;
  }

  Future<void> dispose() async {
    stats.dispose();
    habits.dispose();
    await db.close();
  }
}

/// 构建带真实内存数据库仓库的统计页测试环境。
Future<StatsTestFixture> pumpStatsScreen(
  WidgetTester tester, {
  Size size = const Size(1280, 900),
  String locale = 'en',
  bool withData = true,
}) async {
  final fixture = StatsTestFixture();
  await fixture.init(withData: withData);
  addTearDown(fixture.dispose);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StatisticsProvider>.value(value: fixture.stats),
        ChangeNotifierProvider<HabitProvider>.value(value: fixture.habits),
      ],
      child: MaterialApp(
        locale: Locale(locale),
        supportedLocales: APPi18n.supportedLocales,
        localizationsDelegates: APPi18n.localizationsDelegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2196F3)),
        ),
        home: const StatisticsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fixture;
}
