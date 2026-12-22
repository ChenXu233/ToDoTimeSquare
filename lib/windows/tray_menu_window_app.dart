import 'dart:async';
import 'dart:io' show Platform;

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as na;
import 'package:window_manager/window_manager.dart';

import '../i18n/i18n.dart';
import '../services/tray_menu_protocol.dart';
import '../widgets/tray_menu_popup.dart';
import 'child_window_native.dart';
import 'child_window_resolver.dart';

const WindowMethodChannel _controlChannel = WindowMethodChannel(
  trayMenuControlChannel,
  mode: ChannelMode.unidirectional,
);
const WindowMethodChannel _eventsChannel = WindowMethodChannel(
  trayMenuEventsChannel,
  mode: ChannelMode.unidirectional,
);
const MethodChannel _windowNativeChannel = MethodChannel(
  'todotimesquare/window_native',
);

Future<void> _configureTrayMenuWindow(Window window) async {
  try {
    if (Platform.isWindows) {
      await ChildWindowNative.configureChildWindow(
        isDark: false,
        width: kTrayMenuMinWidth,
        height: 180,
        topmost: true,
      );
      return;
    }
    window.isAlwaysOnTop = true;
    window.isResizable = false;
    window.isMovable = false;
    window.isMinimizable = false;
    window.isMaximizable = false;
    window.isFullScreenable = false;
    window.isVisibleInTaskbar = false;
    window.setFrameless(true);
    window.hasShadow = true;
    window.setCornerPreference(WindowCornerPreference.round);
    window.backgroundColor = Colors.transparent.toNative();
    if (Platform.isMacOS) {
      if (!window.setVisualEffect(VisualEffect.popover)) {
        window.setVisualEffect(VisualEffect.blur);
      }
    }
    window.setSize(const Size(kTrayMenuMinWidth, 180).toNative(), false);
    window.hide();
  } catch (e) {
    debugPrint('Tray menu window configuration failed: $e');
  }
}

/// 在独立桌面子引擎中运行应用自绘托盘菜单。
Future<void> runTrayMenuWindow(String arguments) async {
  final mainWindowId = decodeTrayMenuMainWindowId(arguments);
  final window = await resolveCurrentChildWindow(mainWindowId: mainWindowId);
  if (window == null) {
    debugPrint('Tray menu child window handle unavailable.');
    return;
  }
  await _configureTrayMenuWindow(window);
  runApp(TrayMenuWindowApp(window: window));
}

