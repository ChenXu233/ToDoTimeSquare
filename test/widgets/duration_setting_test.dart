import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/providers/pomodoro_provider.dart';
import 'package:todo_time_square/screens/settings/components/duration_setting.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PomodoroProvider.updateSettings 时长设置', () {
    test('修改专注/休息时长立即通知、同步未运行剩余时间并落盘', () async {
      SharedPreferences.setMockInitialValues({
        'focusDuration': 25 * 60,
        'shortBreakDuration': 5 * 60,
      });
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      var notifications = 0;
      provider.addListener(() => notifications++);

      final pending = provider.updateSettings(
        focus: 40 * 60,
        shortBreak: 12 * 60,
      );
      // 同步内存更新与同步通知，不等待磁盘写入。
      expect(provider.focusDuration, 40 * 60);
      expect(provider.remainingSeconds, 40 * 60);
      expect(notifications, 1);
      await pending;

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('focusDuration'), 40 * 60);
      expect(prefs.getInt('shortBreakDuration'), 12 * 60);

      provider.setStatus(PomodoroStatus.shortBreak);
      await provider.updateSettings(shortBreak: 8 * 60);
      expect(provider.remainingSeconds, 8 * 60);
      provider.dispose();
    });

    test('计时运行中调整时长不重置当前倒计时', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      provider.startTimer();
      final before = provider.remainingSeconds;
      await provider.updateSettings(focus: 50 * 60);
      expect(provider.isRunning, isTrue);
      expect(provider.focusDuration, 50 * 60);
      expect(provider.remainingSeconds, inInclusiveRange(before - 2, before));
      provider.dispose();
    });
  });

  group('DurationSetting 滑块端到端拖动', () {
    testWidgets('拖动滑块会更新 Provider、滑块位置、剩余时间并持久化', (tester) async {
      tester.view.physicalSize = const Size(800, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'focusDuration': 25 * 60,
        'shortBreakDuration': 5 * 60,
      });
      final provider = PomodoroProvider(enablePlatformEffects: false);
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<PomodoroProvider>.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: APPi18n.supportedLocales,
            localizationsDelegates: APPi18n.localizationsDelegates,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 560,
                  child: Consumer<PomodoroProvider>(
                    builder: (context, p, _) => DurationSetting(
                      title: '专注时间',
                      value: p.focusDuration ~/ 60,
                      onChanged: (v) => p.updateSettings(focus: v * 60),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(tester.widget<Slider>(find.byType(Slider)).value, 25);
      await tester.drag(find.byType(Slider), const Offset(120, 0));
      await tester.pumpAndSettle();

      expect(provider.focusDuration, greaterThan(25 * 60));
      expect(provider.remainingSeconds, provider.focusDuration);
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        provider.focusDuration ~/ 60,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('focusDuration'), provider.focusDuration);
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄屏下自动折行且不溢出，非预设值显示在下拉框', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: APPi18n.supportedLocales,
          localizationsDelegates: APPi18n.localizationsDelegates,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: DurationSetting(
                title: '专注时间',
                value: 37,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('37'), findsWidgets);
      expect(find.byType(Slider), findsOneWidget);
    });
  });
}
