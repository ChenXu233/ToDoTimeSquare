import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/providers/pomodoro_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PomodoroProvider prompt modes', () {
    test('defaults to system notification and persists forced-stop mode', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(provider.promptMode, PomodoroPromptMode.systemNotification);
      expect(provider.forcedStopPromptPending, isFalse);

      await provider.updateSettings(promptMode: PomodoroPromptMode.forceStop);
      expect(provider.promptMode, PomodoroPromptMode.forceStop);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('pomodoro_prompt_mode'), PomodoroPromptMode.forceStop.index);
      provider.dispose();

      final restored = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(restored.promptMode, PomodoroPromptMode.forceStop);
      restored.dispose();
    });

    test('completion in forced-stop mode waits for acknowledgement', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await provider.updateSettings(
        focus: 1,
        promptMode: PomodoroPromptMode.forceStop,
      );
      provider.resetTimer();
      provider.startTimer();
      await Future<void>.delayed(const Duration(milliseconds: 1300));

      expect(provider.isRunning, isFalse);
      expect(provider.forcedStopPromptPending, isTrue);
      expect(provider.isRinging, isTrue);
      expect(provider.status, PomodoroStatus.focus);

      await provider.acknowledgeForcedStopPrompt();
      expect(provider.forcedStopPromptPending, isFalse);
      expect(provider.isRinging, isFalse);
      expect(provider.status, PomodoroStatus.shortBreak);
      provider.dispose();
    });

    test('system notification mode does not show forced-stop prompt', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await provider.updateSettings(
        focus: 1,
        promptMode: PomodoroPromptMode.systemNotification,
      );
      provider.resetTimer();
      provider.startTimer();
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(provider.forcedStopPromptPending, isFalse);
      expect(provider.isRinging, isTrue);
      expect(provider.isRunning, isFalse);
      provider.dispose();
    });

    test('reset and task change clear a pending forced prompt; ack is idempotent', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await provider.acknowledgeForcedStopPrompt();
      expect(provider.forcedStopPromptPending, isFalse);
      final changed = provider.setTask(id: 'task-1', title: 'Task 1');
      expect(changed, isTrue);
      expect(provider.currentTaskTitle, 'Task 1');
      provider.resetTimer(clearTask: true);
      expect(provider.currentTaskId, isNull);
      provider.dispose();
    });
  });
}
