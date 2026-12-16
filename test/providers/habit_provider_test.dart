import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/habit_log_repository.dart';
import 'package:todo_time_square/models/repositories/habit_repository.dart';
import 'package:todo_time_square/providers/habit_provider.dart';

void main() {
  group('HabitProvider 统一领域逻辑', () {
    late AppDatabase db;
    late HabitProvider provider;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      provider = HabitProvider(
        habitRepository: HabitRepository(db),
        logRepository: HabitLogRepository(db),
      );
      await provider.initialized;
    });

    tearDown(() async {
      provider.dispose();
      await db.close();
    });

    test('create, check in, stats update and uncheck keep a single cache consistent', () async {
      final habitId = await provider.createHabit(name: 'Read', color: '#123456');
      expect(provider.totalActiveHabits, 1);
      expect(provider.checkedInTodayCount, 0);
      expect(provider.isHabitCheckedInToday(habitId), isFalse);
      expect(provider.getHabitStreak(habitId), 0);
      expect(provider.habitsNotCheckedInToday.map((h) => h.id), [habitId]);

      await provider.checkInHabit(habitId);
      expect(provider.checkedInTodayCount, 1);
      expect(provider.isHabitCheckedInToday(habitId), isTrue);
      expect(provider.getHabitStreak(habitId), 1);
      expect(provider.getHabitTotalCheckIns(habitId), 1);
      expect(provider.habitsNotCheckedInToday, isEmpty);

      await provider.uncheckHabit(habitId);
      expect(provider.checkedInTodayCount, 0);
      expect(provider.isHabitCheckedInToday(habitId), isFalse);
      expect(provider.getHabitTotalCheckIns(habitId), 0);

      // 未打卡时取消是安全 no-op
      await provider.uncheckHabit(habitId);
      expect(provider.totalActiveHabits, 1);
    });

    test('linked todo lookup and addHabit participate in the same state', () async {
      final habitId = await provider.addHabit(
        name: 'Exercise',
        linkedTodoId: 'todo-1',
      );
      expect(provider.totalActiveHabits, 1);
      expect(provider.getLinkedTodoId(habitId), 'todo-1');
      expect(provider.getHabitByLinkedTodoId('todo-1')?.id, habitId);
      expect(provider.getHabitInfoByTodoId('todo-1'), (true, 0));
      expect(provider.getHabitInfoByTodoId('missing'), (false, null));
    });

    test('update, archive and delete reload active habits', () async {
      final habitId = await provider.createHabit(name: 'Meditate');
      final habit = provider.habits.single;
      await provider.updateHabit(habit.copyWith(name: 'Meditate 10m'));
      expect(provider.habits.single.name, 'Meditate 10m');

      await provider.archiveHabit(habitId);
      expect(provider.totalActiveHabits, 0);

      final secondId = await provider.createHabit(name: 'Walk');
      await provider.checkInHabit(secondId);
      await provider.deleteHabit(secondId);
      expect(provider.totalActiveHabits, 0);
      expect(provider.checkedInTodayCount, 0);
    });
  });
}