/// 当前引擎是否由主窗口作为托盘菜单创建；若是则运行自绘菜单并返回 true。
Future<bool> maybeRunTrayMenuWindow() async {
  if (kIsWeb) return false;
  if (!(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    return false;
  }
  try {
    final controller = await WindowController.fromCurrentEngine();
    if (!isTrayMenuArguments(controller.arguments)) return false;
    await runTrayMenuWindow(controller.arguments);
    return true;
  } catch (e) {
    debugPrint('Not a tray menu window engine: $e');
    return false;
  }
}

class TrayMenuWindowApp extends StatefulWidget {
  final Window window;

  const TrayMenuWindowApp({super.key, required this.window});

  @override
  State<TrayMenuWindowApp> createState() => _TrayMenuWindowAppState();
}

class _TrayMenuWindowAppState extends State<TrayMenuWindowApp> {
  List<TrayMenuSpec> _items = const <TrayMenuSpec>[];
  Size _menuSize = const Size(kTrayMenuMinWidth, 180);
  bool _isDark = true;
  String? _languageCode;
  bool _visible = false;
  int _showSerial = 0;
  bool _hasFocus = false;
  bool _disposed = false;
  bool _closing = false;
  bool? _appliedBackdropDark;
  bool _nativeBackdropActive = true;
  double _cornerRadius = 14;
  Completer<int>? _activeShow;
  ListenerId? _windowListenerId;
  Timer? _focusWatchdog;
  bool _refocused = false;

  @override
  void initState() {
    super.initState();
    _windowListenerId = widget.window.addListener(_onWindowEvent);
    unawaited(_initializeChannels());
  }

  Future<void> _initializeChannels() async {
    var registered = false;
    for (var attempt = 0; attempt < 30 && mounted; attempt++) {
      try {
        await _controlChannel.setMethodCallHandler(_handleControlCall);
        registered = true;
        break;
      } catch (e) {
        debugPrint('Tray menu control channel registration failed: $e');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (!registered || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_announceReady());
    });
  }

  Future<void> _announceReady() async {
    for (var attempt = 0; attempt < 30 && mounted; attempt++) {
      try {
        await _eventsChannel.invokeMethod<dynamic>('ready');
        return;
      } catch (e) {
        if (attempt == 29) {
          debugPrint('Tray menu ready notification failed: $e');
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  }

  void _onWindowEvent(WindowEvent event) {
    if (_disposed || _closing) return;
    if (event is WindowCloseRequestedEvent) {
      event.request.cancel();
      unawaited(_dismissMenu(-1));
    } else if (event is WindowFocusedEvent) {
      if (_visible) _hasFocus = true;
    } else if (event is WindowBlurredEvent) {
      if (_visible && _hasFocus) {
        _hasFocus = false;
        unawaited(_dismissMenu(-1));
      }
    }
  }

  Future<dynamic> _handleControlCall(MethodCall call) async {
    switch (call.method) {
      case 'showMenu':
        final raw = call.arguments;
        if (raw is! Map) return -1;
        return _showMenu(TrayMenuShowRequest.fromMap(raw));
      case 'hideMenu':
        await _dismissMenu(-1);
        return true;
      case 'closeSelf':
        if (_closing) return true;
        _closing = true;
        final active = _activeShow;
        _activeShow = null;
        _focusWatchdog?.cancel();
        _focusWatchdog = null;
        _visible = false;
        if (active != null && !active.isCompleted) active.complete(-1);
        // Let the host method call return before tearing down this engine.
        Timer.run(_closeNativeWindow);
        return true;
      default:
        return null;
    }
  }

  void _closeNativeWindow() {
    final window = widget.window;
    try {
      final started = window.close();
      if (!started) window.hide();
    } catch (e) {
      debugPrint('Tray menu close failed: $e');
      try {
        window.hide();
      } catch (_) {}
    }
  }

  Offset _resolveMenuPosition(Size menuSize) {
    var cursor = Offset.zero;
    final displayRects = <Rect>[];
    final workRects = <Rect>[];
    try {
      final displayManager = na.DisplayManager.instance;
      cursor = displayManager.getCursorPosition().toOffset();
      final displays = displayManager.getAll();
      for (final display in displays) {
        displayRects.add(
          Rect.fromLTWH(
            display.position.x,
            display.position.y,
            display.size.width,
            display.size.height,
          ),
        );
        final work = display.workArea;
        workRects.add(Rect.fromLTWH(work.x, work.y, work.width, work.height));
      }
      if (displayRects.isEmpty) {
        final primary = displayManager.getPrimary();
        if (primary != null) {
          displayRects.add(
            Rect.fromLTWH(
              primary.position.x,
              primary.position.y,
              primary.size.width,
              primary.size.height,
            ),
          );
          final work = primary.workArea;
          workRects.add(Rect.fromLTWH(work.x, work.y, work.width, work.height));
        }
      }
    } catch (e) {
      debugPrint('Tray menu anchor lookup failed: $e');
    }
    final rect = computeTrayMenuRect(
      cursor: cursor,
      menuSize: menuSize,
      displayBounds: displayRects,
      workAreas: workRects,
    );
    return rect.topLeft;
  }

  Future<void> _waitForFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!completer.isCompleted) completer.complete();
    });
    SchedulerBinding.instance.scheduleForcedFrame();
    return completer.future.timeout(
      const Duration(milliseconds: 120),
      onTimeout: () {},
    );
  }

  /// 等 Flutter 的 MediaQuery 尺寸与原生窗口尺寸一致后再把窗口亮出来，
  /// 避免先显示旧尺寸/旧内容的拉伸帧。
  Future<void> _waitForMenuSize(Size expected) async {
    for (var i = 0; i < 4; i++) {
      if (!context.mounted || !mounted || !_visible) return;
      final current = MediaQuery.sizeOf(context);
      if ((current.width - expected.width).abs() < 0.5 &&
          (current.height - expected.height).abs() < 0.5) {
        return;
      }
      await _waitForFrame();
    }
  }

  Future<void> _applyWindowsBackdrop(bool isDark) async {
    if (!Platform.isWindows) return;
    final info = await ChildWindowNative.applyBackdrop(isDark: isDark);
    if (!mounted) return;
    _nativeBackdropActive = info?.hasNativeBackdrop ?? false;
    _cornerRadius = info?.cornerRadius ?? 8;
    _appliedBackdropDark = isDark;
    if (mounted) setState(() {});
  }

  Future<bool> _presentMenuWindow(
    TrayMenuShowRequest request,
    Size menuSize,
    Window window,
    Completer<int> active,
  ) async {
    if (Platform.isWindows) {
      // 窗口保持隐藏：先更新内容与亚克力色调，再定位/缩放，等首帧就绪后显示。
      if (_appliedBackdropDark != request.isDark) {
        await _applyWindowsBackdrop(request.isDark);
      }
      if (!mounted || _disposed) {
        if (!active.isCompleted) active.complete(-1);
        return false;
      }
      setState(() {
        _items = request.items;
        _menuSize = menuSize;
        _isDark = request.isDark;
        _languageCode = request.languageCode;
        _visible = true;
        _showSerial++;
      });
      final positioned = await ChildWindowNative.positionAtCursor(
        width: menuSize.width,
        height: menuSize.height,
      );
      if (!mounted || _disposed || !_visible || !identical(_activeShow, active)) {
        if (!active.isCompleted) active.complete(-1);
        return false;
      }
      if (!positioned) {
        final topLeft = _resolveMenuPosition(menuSize);
        window.bounds = na.Rectangle(
          x: topLeft.dx,
          y: topLeft.dy,
          width: menuSize.width,
          height: menuSize.height,
        );
      }
      await _waitForMenuSize(menuSize);
      if (!mounted || _disposed || !_visible || !identical(_activeShow, active)) {
        return false;
      }
      final shown = await ChildWindowNative.show(activate: true);
      if (!shown) window.show();
      await _focusMenuWindow(window);
      return true;
    }

    final topLeft = _resolveMenuPosition(menuSize);
    try {
      window.bounds = na.Rectangle(
        x: topLeft.dx,
        y: topLeft.dy,
        width: menuSize.width,
        height: menuSize.height,
      );
    } catch (e) {
      debugPrint('Tray menu positioning failed: $e');
    }
    setState(() {
      _items = request.items;
      _menuSize = menuSize;
      _isDark = request.isDark;
      _languageCode = request.languageCode;
      _visible = true;
      _showSerial++;
    });
    await _waitForFrame();
    if (!mounted || _disposed || !_visible || !identical(_activeShow, active)) {
      return false;
    }
    window.show();
    await _focusMenuWindow(window);
    return true;
  }

  Future<int> _showMenu(TrayMenuShowRequest request) async {
    if (!mounted || _disposed) return -1;
    if (request.items.isEmpty) return -1;
    if (_activeShow != null) await _dismissMenu(-1);
    if (!mounted || _disposed) return -1;

    final window = widget.window;
    final locale = request.languageCode == null
        ? null
        : Locale(request.languageCode!);
    final menuSize = computeTrayMenuPopupSize(
      request.items,
      measureLabel: (label, isInfo) {
        final style = isInfo
            ? trayMenuInfoTextStyle(isDark: request.isDark)
            : trayMenuActionTextStyle(isDark: request.isDark);
        return measureTrayMenuLabel(label, style, locale: locale).width;
      },
    );
    final active = Completer<int>();
    _activeShow = active;
    _hasFocus = false;
    _refocused = false;
    _focusWatchdog?.cancel();
    _focusWatchdog = null;

    var shown = false;
    try {
      shown = await _presentMenuWindow(request, menuSize, window, active);
    } catch (e) {
      debugPrint('Tray menu show failed: $e');
      shown = false;
    }
    if (!shown) {
      await _dismissMenu(-1);
      return active.future;
    }

    final shownAt = DateTime.now();
    _focusWatchdog = Timer.periodic(const Duration(milliseconds: 150), (
      timer,
    ) async {
      if (_disposed || !_visible || !identical(_activeShow, active)) {
        timer.cancel();
        return;
      }
      var focused = false;
      try {
        focused = window.isFocused;
      } catch (_) {}
      if (focused) {
        _hasFocus = true;
        return;
      }
      if (_hasFocus) {
        timer.cancel();
        await _dismissMenu(-1);
        return;
      }
      final elapsed = DateTime.now().difference(shownAt);
      if (elapsed.inMilliseconds < 700) {
        // 托盘悬停提示等系统浮层可能短暂抢走前台焦点；稍后重试一次，
        // 超过宽限期仍未获得焦点则关闭，避免留下无法失焦关闭的孤儿菜单。
        if (!_refocused && elapsed.inMilliseconds >= 120) {
          _refocused = true;
          unawaited(_focusMenuWindow(window));
        }
        return;
      }
      timer.cancel();
      await _dismissMenu(-1);
    });
    return active.future;
  }

  Future<void> _focusMenuWindow(Window window) async {
    try {
      window.focus();
    } catch (_) {}
    if (!Platform.isWindows) return;
    try {
      await _windowNativeChannel
          .invokeMethod<bool>('focusView')
          .timeout(const Duration(milliseconds: 300));
    } catch (_) {}
  }

  void _selectIndex(int index) {
    if (!_visible || _activeShow == null) return;
    unawaited(_dismissMenu(index));
  }

  Future<void> _dismissMenu(int result) async {
    final active = _activeShow;
    _activeShow = null;
    _focusWatchdog?.cancel();
    _focusWatchdog = null;
    final wasVisible = _visible;
    _visible = false;
    _hasFocus = false;
    if (wasVisible) {
      try {
        if (Platform.isWindows) {
          final hidden = await ChildWindowNative.hide();
          if (!hidden) widget.window.hide();
        } else {
          widget.window.hide();
        }
      } catch (e) {
        debugPrint('Tray menu hide failed: $e');
      }
    }
    if (!_disposed && mounted && (wasVisible || _items.isNotEmpty)) {
      setState(() {
        _items = const <TrayMenuSpec>[];
        _showSerial++;
      });
    }
    if (active != null && !active.isCompleted) active.complete(result);
  }

  @override
  void dispose() {
    _disposed = true;
    _focusWatchdog?.cancel();
    final listenerId = _windowListenerId;
    if (listenerId != null) widget.window.removeListener(listenerId);
    final active = _activeShow;
    if (active != null && !active.isCompleted) active.complete(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = _languageCode == null ? null : Locale(_languageCode!);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      locale: locale,
      supportedLocales: APPi18n.supportedLocales,
      localizationsDelegates: APPi18n.localizationsDelegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
      ),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: _visible && _items.isNotEmpty
          ? TrayMenuPopup(
              key: ValueKey<int>(_showSerial),
              items: _items,
              isDark: _isDark,
              useSystemBackdrop: Platform.isWindows
                  ? _nativeBackdropActive
                  : !Platform.isLinux,
              cornerRadius: _cornerRadius,
              width: _menuSize.width,
              height: _menuSize.height,
              onSelect: _selectIndex,
              onDismiss: () => unawaited(_dismissMenu(-1)),
            )
          : const ColoredBox(color: Colors.transparent),
    );
  }
}
