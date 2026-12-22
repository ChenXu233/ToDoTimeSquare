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
import 'child_window_resolver.dart';
import 'focus_floating_acrylic_stub.dart'
    if (dart.library.io) 'focus_floating_acrylic_io.dart';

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

void _applyWindowsBackdrop(Window window, {required bool isDark}) {
  if (!applyWindowsAcrylic(window, isDark: isDark)) {
    window.setVisualEffect(VisualEffect.blur);
  }
  applyWindowsRoundedCorners(window);
}

void _configureTrayMenuWindow(Window window) {
  try {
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
    if (Platform.isWindows) {
      _applyWindowsBackdrop(window, isDark: true);
    } else if (Platform.isMacOS) {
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
  _configureTrayMenuWindow(window);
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
    final topLeft = _resolveMenuPosition(menuSize);
    final active = Completer<int>();
    _activeShow = active;
    _hasFocus = false;
    _refocused = false;
    _focusWatchdog?.cancel();
    _focusWatchdog = null;
    if (Platform.isWindows) {
      _applyWindowsBackdrop(window, isDark: request.isDark);
    }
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
    if (!mounted || _disposed) {
      if (!active.isCompleted) active.complete(-1);
      return active.future;
    }
    setState(() {
      _items = request.items;
      _menuSize = menuSize;
      _isDark = request.isDark;
      _languageCode = request.languageCode;
      _visible = true;
      _showSerial++;
    });
    // 隐藏状态下先渲染好新菜单内容，再显示并聚焦窗口，避免闪现上一帧或空白。
    await _waitForFrame();
    if (!mounted || _disposed || !_visible || !identical(_activeShow, active)) {
      return active.future;
    }
    try {
      window.show();
      await _focusMenuWindow(window);
    } catch (e) {
      debugPrint('Tray menu show failed: $e');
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
        widget.window.hide();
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
              useSystemBackdrop: !Platform.isLinux,
              width: _menuSize.width,
              height: _menuSize.height,
              onSelect: _selectIndex,
              onDismiss: () => unawaited(_dismissMenu(-1)),
            )
          : const ColoredBox(color: Colors.transparent),
    );
  }
}
