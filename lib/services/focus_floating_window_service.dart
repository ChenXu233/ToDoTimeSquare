import 'dart:async';
import 'dart:io';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import 'focus_floating_protocol.dart';

const WindowMethodChannel _floatingControlChannel = WindowMethodChannel(
  focusFloatingControlChannel,
  mode: ChannelMode.unidirectional,
);
const WindowMethodChannel _hostControlChannel = WindowMethodChannel(
  focusFloatingHostChannel,
  mode: ChannelMode.unidirectional,
);

/// 专注悬浮窗模式服务。
///
/// 桌面端（Windows/macOS/Linux）优先创建独立的原生置顶迷你窗口；
/// 其他平台或原生窗口不可用时，由根部宿主显示应用内可拖动悬浮卡片。
///
/// 关闭悬浮窗时会通过 host 通道让子窗口真正销毁，并丢弃 [_controller]；
/// 再次开启时重新创建。这样后台不会残留停在屏外、却可能被系统移回屏幕的窗口。
class FocusFloatingWindowService extends ChangeNotifier {
  FocusFloatingWindowService({bool enableNative = true})
      : _enableNative = enableNative;

  static final FocusFloatingWindowService instance =
      FocusFloatingWindowService();

  static const String prefsKey = 'focus_floating_window_enabled';

