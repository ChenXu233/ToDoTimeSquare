import 'dart:async';
import 'dart:io' show Platform;
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';
import '../i18n/i18n.dart';
import '../services/focus_floating_protocol.dart';
import '../widgets/focus_floating_card.dart';

const WindowMethodChannel _controlChannel = WindowMethodChannel(
  focusFloatingControlChannel,
  mode: ChannelMode.unidirectional,
);

/// 在独立的桌面子引擎中运行专注悬浮窗。
Future<void> runFocusFloatingWindow(String arguments) async {
  final mainWindowId = decodeFocusFloatingMainWindowId(arguments);
  final window = await _resolveFloatingWindow(mainWindowId);
  if (window != null) {
    _configureNativeWindow(window);
  }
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
    window.setSize(const Size(352, 252).toNative(), false);
    window.center();
    window.show();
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

  @override
  void initState() {
    super.initState();
    _windowListenerId = widget.window?.addListener(_onWindowEvent);
    unawaited(_refresh());
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => unawaited(_refresh()),
    );
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is WindowCloseRequestedEvent) {
      // 悬浮窗自身不销毁引擎：隐藏自己并通知主窗口关闭悬浮窗模式。
      event.request.cancel();
      unawaited(_close());
    }
  }

  Future<void> _refresh() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final result = await _controlChannel.invokeMethod<dynamic>('getState');
      if (!mounted) return;
      if (result is Map) {
        final next = FocusFloatingData.fromMap(result);
        if (next.toMap().toString() != _data.toMap().toString()) {
          setState(() => _data = next);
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
    widget.window?.hide();
    await _send('closeFloating');
  }

  Future<void> _toggleTimer() => _send('toggleTimer');
  Future<void> _openPomodoro() => _send('openFocus');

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
      locale: locale,
      supportedLocales: APPi18n.supportedLocales,
      localizationsDelegates: APPi18n.localizationsDelegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color.fromARGB(255, 25, 182, 221),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color.fromARGB(255, 25, 182, 221),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: _data.isDark ? ThemeMode.dark : ThemeMode.light,
      home: Builder(
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Scaffold(
            backgroundColor: isDark
                ? const Color(0xFF0E1920)
                : const Color(0xFFE4F3F6),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  width: 316,
                  child: FocusFloatingCard(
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
            ),
          );
        },
      ),
    );
  }
}
