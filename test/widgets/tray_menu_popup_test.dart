import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/services/tray_menu_platform.dart';
import 'package:todo_time_square/services/tray_menu_protocol.dart';
import 'package:todo_time_square/widgets/glass/glass_container.dart';
import 'package:todo_time_square/widgets/tray_menu_popup.dart';

Widget _hostPopup(Widget child, {bool isDark = false}) {
  return MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: APPi18n.supportedLocales,
    localizationsDelegates: APPi18n.localizationsDelegates,
    theme: ThemeData(useMaterial3: true),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(
      backgroundColor: Colors.transparent,
      body: Align(alignment: Alignment.topLeft, child: child),
    ),
  );
}

const List<TrayMenuSpec> _sampleItems = <TrayMenuSpec>[
  TrayMenuSpec(label: '12:00 · 已暂停', enabled: false),
  TrayMenuSpec(label: '任务：写周报', enabled: false),
  TrayMenuSpec(label: '', enabled: false, separator: true),
  TrayMenuSpec(label: '打开主窗口'),
  TrayMenuSpec(label: '退出应用'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Tray menu window protocol', () {
    test('encodes and decodes window arguments', () {
      final args = encodeTrayMenuArguments(mainWindowId: 42);
      expect(isTrayMenuArguments(args), isTrue);
      expect(decodeTrayMenuMainWindowId(args), 42);
      expect(isTrayMenuArguments(''), isFalse);
      expect(isTrayMenuArguments('{"type":"focus_floating"}'), isFalse);
      expect(isTrayMenuArguments('tray_menu'), isTrue);
      expect(decodeTrayMenuMainWindowId('not-json'), isNull);
    });

    test('round-trips menu items and request appearance', () {
      const request = TrayMenuShowRequest(
        items: <TrayMenuSpec>[
          TrayMenuSpec(label: '12:00 · 已暂停', enabled: false),
          TrayMenuSpec(label: '', enabled: false, separator: true),
          TrayMenuSpec(label: '退出应用'),
        ],
        isDark: true,
        languageCode: 'zh',
      );
      final decoded = TrayMenuShowRequest.fromMap(request.toMap());
      expect(decoded.isDark, isTrue);
      expect(decoded.languageCode, 'zh');
      expect(decoded.items, request.items);

      final fallback = decodeTrayMenuItems(<dynamic>[
        <String, dynamic>{'label': 'Open', 'enabled': false, 'separator': true},
        'invalid',
        <String, dynamic>{'label': 3},
      ]);
      expect(fallback.length, 2);
      expect(fallback[0].enabled, isFalse);
      expect(fallback[0].separator, isTrue);
      expect(fallback[1].label, '');
      expect(fallback[1].enabled, isTrue);
    });
  });

  group('Tray menu renderer selection', () {
    test('uses app window on Windows, macOS and Linux X11', () {
      expect(
        chooseTrayMenuRenderer(isWindows: true, isMacOS: false, isLinux: false),
        TrayMenuRenderer.appWindow,
      );
      expect(
        chooseTrayMenuRenderer(isWindows: false, isMacOS: true, isLinux: false),
        TrayMenuRenderer.appWindow,
      );
      expect(
        chooseTrayMenuRenderer(
          isWindows: false,
          isMacOS: false,
          isLinux: true,
          environment: const <String, String>{'XDG_SESSION_TYPE': 'x11'},
        ),
        TrayMenuRenderer.appWindow,
      );
    });

    test('keeps native DBusMenu fallback on Linux Wayland', () {
      expect(
        chooseTrayMenuRenderer(
          isWindows: false,
          isMacOS: false,
          isLinux: true,
          environment: const <String, String>{
            'XDG_SESSION_TYPE': 'wayland',
            'WAYLAND_DISPLAY': 'wayland-0',
          },
        ),
        TrayMenuRenderer.nativeFallback,
      );
      expect(
        isWaylandSession(
          environment: const <String, String>{
            'XDG_SESSION_TYPE': 'x11',
            'WAYLAND_DISPLAY': 'wayland-0',
          },
        ),
        isTrue,
      );
      expect(
        isWaylandSession(
          environment: const <String, String>{
            'XDG_SESSION_TYPE': 'wayland',
            'GDK_BACKEND': 'x11',
          },
        ),
        isFalse,
      );
      expect(
        chooseTrayMenuRenderer(
          isWindows: false,
          isMacOS: false,
          isLinux: false,
        ),
        TrayMenuRenderer.nativeFallback,
      );
    });
  });

  group('Tray menu layout geometry', () {
    test('computes popup size with min/max width and row heights', () {
      double measure(String label, bool isInfo) =>
          label == '任务：写周报' ? 100 : 140;
      final size = computeTrayMenuPopupSize(
        _sampleItems,
        measureLabel: measure,
      );
      expect(size, const Size(208, 161));

      final wide = computeTrayMenuPopupSize(
        _sampleItems,
        measureLabel: (_, _) => 500,
      );
      expect(wide.width, 360);
      expect(wide.height, 161);
    });

    test('anchors menu bottom-right at cursor and clamps to work area', () {
      final display = Rect.fromLTWH(0, 0, 1920, 1080);
      final work = Rect.fromLTWH(0, 0, 1920, 1040);
      const menuSize = Size(220, 184);

      final normal = computeTrayMenuRect(
        cursor: const Offset(1000, 800),
        menuSize: menuSize,
        displayBounds: <Rect>[display],
        workAreas: <Rect>[work],
      );
      expect(normal, const Rect.fromLTWH(780, 616, 220, 184));

      final topLeft = computeTrayMenuRect(
        cursor: const Offset(20, 20),
        menuSize: menuSize,
        displayBounds: <Rect>[display],
        workAreas: <Rect>[work],
      );
      expect(topLeft, const Rect.fromLTWH(8, 8, 220, 184));

      final onTaskbar = computeTrayMenuRect(
        cursor: const Offset(1900, 1070),
        menuSize: menuSize,
        displayBounds: <Rect>[display],
        workAreas: <Rect>[work],
      );
      expect(onTaskbar, const Rect.fromLTWH(1680, 848, 220, 184));
    });

    test('supports negative secondary display coordinates', () {
      final leftDisplay = Rect.fromLTWH(-1920, 0, 1920, 1080);
      final leftWork = Rect.fromLTWH(-1920, 0, 1920, 1040);
      final rect = computeTrayMenuRect(
        cursor: const Offset(-30, 40),
        menuSize: const Size(220, 184),
        displayBounds: <Rect>[
          const Rect.fromLTWH(0, 0, 1920, 1080),
          leftDisplay,
        ],
        workAreas: <Rect>[const Rect.fromLTWH(0, 0, 1920, 1040), leftWork],
      );
      expect(rect, const Rect.fromLTWH(-250, 8, 220, 184));
    });
  });

  group('TrayMenuPopup', () {
    testWidgets('renders info rows and fires enabled actions by index', (
      tester,
    ) async {
      final selected = <int>[];
      var dismissed = 0;
      await tester.pumpWidget(
        _hostPopup(
          TrayMenuPopup(
            items: _sampleItems,
            isDark: false,
            width: 240,
            height: 170,
            onSelect: selected.add,
            onDismiss: () => dismissed++,
          ),
        ),
      );
      expect(find.text('12:00 · 已暂停'), findsOneWidget);
      expect(find.text('任务：写周报'), findsOneWidget);
      expect(find.text('打开主窗口'), findsOneWidget);
      expect(find.text('退出应用'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.getSize(find.byType(GlassContainer)), const Size(240, 170));
      expect(
        find.byKey(const ValueKey<String>('tray-menu-separator-2')),
        findsOneWidget,
      );

      await tester.tap(find.text('任务：写周报'));
      await tester.pump();
      expect(selected, isEmpty);
      expect(dismissed, 0);

      await tester.tap(find.text('打开主窗口'));
      await tester.pump();
      expect(selected, <int>[3]);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('supports keyboard navigation, enter and escape', (
      tester,
    ) async {
      final selected = <int>[];
      var dismissed = 0;
      await tester.pumpWidget(
        _hostPopup(
          TrayMenuPopup(
            items: _sampleItems,
            isDark: true,
            width: 240,
            height: 170,
            onSelect: selected.add,
            onDismiss: () => dismissed++,
          ),
          isDark: true,
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(selected, <int>[3]);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      expect(selected, <int>[3, 4]);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(dismissed, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('uses stronger panel tint without system backdrop', (
      tester,
    ) async {
      await tester.pumpWidget(
        _hostPopup(
          TrayMenuPopup(
            items: _sampleItems,
            isDark: false,
            useSystemBackdrop: true,
            width: 240,
            height: 170,
            onSelect: (_) {},
            onDismiss: () {},
          ),
        ),
      );
      final withBackdrop = tester.widget<GlassContainer>(
        find.byType(GlassContainer),
      );
      await tester.pumpWidget(
        _hostPopup(
          TrayMenuPopup(
            items: _sampleItems,
            isDark: false,
            useSystemBackdrop: false,
            width: 240,
            height: 170,
            onSelect: (_) {},
            onDismiss: () {},
          ),
        ),
      );
      final withoutBackdrop = tester.widget<GlassContainer>(
        find.byType(GlassContainer),
      );
      expect(withBackdrop.blur, 0);
      expect(withoutBackdrop.opacity, greaterThan(withBackdrop.opacity));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('auto-sizes to computed popup bounds without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _hostPopup(
          TrayMenuPopup(
            items: _sampleItems,
            isDark: false,
            useSystemBackdrop: true,
            onSelect: (_) {},
            onDismiss: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final size = tester.getSize(find.byType(GlassContainer));
      expect(size.width, greaterThanOrEqualTo(kTrayMenuMinWidth));
      expect(size.height, greaterThan(0));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