  static bool get isDesktopPlatform {
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  final bool _enableNative;
  SharedPreferences? _prefs;
  WindowController? _controller;
  bool _enabled = false;
  bool _loaded = false;
  bool _initializing = false;
  bool _nativeWindowActive = false;
  bool _creatingNativeWindow = false;
  bool _disposed = false;
  DateTime? _lastSubwindowContact;
  Timer? _nativeHealthCheck;
  Map<String, dynamic> Function()? _stateBuilder;
  Future<void> Function()? _onToggleTimer;
  Future<void> Function()? _onOpenFocus;

  bool get enabled => _enabled;
  bool get loaded => _loaded;
  bool get supportsNativeWindow => isDesktopPlatform && _enableNative;
  bool get nativeWindowActive => _nativeWindowActive;
  /// 原生窗口激活时由系统悬浮窗展示，否则使用应用内悬浮卡片。
  bool get showsInAppOverlay => _enabled && !_nativeWindowActive;

  Future<void> initialize() async {
    if (_loaded || _initializing) return;
    _initializing = true;
    try {
      _prefs = await SharedPreferences.getInstance();
      _enabled = _prefs?.getBool(prefsKey) ?? false;
      _loaded = true;
      if (supportsNativeWindow) {
        try {
          await _floatingControlChannel.setMethodCallHandler(_handleControlCall);
        } catch (e) {
          debugPrint('Focus floating window control channel registration failed: $e');
        }
        if (_enabled) {
          await _ensureNativeWindow();
        }
      }
    } finally {
      _initializing = false;
    }
    _notifySafely();
  }

  void setStateBuilder(Map<String, dynamic> Function()? builder) {
    _stateBuilder = builder;
  }

  void setActions({
  Future<void> Function()? onToggleTimer,
  Future<void> Function()? onOpenFocus,
}) {
    _onToggleTimer = onToggleTimer;
    _onOpenFocus = onOpenFocus;
  }

  /// 供测试直接验证跨窗口通道协议。
  @visibleForTesting
  Future<dynamic> debugHandleControlCall(MethodCall call) =>
      _handleControlCall(call);

  Future<dynamic> _handleControlCall(MethodCall call) async {
    switch (call.method) {
      case 'getState':
        _lastSubwindowContact = DateTime.now();
        return _stateBuilder?.call() ?? const <String, dynamic>{};
      case 'toggleTimer':
        final callback = _onToggleTimer;
        if (callback != null) await callback();
        return true;
      case 'openFocus':
        final callback = _onOpenFocus;
        if (callback != null) await callback();
        return true;
      case 'closeFloating':
        await setEnabled(false);
        return true;
      default:
        return null;
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) {
      if (value && supportsNativeWindow && !_nativeWindowActive) {
        await _ensureNativeWindow();
        _notifySafely();
      }
      return;
    }
    _enabled = value;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setBool(prefsKey, value);
    if (supportsNativeWindow) {
      if (value) {
        await _ensureNativeWindow();
      } else {
        await _releaseNativeWindow();
      }
    }
    _notifySafely();
  }

  Future<void> toggle() => setEnabled(!_enabled);

  Future<bool> _ensureNativeWindow() async {
    if (!supportsNativeWindow) return false;
    if (_controller != null && _nativeWindowActive) return true;
    if (_creatingNativeWindow) return false;
    _creatingNativeWindow = true;
    try {
      final mainWindowId = WindowManager.instance.getCurrent()?.id;
      final startedAt = DateTime.now();
      final arguments = encodeFocusFloatingArguments(
        mainWindowId: mainWindowId,
      );
      final controller = await WindowController.create(
        // Windows 子引擎通过 HWND 类名定位并完成透明/圆角/尺寸配置后再自行
        // 显示，避免先闪现默认大小的空白窗口；macOS/Linux 仍需显示后才能
        // 通过当前窗口 API 解析。
        WindowConfiguration(
          arguments: arguments,
          hiddenAtLaunch: Platform.isWindows,
        ),
      );
      _controller = controller;
      _nativeWindowActive = true;
      _armNativeHealthCheck(startedAt);
      _notifySafely();
      return true;
    } catch (e) {
      debugPrint('Native focus floating window unavailable: $e');
      _controller = null;
      _nativeWindowActive = false;
      return false;
    } finally {
      _creatingNativeWindow = false;
    }
  }

  /// 关闭并销毁悬浮窗子窗口。旧实现只是把窗口停靠到屏幕外，引擎与窗口仍然
  /// 存活；系统在显示布局变化等时机可能把这种窗口移回屏幕，形成一个与主窗口
  /// 状态脱节、点击无响应的悬浮窗。这里改为通知子窗口自行关闭。
  Future<void> _releaseNativeWindow({int maxCloseAttempts = 20}) async {
    _nativeHealthCheck?.cancel();
    _nativeHealthCheck = null;
    final controller = _controller;
    _controller = null;
    _nativeWindowActive = false;
    if (controller == null) return;
    try {
      final requested = await _invokeHostCommand(
        'closeSelf',
        attempts: maxCloseAttempts,
      );
      if (!requested) {
        // 子引擎没有应答时，用插件隐藏兜底，至少不留下可见的残留窗口。
        await controller.hide();
      }
    } catch (e) {
      debugPrint('Close native focus floating window failed: $e');
    }
  }

  Future<bool> _invokeHostCommand(String method, {int attempts = 20}) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        await _hostControlChannel
            .invokeMethod<dynamic>(method)
            .timeout(const Duration(milliseconds: 500));
        return true;
      } catch (_) {
        if (attempt < attempts - 1) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    }
    return false;
  }

  /// 退出应用前销毁原生悬浮窗但保留用户的开启设置，供下次启动恢复。
  Future<void> shutdownNativeWindow() async {
    _nativeHealthCheck?.cancel();
    _nativeHealthCheck = null;
    await _releaseNativeWindow(maxCloseAttempts: 4);
    _notifySafely();
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  /// 若子引擎在 8 秒内没有通过控制通道报到，回退到应用内悬浮卡片。
  void _armNativeHealthCheck(DateTime startedAt) {
    _nativeHealthCheck?.cancel();
    _nativeHealthCheck = Timer(const Duration(seconds: 8), () async {
      if (_disposed || !_enabled || !_nativeWindowActive) return;
      final last = _lastSubwindowContact;
      if (last != null && !last.isBefore(startedAt)) return;
      debugPrint(
        'Native floating window did not check in; falling back to in-app overlay.',
      );
      _nativeWindowActive = false;
      _notifySafely();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _nativeHealthCheck?.cancel();
    super.dispose();
  }
}
