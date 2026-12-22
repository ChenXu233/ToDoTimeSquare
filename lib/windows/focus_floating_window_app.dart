import 'dart:async';
import 'dart:io' show Platform;
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../i18n/i18n.dart';
import '../services/focus_floating_protocol.dart';
import '../widgets/focus_floating_card.dart';
import 'child_window_native.dart';
import 'child_window_resolver.dart';

const WindowMethodChannel _controlChannel = WindowMethodChannel(
  focusFloatingControlChannel,
  mode: ChannelMode.unidirectional,
);
const WindowMethodChannel _hostChannel = WindowMethodChannel(
  focusFloatingHostChannel,
  mode: ChannelMode.unidirectional,
);

const MethodChannel _floatingWindowChannel = MethodChannel(
  'todotimesquare/floating_window',
);

/// 配置子窗口原生外观。Windows 全部交给 runner 平台线程的
/// `ChildWindowNative` 处理，不再混用 nativeapi 的 setFrameless / setVisualEffect
/// 与自写 Win32 样式，避免非客户区状态冲突和初始深色亚克力残留。
Future<ChildWindowBackdropInfo?> _configureNativeWindow(Window window) async {
  try {
    if (Platform.isWindows) {
      return await ChildWindowNative.configureChildWindow(
        isDark: false,
        width: kFocusFloatingCompactSize,
        height: kFocusFloatingCompactSize,
        topmost: true,
        center: true,
      );
    }
    window.isAlwaysOnTop = true;
    // 缩放由卡片右下角的拖拽角标驱动（window.setSize），不启用系统边框。
    window.isResizable = false;
    window.isMaximizable = false;
    window.isMinimizable = false;
    window.isVisibleInTaskbar = false;
    window.setFrameless(true);
    window.hasShadow = true;
    window.setCornerPreference(WindowCornerPreference.round);
    window.backgroundColor = Colors.transparent.toNative();
    if (Platform.isMacOS) {
      if (!window.setVisualEffect(VisualEffect.hud)) {
        window.setVisualEffect(VisualEffect.blur);
      }
    }
    window.setSize(
      const Size(kFocusFloatingCompactSize, kFocusFloatingCompactSize)
          .toNative(),
      false,
    );
    window.center();
  } catch (e) {
    debugPrint('Focus floating window configuration failed: $e');
  }
  return null;
}

