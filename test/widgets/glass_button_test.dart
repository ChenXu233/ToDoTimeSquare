import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/widgets/focus_floating_card.dart';
import 'package:todo_time_square/widgets/glass/glass_button.dart';
import 'package:todo_time_square/widgets/glass/glass_container.dart';

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: APPi18n.supportedLocales,
  localizationsDelegates: APPi18n.localizationsDelegates,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('GlassButton 与 GlassIconButton 支持悬停、按压、点击和禁用态', (tester) async {
    final semantics = tester.ensureSemantics();
    var buttonTaps = 0;
    var iconTaps = 0;
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassButton(
              key: const ValueKey('glass-button'),
              label: '开始计时',
              icon: Icons.play_arrow_rounded,
              primary: true,
              onPressed: () => buttonTaps++,
            ),
            const SizedBox(height: 8),
            GlassButton(
              key: const ValueKey('glass-button-disabled'),
              label: '不可用',
              onPressed: null,
            ),
            const SizedBox(height: 8),
            GlassIconButton(
              key: const ValueKey('glass-icon-button'),
              icon: Icons.open_in_new_rounded,
              semanticLabel: '打开番茄钟',
              onPressed: () => iconTaps++,
            ),
          ],
        ),
      ),
    );

    expect(find.bySemanticsLabel('开始计时'), findsOneWidget);
    expect(find.bySemanticsLabel('不可用'), findsOneWidget);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('glass-button'))),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final hovered = tester.widget<AnimatedScale>(
      find.descendant(
        of: find.byKey(const ValueKey('glass-button')),
        matching: find.byType(AnimatedScale),
      ),
    );
    expect(hovered.scale, 1.0);

    await tester.tap(find.byKey(const ValueKey('glass-button')));
    await tester.pump();
    expect(buttonTaps, 1);

    await tester.tap(find.byKey(const ValueKey('glass-button-disabled')));
    await tester.pump();
    expect(buttonTaps, 1);

    await tester.tap(find.byKey(const ValueKey('glass-icon-button')));
    await tester.pump();
    expect(iconTaps, 1);

    final disabledOpacity = tester.widget<AnimatedOpacity>(
      find.descendant(
        of: find.byKey(const ValueKey('glass-button-disabled')),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(disabledOpacity.opacity, lessThan(1));
    semantics.dispose();
  });

  testWidgets('紧凑悬浮卡片复用玻璃图标按钮并在方形尺寸下不溢出', (tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: kFocusFloatingCompactSize,
          height: kFocusFloatingCompactSize,
          child: FocusFloatingCard(
            data: FocusFloatingData(
              isRunning: false,
              isBreak: false,
              isRinging: false,
              remainingSeconds: 1500,
              totalSeconds: 1500,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('未绑定任务'), findsNothing);
    expect(find.byKey(const ValueKey('focus-floating-status')), findsNothing);
    expect(find.byType(GlassButton), findsNothing);
    expect(find.byType(GlassIconButton), findsNWidgets(3));
    final card = tester.widget<GlassContainer>(
      find.byKey(const ValueKey('focus-floating-card')),
    );
    expect(card.opacity, 0.28);
    expect(card.blur, 20);
    final button = tester.widget<GlassContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('focus-floating-toggle')),
        matching: find.byType(GlassContainer),
      ),
    );
    expect(button.opacity, lessThan(0.5));
    expect(button.color, Colors.white);
    final backdrops = tester
        .widgetList<BackdropFilter>(find.byType(BackdropFilter))
        .toList();
    expect(backdrops, isNotEmpty);
    for (final backdrop in backdrops) {
      expect(backdrop.filter, isA<ImageFilter>());
    }
  });
}
