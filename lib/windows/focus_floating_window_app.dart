import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' as na;
import 'package:window_manager/window_manager.dart';
import '../i18n/i18n.dart';
import '../services/focus_floating_protocol.dart';
import '../theme/design_tokens.dart';
import '../widgets/focus_floating_card.dart';
import 'focus_floating_acrylic_stub.dart'
    if (dart.library.io) 'focus_floating_acrylic_io.dart';
import 'focus_floating_lookup_stub.dart'
    if (dart.library.io) 'focus_floating_lookup_io.dart';

const WindowMethodChannel _controlChannel = WindowMethodChannel(
  focusFloatingControlChannel,
  mode: ChannelMode.unidirectional,
);
const WindowMethodChannel _hostChannel = WindowMethodChannel(
  focusFloatingHostChannel,
  mode: ChannelMode.unidirectional,
);

void _applyWindowsBackdrop(Window window, {required bool isDark}) {
  if (!applyWindowsAcrylic(window, isDark: isDark)) {
    window.setVisualEffect(VisualEffect.blur);
  }
}

/// 在独立的桌面子引擎中运行专注悬浮窗。
Future<void> runFocusFloatingWindow(String arguments) async {
  final mainWindowId = decodeFocusFloatingMainWindowId(arguments);
  final window = await _resolveFloatingWindow(mainWindowId);
  if (window == null) {
    // 保持隐藏且不向主窗口报到，由主窗口的健康检查回退到应用内悬浮卡片。
    return;
  }
  // 先隐藏默认窗口，待 Flutter 首帧测量、圆角裁剪与透明效果就绪后再显示。
  window.hide();
  _configureNativeWindow(window);
  runApp(FocusFloatingWindowApp(window: window));
}

