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

const MethodChannel _floatingWindowChannel = MethodChannel(
  'todotimesquare/floating_window',
);

void _applyWindowsBackdrop(Window window, {required bool isDark}) {
  if (!applyWindowsAcrylic(window, isDark: isDark)) {
    window.setVisualEffect(VisualEffect.blur);
  }
  applyWindowsRoundedCorners(window);
}

/// 在独立的桌面子引擎中运行专注悬浮窗。
Future<void> runFocusFloatingWindow(String arguments) async {
  final mainWindowId = decodeFocusFloatingMainWindowId(arguments);
  final window = await _resolveFloatingWindow(mainWindowId);
  if (window == null) {
    // 保持隐藏且不向主窗口报到，由主窗口的健康检查回退到应用内悬浮卡片。
    return;
  }
  // 先隐藏默认窗口，待 Flutter 首帧、圆角裁剪与透明效果就绪后再显示。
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
    // 缩放由卡片右下角的拖拽角标驱动（window.setSize），不启用系统边框。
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
    window.setSize(
      const Size(kFocusFloatingCompactSize, kFocusFloatingCompactSize)
          .toNative(),
      false,
    );
    window.center();
  } catch (e) {
    debugPrint('Focus floating window configuration failed: $e');
  }
}

/// 原生置顶悬浮窗应用：通过跨窗口通道读取主窗口的专注状态。
///
/// 关闭悬浮窗时由主窗口通过 host 通道发送 `closeSelf`，子窗口随后真正销毁，
/// 由主窗口在再次开启时重新创建。这样后台不会残留一个被移到屏外、又可能被
/// 系统移回屏幕的“幽灵”悬浮窗。
class FocusFloatingWindowApp extends StatefulWidget {
  final Window? window;

  const FocusFloatingWindowApp({super.key, this.window});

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
  bool _fetching = false;
  ListenerId? _windowListenerId;
  bool _windowShown = false;
  bool _closing = false;
  Offset? _resizeStartGlobal;
  Size? _resizeStartSize;

  // 拖拽缩放时把高频指针事件合并到约 60Hz 的窗口尺寸更新，避免一次手势内
  // 多次同步 SetWindowPos 引起布局/表面重建抖动。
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
      // 通过 runner 的平台线程异步调整尺寸：SetWindowPos 与引擎表面重建
      // 都不再占用悬浮窗的 Dart UI 线程，拖动缩放角时保持流畅。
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
    _windowListenerId = widget.window?.addListener(_onWindowEvent);
    unawaited(_registerHostChannel());
    unawaited(_refresh());
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => unawaited(_refresh()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWindowIfNeeded());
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

  Future<void> _refresh() async {
    if (_closing || _fetching) return;
    _fetching = true;
    try {
      final result = await _controlChannel.invokeMethod<dynamic>('getState');
      if (!mounted || result is! Map) return;
      final next = FocusFloatingData.fromMap(result);
      final previous = _data;
      if (next == previous) return;
      final darkChanged = next.isDark != previous.isDark;
      final chromeChanged =
          darkChanged || next.languageCode != previous.languageCode;
      // 每秒倒计时只通知卡片本身重建，不再重建整个 MaterialApp。
      _dataNotifier.value = next;
      if (chromeChanged && mounted) {
        setState(() {});
      }
      if (Platform.isWindows && darkChanged) {
        _applyWindowsBackdrop(widget.window!, isDark: next.isDark);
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

  void _showWindowIfNeeded() {
    if (!mounted || _windowShown || _closing) return;
    final window = widget.window;
    if (window == null) return;
    _windowShown = true;
    window.show();
    if (Platform.isWindows) {
      _applyWindowsBackdrop(window, isDark: _data.isDark);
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

  @override
  void dispose() {
    _pollTimer?.cancel();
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
            onResizeStart: _handleResizeStart,
            onResizeUpdate: _handleResizeUpdate,
            onResizeEnd: _handleResizeEnd,
          );
        },
      ),
    );
  }
}
