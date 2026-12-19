import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/providers/pomodoro_provider.dart';
import 'package:todo_time_square/widgets/forced_stop_prompt.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ForcedStopPromptHost blocks the app until acknowledged', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final provider = PomodoroProvider(enablePlatformEffects: false);
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<PomodoroProvider>.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: APPi18n.supportedLocales,
          localizationsDelegates: APPi18n.localizationsDelegates,
          theme: ThemeData(useMaterial3: true),
          home: const ForcedStopPromptHost(
            child: Scaffold(body: Text('main-content')),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('main-content'), findsOneWidget);
    expect(find.byKey(const ValueKey('forced-stop-overlay')), findsNothing);

    await provider.updateSettings(
      focus: 1,
      promptMode: PomodoroPromptMode.forceStop,
    );
    provider.setTask(id: 'task-1', title: 'Write report');
    provider.resetTimer();
    // Start the timer inside runAsync so its periodic timer uses real time.
    await tester.runAsync(() async {
      provider.startTimer();
      await Future<void>.delayed(const Duration(milliseconds: 1300));
    });
    await tester.pump();

    expect(provider.forcedStopPromptPending, isTrue);
    expect(find.byKey(const ValueKey('forced-stop-overlay')), findsOneWidget);
    expect(find.text('时间到，请停止当前专注'), findsOneWidget);
    expect(find.text('Write report'), findsOneWidget);
    expect(find.text('停止提示并继续'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('forced-stop-ack')));
    await tester.pump();
    await tester.pump();
    expect(provider.forcedStopPromptPending, isFalse);
    expect(find.byKey(const ValueKey('forced-stop-overlay')), findsNothing);
    expect(find.text('main-content'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
