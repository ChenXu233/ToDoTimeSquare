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

/// 专注悬浮窗模式服务。
///
/// 桌面端（Windows/macOS/Linux）优先创建独立的原生置顶迷你窗口；
/// 其他平台或原生窗口不可用时，由根部宿主显示应用内可拖动悬浮卡片。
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
        await _hideNativeWindow();
      }
    }
    _notifySafely();
  }

  Future<void> toggle() => setEnabled(!_enabled);

  Future<bool> _ensureNativeWindow() async {
    if (!supportsNativeWindow) return false;
    try {
      final existing = _controller;
      if (existing != null) {
        final startedAt = DateTime.now();
        await existing
            .show()
            .timeout(const Duration(seconds: 2));
        _nativeWindowActive = true;
        _armNativeHealthCheck(startedAt);
        _notifySafely();
        return true;
      }
      final mainWindowId = WindowManager.instance.getCurrent()?.id;
      final startedAt = DateTime.now();
      final arguments = encodeFocusFloatingArguments(
        mainWindowId: mainWindowId,
      );
      final controller = await WindowController.create(
        WindowConfiguration(arguments: arguments, hiddenAtLaunch: false),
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
    }
  }

  Future<void> _hideNativeWindow() async {
    _nativeHealthCheck?.cancel();
    _nativeHealthCheck = null;
    final controller = _controller;
    _nativeWindowActive = false;
    if (controller == null) return;
    try {
      await controller.hide().timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Hide native focus floating window failed: $e');
      _controller = null;
    }
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  /// 若子引擎在 4 秒内没有通过控制通道报到，回退到应用内悬浮卡片。
  void _armNativeHealthCheck(DateTime startedAt) {
    _nativeHealthCheck?.cancel();
    _nativeHealthCheck = Timer(const Duration(seconds: 4), () async {
      if (_disposed || !_enabled || !_nativeWindowActive) return;
      final last = _lastSubwindowContact;
      if (last != null && !last.isBefore(startedAt)) return;
      debugPrint(
        'Native floating window did not check in; falling back to in-app overlay.',
      );
      _nativeWindowActive = false;
      final controller = _controller;
      if (controller != null) {
        try {
          await controller.hide().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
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
