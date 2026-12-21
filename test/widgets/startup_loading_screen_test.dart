import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/screens/startup_loading_screen.dart';

void main() {
  testWidgets('启动加载页显示中文品牌与加载状态，并适配窄屏', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(const StartupLoadingApp());
    await tester.pump();

    expect(find.text('流窗拾刻'), findsOneWidget);
    expect(find.text('正在加载'), findsOneWidget);
    expect(find.bySemanticsLabel('流窗拾刻 · 正在加载'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 让无限循环的方块动效运行若干帧：不应产生布局/绘制异常。
    await tester.pump(const Duration(milliseconds: 750));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    semantics.dispose();
  });

  testWidgets('启动较慢时显示提示文案', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        supportedLocales: APPi18n.supportedLocales,
        localizationsDelegates: APPi18n.localizationsDelegates,
        home: StartupLoadingScreen(showSlowHintAfter: Duration(seconds: 2)),
      ),
    );
    await tester.pump();

    expect(find.text('Todo Time Square'), findsOneWidget);
    expect(find.text('Loading'), findsOneWidget);

    AnimatedOpacity hintOpacity() {
      return tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.text('First launch can take a moment. Please wait…'),
          matching: find.byType(AnimatedOpacity),
        ),
      );
    }

    expect(hintOpacity().opacity, 0);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(hintOpacity().opacity, 1);
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
