import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/providers/pomodoro_provider.dart';
import 'package:todo_time_square/services/focus_floating_protocol.dart';
import 'package:todo_time_square/services/focus_floating_window_service.dart';
import 'package:todo_time_square/widgets/focus_floating_card.dart';
import 'package:todo_time_square/widgets/focus_floating_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FocusFloatingData', () {
    test('derives unbound state, duration, progress and map roundtrip', () {
      const empty = FocusFloatingData(
        isRunning: false,
        isBreak: false,
        isRinging: false,
        remainingSeconds: 120,
        totalSeconds: 300,
      );
      expect(empty.hasBoundTask, isFalse);
      expect(empty.progress, closeTo(0.6, 1e-9));

      const bound = FocusFloatingData(
        isRunning: true,
        isBreak: false,
        isRinging: false,
        remainingSeconds: 90,
        totalSeconds: 300,
        taskTitle: '写周报',
        languageCode: 'zh',
        isDark: true,
      );
      final copy = FocusFloatingData.fromMap(bound.toMap());
      expect(copy.hasBoundTask, isTrue);
      expect(copy.taskTitle, '写周报');
      expect(copy.isRunning, isTrue);
      expect(copy.remainingSeconds, 90);
      expect(copy.languageCode, 'zh');
      expect(copy.isDark, isTrue);

      final fallback = FocusFloatingData.fromMap({
        'remainingSeconds': '42',
        'totalSeconds': 60,
        'taskTitle': '   ',
        'isRinging': true,
      });
      expect(fallback.remainingSeconds, 42);
      expect(fallback.hasBoundTask, isFalse);
      expect(fallback.isRinging, isTrue);
      expect(fallback.progress, closeTo(0.3, 1e-9));
    });

    test('fromPomodoro uses focus/break duration and current task', () async {
      SharedPreferences.setMockInitialValues({
        'focusDuration': 1500,
        'shortBreakDuration': 300,
      });
      final provider = PomodoroProvider(enablePlatformEffects: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      provider.setTask(id: 't1', title: '深度工作');
      final data = FocusFloatingData.fromPomodoro(provider);
      expect(data.hasBoundTask, isTrue);
      expect(data.taskTitle, '深度工作');
      expect(data.totalSeconds, 1500);
      expect(data.remainingSeconds, 1500);
      expect(data.isRunning, isFalse);
      expect(data.isBreak, isFalse);
      provider.dispose();
    });
  });

  group('FocusFloatingWindowService', () {
    test('persists mode and exposes overlay only when no native window is active', () async {
      SharedPreferences.setMockInitialValues({});
      final service = FocusFloatingWindowService(enableNative: false);
      await service.initialize();
      expect(service.loaded, isTrue);
      expect(service.enabled, isFalse);
      expect(service.showsInAppOverlay, isFalse);
      expect(service.supportsNativeWindow, isFalse);

      await service.setEnabled(true);
      expect(service.enabled, isTrue);
      expect(service.showsInAppOverlay, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(FocusFloatingWindowService.prefsKey), isTrue);
      service.dispose();

      final restored = FocusFloatingWindowService(enableNative: false);
      await restored.initialize();
      expect(restored.enabled, isTrue);
      await restored.toggle();
      expect(restored.enabled, isFalse);
      restored.dispose();
    });

    test('handles cross-window state, timer, open and close commands', () async {
      SharedPreferences.setMockInitialValues({});
      final service = FocusFloatingWindowService(enableNative: false);
      await service.initialize();
      await service.setEnabled(true);
      const snapshot = FocusFloatingData(
        isRunning: true,
        isBreak: false,
        isRinging: false,
        remainingSeconds: 600,
        totalSeconds: 1500,
        taskTitle: '复习',
      );
      service.setStateBuilder(() => snapshot.toMap());
      var toggles = 0;
      var opens = 0;
      service.setActions(
        onToggleTimer: () async {
          toggles++;
        },
        onOpenFocus: () async {
          opens++;
        },
      );

      final state = await service.debugHandleControlCall(
        const MethodCall('getState'),
      );
      expect(state, isA<Map<String, dynamic>>());
      expect((state as Map)['taskTitle'], '复习');
      expect(state['remainingSeconds'], 600);

      await service.debugHandleControlCall(const MethodCall('toggleTimer'));
      await service.debugHandleControlCall(const MethodCall('openFocus'));
      expect(toggles, 1);
      expect(opens, 1);

      await service.debugHandleControlCall(
        const MethodCall('closeFloating'),
      );
      expect(service.enabled, isFalse);
      expect(await service.debugHandleControlCall(const MethodCall('unknown')), isNull);
      service.dispose();
    });
  });

  group('Floating focus protocol', () {
    test('encodes and decodes window arguments', () {
      final args = encodeFocusFloatingArguments(mainWindowId: 4242);
      expect(isFocusFloatingArguments(args), isTrue);
      expect(decodeFocusFloatingMainWindowId(args), 4242);
      expect(isFocusFloatingArguments(''), isFalse);
      expect(isFocusFloatingArguments('{"type":"other"}'), isFalse);
      expect(isFocusFloatingArguments('focus_floating'), isTrue);
      expect(decodeFocusFloatingMainWindowId('not-json'), isNull);
    });
  });

  group('In-app floating overlay host', () {
    testWidgets('shows current task or unbound state, drags, toggles and closes', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final pomodoro = PomodoroProvider(enablePlatformEffects: false);
      final service = FocusFloatingWindowService(enableNative: false);
      await service.initialize();
      addTearDown(pomodoro.dispose);
      addTearDown(service.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PomodoroProvider>.value(value: pomodoro),
            ChangeNotifierProvider<FocusFloatingWindowService>.value(
              value: service,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: APPi18n.supportedLocales,
            localizationsDelegates: APPi18n.localizationsDelegates,
            theme: ThemeData(useMaterial3: true),
            builder: (context, child) => FocusFloatingOverlayHost(
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: Center(child: Text('主页面内容'))),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('主页面内容'), findsOneWidget);
      expect(find.byKey(const ValueKey('focus-floating-card')), findsNothing);

      await service.setEnabled(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('focus-floating-card')), findsOneWidget);
      expect(find.text('未绑定任务'), findsNothing);
      expect(find.text('专注悬浮窗'), findsOneWidget);
      expect(find.byKey(const ValueKey('focus-floating-time')), findsOneWidget);
      expect(find.text('准备专注'), findsNothing);
      expect(find.byKey(const ValueKey('focus-floating-status')), findsNothing);

      pomodoro.setTask(id: 'task-1', title: '撰写项目周报');
      await tester.pump();
      expect(find.text('撰写项目周报'), findsOneWidget);
      expect(find.text('未绑定任务'), findsNothing);
      expect(find.text('准备专注'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('focus-floating-toggle')));
      await tester.pump();
      expect(pomodoro.isRunning, isTrue);
      expect(find.text('专注中'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('focus-floating-toggle')));
      await tester.pump();
      expect(pomodoro.isRunning, isFalse);

      final before = tester.getTopLeft(
        find.byKey(const ValueKey('focus-floating-card')),
      );
      await tester.drag(find.text('专注悬浮窗'), const Offset(-90, -140));
      await tester.pump();
      final after = tester.getTopLeft(
        find.byKey(const ValueKey('focus-floating-card')),
      );
      expect(after.dx, lessThan(before.dx));
      expect(after.dy, lessThan(before.dy));
      expect(tester.getBottomRight(find.byKey(const ValueKey('focus-floating-card'))).dy, lessThanOrEqualTo(844));

      await tester.tap(find.byKey(const ValueKey('focus-floating-close')));
      await tester.pump();
      expect(service.enabled, isFalse);
      expect(find.byKey(const ValueKey('focus-floating-card')), findsNothing);
      expect(find.text('主页面内容'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders ringing state and stop-prompt action', (tester) async {
      final data = const FocusFloatingData(
        isRunning: false,
        isBreak: false,
        isRinging: true,
        remainingSeconds: 0,
        totalSeconds: 1500,
        taskTitle: '复习',
      );
      var toggled = false;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: APPi18n.supportedLocales,
          localizationsDelegates: APPi18n.localizationsDelegates,
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: Center(
              child: FocusFloatingCard(
                data: data,
                onToggleTimer: () => toggled = true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('时间到'), findsOneWidget);
      expect(find.text('停止提示'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('focus-floating-toggle')));
      expect(toggled, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