/// 当前引擎是否由主窗口作为专注悬浮窗创建；若是则运行迷你窗并返回 true。
Future<bool> maybeRunFocusFloatingWindow() async {
  if (kIsWeb) return false;
  if (!(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    return false;
  }
  try {
    final controller = await WindowController.fromCurrentEngine();
    if (!isFocusFloatingArguments(controller.arguments)) return false;
    await runFocusFloatingWindow(controller.arguments);
    return true;
  } catch (e) {
    debugPrint('Not a focus floating window engine: $e');
    return false;
  }
}

Future<Window?> _resolveFloatingWindow(int? mainWindowId) async {
  if (Platform.isWindows) {
    for (var attempt = 0; attempt < 30; attempt++) {
      final window = findFocusFloatingSubwindow();
      if (window != null) return window;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return null;
  }
  for (var attempt = 0; attempt < 30; attempt++) {
    final current = WindowManager.instance.getCurrent();
    if (current != null &&
        (mainWindowId == null || current.id != mainWindowId)) {
      return current;
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
  final fallback = WindowManager.instance.getCurrent();
  // 绝不把主窗口误当作悬浮窗来缩小/置顶；无法识别时返回 null，让主窗口回退到应用内卡片。
  if (fallback == null || (mainWindowId != null && fallback.id == mainWindowId)) {
    return null;
  }
  return fallback;
}

void _configureNativeWindow(Window window) {
  try {
    window.isAlwaysOnTop = true;
    window.isResizable = false;
    window.isMaximizable = false;
    window.isMinimizable = false;
    window.isVisibleInTaskbar = false;
    window.setFrameless(true);
    window.hasShadow = true;
    window.setCornerPreference(WindowCornerPreference.round);
    // 透明窗口底色：让 DWM / 合成器把窗口下方内容透出来，再由 Flutter 绘制玻璃卡片。
    window.backgroundColor = Colors.transparent.toNative();
    if (Platform.isWindows) {
      _applyWindowsBackdrop(window, isDark: true);
    } else if (Platform.isMacOS) {
      if (!window.setVisualEffect(VisualEffect.hud)) {
        window.setVisualEffect(VisualEffect.blur);
      }
    }
    window.setSize(const Size(336, 260).toNative(), false);
    window.center();
  } catch (e) {
    debugPrint('Focus floating window configuration failed: $e');
  }
}

/// 原生置顶悬浮窗应用：通过跨窗口通道读取主窗口的专注状态。
class FocusFloatingWindowApp extends StatefulWidget {
  final Window? window;

  const FocusFloatingWindowApp({super.key, this.window});

  @override
  State<FocusFloatingWindowApp> createState() => _FocusFloatingWindowAppState();
}

class _FocusFloatingWindowAppState extends State<FocusFloatingWindowApp> {
  FocusFloatingData _data = const FocusFloatingData(
    isRunning: false,
    isBreak: false,
    isRinging: false,
    remainingSeconds: 0,
    totalSeconds: 0,
  );
  Timer? _pollTimer;
  bool _fetching = false;
  ListenerId? _windowListenerId;
  final GlobalKey _cardKey = GlobalKey();
  Size? _lastWindowSize;
  bool _windowShown = false;
  bool _parked = false;
  na.Point? _savedPosition;
  bool? _appliedDark;

  @override
  void initState() {
    super.initState();
    _windowListenerId = widget.window?.addListener(_onWindowEvent);
    unawaited(_hostChannel.setMethodCallHandler(_handleHostCommand));
    unawaited(_refresh());
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => unawaited(_refresh()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncWindowSize());
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is WindowCloseRequestedEvent) {
      // 悬浮窗自身不销毁引擎：隐藏自己并通知主窗口关闭悬浮窗模式。
      event.request.cancel();
      unawaited(_close());
    }
  }

  Future<bool> _handleHostCommand(MethodCall call) async {
    final window = widget.window;
    if (window == null) return false;
    switch (call.method) {
      case 'parkSelf':
        if (_parked) return true;
        _parked = true;
        if (_windowShown) {
          _savedPosition ??= window.position;
          window.position = na.Point(x: -30000, y: -30000);
        }
        return true;
      case 'showSelf':
        if (!_parked && _windowShown) return true;
        _parked = false;
        if (!_windowShown) {
          _syncWindowSize();
        } else if (_savedPosition != null) {
          window.position = _savedPosition!;
        }
        return true;
      default:
        return false;
    }
  }

  Future<void> _refresh() async {
    if (_parked) return;
    if (_fetching) return;
    _fetching = true;
    try {
      final result = await _controlChannel.invokeMethod<dynamic>('getState');
      if (!mounted) return;
      if (result is Map) {
        final next = FocusFloatingData.fromMap(result);
        if (next.toMap().toString() != _data.toMap().toString()) {
          setState(() => _data = next);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _syncWindowSize(),
          );
        }
      }
    } catch (e) {
      debugPrint('Focus floating window state fetch failed: $e');
    } finally {
      _fetching = false;
    }
  }

  Future<void> _send(String method) async {
    try {
      await _controlChannel.invokeMethod<dynamic>(method);
    } catch (e) {
      debugPrint('Focus floating window command $method failed: $e');
    }
  }

  Future<void> _close() async {
    await _send('closeFloating');
  }

  Future<void> _toggleTimer() => _send('toggleTimer');
  Future<void> _openPomodoro() => _send('openFocus');

  /// 让原生窗口尺寸与圆角裁剪精确贴合玻璃卡片，不留深色/模糊矩形边框。
  void _syncWindowSize() {
    if (!mounted) return;
    final window = widget.window;
    if (window == null) return;
    if (Platform.isWindows && _appliedDark != _data.isDark) {
      _appliedDark = _data.isDark;
      _applyWindowsBackdrop(window, isDark: _data.isDark);
    }
    final box = _cardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final size = Size(
      box.size.width.ceilToDouble(),
      box.size.height.ceilToDouble(),
    );
    if (_lastWindowSize == size) return;
    _lastWindowSize = size;
    window.setSize(size.toNative(), false);
    _applyRoundedShape(window, size);
    if (!_windowShown && !_parked) {
      _windowShown = true;
      window.show();
      if (Platform.isWindows) {
        _applyWindowsBackdrop(window, isDark: _data.isDark);
      }
    }
  }

  void _applyRoundedShape(Window window, Size size) {
    try {
      final useInputShape = na.Window.isInputShapeSupported();
      if (!useInputShape && !na.Window.isShapeSupported()) return;
      final shape = na.WindowShape.create();
      if (shape == null) return;
      for (final point in _roundedRectPoints(size, DesignTokens.radiusLarge)) {
        shape.addPoint(na.Point(x: point.dx, y: point.dy));
      }
      if (useInputShape) {
        window.setInputShape(shape);
      } else {
        window.setShape(shape);
      }
      shape.dispose();
    } catch (e) {
      debugPrint('Focus floating window shape failed: $e');
    }
  }

  List<Offset> _roundedRectPoints(Size size, double radius) {
    final points = <Offset>[];
    const segments = 8;
    final r = math.min(radius, math.min(size.width, size.height) / 2);
    void addArc(double cx, double cy, double startAngle) {
      for (var i = 0; i <= segments; i++) {
        final angle = startAngle + (math.pi / 2) * (i / segments);
        points.add(
          Offset(cx + math.cos(angle) * r, cy + math.sin(angle) * r),
        );
      }
    }

    addArc(size.width - r, r, -math.pi / 2);
    addArc(size.width - r, size.height - r, 0);
    addArc(r, size.height - r, math.pi / 2);
    addArc(r, r, math.pi);
    return points;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    final listenerId = _windowListenerId;
    if (listenerId != null) {
      widget.window?.removeListener(listenerId);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = _data.languageCode == null
        ? null
        : Locale(_data.languageCode!);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      locale: locale,
      supportedLocales: APPi18n.supportedLocales,
      localizationsDelegates: APPi18n.localizationsDelegates,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color.fromARGB(255, 25, 182, 221),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color.fromARGB(255, 25, 182, 221),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: _data.isDark ? ThemeMode.dark : ThemeMode.light,
      home: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        primary: false,
        child: Align(
          alignment: Alignment.topLeft,
          child: FocusFloatingCard(
            key: _cardKey,
            data: _data,
            onClose: () => unawaited(_close()),
            onToggleTimer: () => unawaited(_toggleTimer()),
            onOpenPomodoro: () => unawaited(_openPomodoro()),
            onPanStart: (_) {
              if (!kIsWeb &&
                  (Platform.isWindows ||
                      Platform.isMacOS ||
                      Platform.isLinux)) {
                widget.window?.startDragging();
              }
            },
          ),
        ),
      ),
    );
  }
}