/// 在独立的桌面子引擎中运行专注悬浮窗。
Future<void> runFocusFloatingWindow(String arguments) async {
  final mainWindowId = decodeFocusFloatingMainWindowId(arguments);
  final window = await resolveCurrentChildWindow(mainWindowId: mainWindowId);
  if (window == null) {
    // 保持隐藏且不向主窗口报到，由主窗口的健康检查回退到应用内悬浮卡片。
    return;
  }
  // 先保持隐藏，待 Flutter 首帧、亚克力与圆角参数就绪后再显示。
  window.hide();
  final initialBackdrop = await _configureNativeWindow(window);
  runApp(FocusFloatingWindowApp(
    window: window,
    initialBackdrop: initialBackdrop,
  ));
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

/// 原生置顶悬浮窗应用：通过跨窗口通道读取主窗口的专注状态。
///
/// 关闭悬浮窗时由主窗口通过 host 通道发送 `closeSelf`，子窗口随后真正销毁，
/// 由主窗口在再次开启时重新创建。这样后台不会残留一个被移到屏外、又可能被
/// 系统移回屏幕的“幽灵”悬浮窗。
class FocusFloatingWindowApp extends StatefulWidget {
  final Window? window;
  final ChildWindowBackdropInfo? initialBackdrop;

  const FocusFloatingWindowApp({
    super.key,
    this.window,
    this.initialBackdrop,
  });

  @override
  State<FocusFloatingWindowApp> createState() => _FocusFloatingWindowAppState();
}

class _FocusFloatingWindowAppState extends State<FocusFloatingWindowApp> {
  final ValueNotifier<FocusFloatingData> _dataNotifier =
      ValueNotifier<FocusFloatingData>(
        const FocusFloatingData(
          isRunning: false,
          isBreak: false,
          isRinging: false,
          remainingSeconds: 0,
          totalSeconds: 0,
        ),
      );

  FocusFloatingData get _data => _dataNotifier.value;

  Timer? _pollTimer;
  Timer? _initialShowTimer;
  bool _fetching = false;
  ListenerId? _windowListenerId;
  bool _windowShown = false;
  bool _showingWindow = false;
  bool _closing = false;
  bool _initialStateLoaded = false;
  bool? _appliedBackdropDark;
  String _backdropMode = 'acrylic';
  double _cornerRadius = 8.0;
  Offset? _resizeStartGlobal;
  Size? _resizeStartSize;

  // 拖拽缩放时把高频指针事件合并到约 60Hz 的窗口尺寸更新，避免一次手势内
  // 多次 SetWindowPos 引起布局/表面重建抖动。
  static const Duration _resizeInterval = Duration(milliseconds: 16);
  Timer? _resizeFlushTimer;
  Size? _pendingResizeSize;
  Size? _lastRequestedResizeSize;
  DateTime? _lastResizeAppliedAt;

  void _cancelPendingResize() {
    _resizeFlushTimer?.cancel();
    _resizeFlushTimer = null;
    _pendingResizeSize = null;
  }

  void _applyPendingResize() {
    _resizeFlushTimer?.cancel();
    _resizeFlushTimer = null;
    final pending = _pendingResizeSize;
    final window = widget.window;
    if (pending == null || window == null) return;
    _pendingResizeSize = null;
    _lastResizeAppliedAt = DateTime.now();
    _lastRequestedResizeSize = pending;
    if (Platform.isWindows) {
      // 走 AGENTS.md 约定的 `todotimesquare/floating_window` 平台线程通道，
      // 不占用悬浮窗 Dart UI 线程。
      unawaited(_resizeWindowsWindow(pending));
    } else {
      window.setSize(pending.toNative(), false);
    }
  }

  Future<void> _resizeWindowsWindow(Size size) async {
    try {
      await _floatingWindowChannel.invokeMethod<void>('resize', {
        'width': size.width,
        'height': size.height,
      });
    } catch (e) {
      debugPrint('Floating window resize failed: $e');
    }
  }

  void _queueResize(Size size) {
    if (_pendingResizeSize == size) return;
    if (_lastRequestedResizeSize == size) {
      // 回到已经请求过的尺寸：丢弃尚未发送的中间尺寸，避免停在旧值上。
      _resizeFlushTimer?.cancel();
      _resizeFlushTimer = null;
      _pendingResizeSize = null;
      return;
    }
    _pendingResizeSize = size;
    final now = DateTime.now();
    final last = _lastResizeAppliedAt;
    final elapsed = last == null ? _resizeInterval : now.difference(last);
    if (elapsed >= _resizeInterval) {
      _applyPendingResize();
      return;
    }
    _resizeFlushTimer ??= Timer(_resizeInterval - elapsed, _applyPendingResize);
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialBackdrop;
    if (initial != null) {
      _backdropMode = initial.backdrop;
      _cornerRadius = initial.cornerRadius;
    }
    _windowListenerId = widget.window?.addListener(_onWindowEvent);
    unawaited(_registerHostChannel());
    unawaited(_refresh());
    // 超时兜底：即使控制通道迟迟无响应也不能让悬浮窗永远不显示。
    _initialShowTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      _initialStateLoaded = true;
      unawaited(_showWindowIfNeeded());
    });
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => unawaited(_refresh()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showWindowIfNeeded());
    });
  }

  /// 订阅主窗口的 host 通道。刚销毁旧窗口又重新创建时，上一引擎的通道注销
  /// 可能尚未完成，所以这里短暂重试。
  Future<void> _registerHostChannel() async {
    for (var attempt = 0; attempt < 30 && mounted; attempt++) {
      try {
        await _hostChannel.setMethodCallHandler(_handleHostCommand);
        return;
      } catch (e) {
        debugPrint('Focus floating host channel registration failed: $e');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is! WindowCloseRequestedEvent) return;
    if (_closing) {
      // 主窗口要求关闭（closeSelf）：放行，让窗口与子引擎真正销毁。
      return;
    }
    // 用户点击关闭：先隐藏悬浮窗模式，再由主窗口下发 closeSelf。
    event.request.cancel();
    unawaited(_close());
  }

  Future<bool> _handleHostCommand(MethodCall call) async {
    final window = widget.window;
    if (window == null) return false;
    switch (call.method) {
      case 'closeSelf':
        if (_closing) return true;
        _closing = true;
        // 先让本次通道调用返回，再发起关闭，避免与调用线程重入。
        Timer.run(() {
          final started = window.close();
          if (!started) window.hide();
        });
        return true;
      default:
        return false;
    }
  }

  Future<void> _applyWindowsBackdrop(bool isDark) async {
    if (!Platform.isWindows) return;
    final info = await ChildWindowNative.applyBackdrop(isDark: isDark);
    if (!mounted || info == null) return;
    final changed = _backdropMode != info.backdrop ||
        _cornerRadius != info.cornerRadius;
    _backdropMode = info.backdrop;
    _cornerRadius = info.cornerRadius;
    _appliedBackdropDark = isDark;
    if (changed && mounted) {
      setState(() {});
    }
  }

  Future<void> _refresh() async {
    if (_closing || _fetching) return;
    _fetching = true;
    try {
      final result = await _controlChannel.invokeMethod<dynamic>('getState');
      if (!mounted || result is! Map) return;
      final next = FocusFloatingData.fromMap(result);
      final previous = _data;
      // 首帧显示前与每次主题变化时，先同步原生亚克力色调再刷新卡片颜色，
      // 保证亮色模式从一开始就是亮色亚克力，不残留深色或灰色底。
      if (Platform.isWindows && _appliedBackdropDark != next.isDark) {
        await _applyWindowsBackdrop(next.isDark);
        if (!mounted) return;
      }
      if (next != previous) {
        final chromeChanged =
            next.isDark != previous.isDark ||
                next.languageCode != previous.languageCode;
        // 每秒倒计时只通知卡片本身重建，不再重建整个 MaterialApp。
        _dataNotifier.value = next;
        if (chromeChanged && mounted) {
          setState(() {});
        }
      }
    } catch (e) {
      debugPrint('Focus floating window state fetch failed: $e');
    } finally {
      _fetching = false;
      if (mounted && !_initialStateLoaded) {
        _initialStateLoaded = true;
        unawaited(_showWindowIfNeeded());
      }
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
    if (_closing) return;
    await _send('closeFloating');
    if (!mounted || _closing) return;
    // 主窗口没有回应 closeSelf（例如已经退出）时自行销毁，绝不留下无响应的窗口。
    unawaited(Future<void>.delayed(const Duration(milliseconds: 800), () {
      if (!mounted || _closing) return;
      _closing = true;
      final window = widget.window;
      if (window == null) return;
      Timer.run(() {
        final started = window.close();
        if (!started) window.hide();
      });
    }));
  }

  Future<void> _toggleTimer() => _send('toggleTimer');
  Future<void> _openPomodoro() => _send('openFocus');

  Future<void> _showWindowIfNeeded() async {
    if (!mounted ||
        _windowShown ||
        _showingWindow ||
        _closing ||
        !_initialStateLoaded) {
      return;
    }
    final window = widget.window;
    if (window == null) return;
    _showingWindow = true;
    try {
      if (Platform.isWindows) {
        if (_appliedBackdropDark != _data.isDark) {
          await _applyWindowsBackdrop(_data.isDark);
        }
        if (!mounted || _closing) return;
        final shown = await ChildWindowNative.show(activate: false);
        if (!shown && mounted) window.show();
      } else {
        window.show();
      }
      _windowShown = true;
    } finally {
      _showingWindow = false;
    }
  }

  void _handleResizeStart(DragStartDetails details) {
    _cancelPendingResize();
    _lastResizeAppliedAt = null;
    _lastRequestedResizeSize = null;
    _resizeStartGlobal = details.globalPosition;
    _resizeStartSize = MediaQuery.sizeOf(context);
  }

  void _handleResizeUpdate(DragUpdateDetails details) {
    final startGlobal = _resizeStartGlobal;
    final startSize = _resizeStartSize;
    if (startGlobal == null || startSize == null) return;
    final delta = details.globalPosition - startGlobal;
    final width = (startSize.width + delta.dx)
        .clamp(kFocusFloatingCompactSize, kFocusFloatingMaxSize)
        .toDouble();
    final height = (startSize.height + delta.dy)
        .clamp(kFocusFloatingCompactSize, kFocusFloatingMaxSize)
        .toDouble();
    _queueResize(Size(width, height));
  }

  void _handleResizeEnd(DragEndDetails details) {
    _applyPendingResize();
    _lastResizeAppliedAt = null;
    _resizeStartGlobal = null;
    _resizeStartSize = null;
  }

  double? get _surfaceOpacity {
    if (_backdropMode == 'none') {
      return _data.isDark ? 0.86 : 0.84;
    }
    if (_backdropMode == 'blur') {
      return _data.isDark ? 0.45 : 0.42;
    }
    return null;
  }

  void _startWindowDrag() {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      return;
    }
    if (Platform.isWindows) {
      unawaited(ChildWindowNative.startDrag().then((handled) {
        if (!handled) widget.window?.startDragging();
      }));
    } else {
      widget.window?.startDragging();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _initialShowTimer?.cancel();
    _cancelPendingResize();
    _dataNotifier.dispose();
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
      home: ValueListenableBuilder<FocusFloatingData>(
        valueListenable: _dataNotifier,
        builder: (context, data, _) {
          return FocusFloatingCard(
            data: data,
            // 原生窗口背景由系统亚克力模糊；省去多层 Flutter BackdropFilter，
            // 大幅降低缩放窗口时每帧的离屏模糊开销。
            backdropBlur: 0,
            cornerRadius: _cornerRadius,
            surfaceOpacity: _surfaceOpacity,
            onClose: () => unawaited(_close()),
            onToggleTimer: () => unawaited(_toggleTimer()),
            onOpenPomodoro: () => unawaited(_openPomodoro()),
            onPanStart: (_) => _startWindowDrag(),
            onResizeStart: _handleResizeStart,
            onResizeUpdate: _handleResizeUpdate,
            onResizeEnd: _handleResizeEnd,
          );
        },
      ),
    );
  }
}
