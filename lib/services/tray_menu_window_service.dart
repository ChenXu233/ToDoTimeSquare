import 'dart:async';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodCall;
import 'package:window_manager/window_manager.dart';

import 'tray_menu_platform.dart';
import 'tray_menu_protocol.dart';

/// 打开一次自绘菜单并返回选中下标；取消返回 -1，无法显示时抛出异常。
typedef TrayMenuPresenter = Future<int?> Function(TrayMenuShowRequest request);

class TrayMenuUnavailableException implements Exception {
  final String message;

  const TrayMenuUnavailableException(this.message);

  @override
  String toString() => 'TrayMenuUnavailableException: $message';
}

const WindowMethodChannel _controlChannel = WindowMethodChannel(
  trayMenuControlChannel,
  mode: ChannelMode.unidirectional,
);
const WindowMethodChannel _eventsChannel = WindowMethodChannel(
  trayMenuEventsChannel,
  mode: ChannelMode.unidirectional,
);

/// 主窗口侧的统一自绘托盘菜单窗口管理。
///
/// 首次右键时懒创建独立的 `desktop_multi_window` 子引擎；子引擎在 Flutter 首帧后
/// 通过事件通道发送 ready。之后菜单关闭只隐藏窗口并复用它，保持再次弹出迅速。
class TrayMenuWindowService {
  TrayMenuWindowService({bool enableNative = true})
    : _enableNative = enableNative;

  static final TrayMenuWindowService instance = TrayMenuWindowService();

  final bool _enableNative;
  WindowController? _controller;
  bool _ready = false;
  bool _eventsRegistered = false;
  bool _disposed = false;
  Future<void>? _creatingFuture;
  Completer<void>? _readyCompleter;

  bool get ready => _ready;

  Future<void> _ensureEventsHandler() async {
    if (_eventsRegistered) return;
    await _eventsChannel.setMethodCallHandler(_onMenuWindowEvent);
    _eventsRegistered = true;
  }

  Future<dynamic> _onMenuWindowEvent(MethodCall call) async {
    switch (call.method) {
      case 'ready':
        _ready = true;
        final completer = _readyCompleter;
        if (completer != null && !completer.isCompleted) {
          completer.complete();
        }
        return true;
      case 'closed':
        _ready = false;
        _controller = null;
        return true;
      default:
        return null;
    }
  }

  Future<void> _ensureMenuWindow() {
    if (_controller != null && _ready) return Future<void>.value();
    final pending = _creatingFuture;
    if (pending != null) return pending;
    late final Future<void> future;
    future = _createMenuWindow().whenComplete(() {
      if (identical(_creatingFuture, future)) _creatingFuture = null;
    });
    _creatingFuture = future;
    return future;
  }

  Future<void> _createMenuWindow() async {
    await _ensureEventsHandler();
    final ready = Completer<void>();
    _readyCompleter = ready;
    _ready = false;
    WindowController? controller;
    try {
      final mainWindowId = WindowManager.instance.getCurrent()?.id;
      controller = await WindowController.create(
        WindowConfiguration(
          arguments: encodeTrayMenuArguments(mainWindowId: mainWindowId),
          hiddenAtLaunch: true,
        ),
      );
      _controller = controller;
      await ready.future.timeout(const Duration(seconds: 5));
      if (_disposed) {
        throw const TrayMenuUnavailableException('Tray menu service disposed.');
      }
    } catch (e) {
      _ready = false;
      if (identical(_controller, controller)) _controller = null;
      if (controller != null) {
        try {
          await controller.hide();
        } catch (_) {}
      }
      throw TrayMenuUnavailableException(
        'Tray menu window creation failed: $e',
      );
    } finally {
      if (identical(_readyCompleter, ready)) _readyCompleter = null;
    }
  }

  Future<void> _discardMenuWindow() async {
    final controller = _controller;
    _controller = null;
    _ready = false;
    if (controller != null) {
      try {
        await controller.hide().timeout(const Duration(milliseconds: 300));
      } catch (_) {}
    }
  }

  /// 显示统一菜单并等待用户选择或取消。
  Future<int?> showMenu(TrayMenuShowRequest request) async {
    if (!_enableNative || !supportsAppDrawnTrayMenu) {
      throw const TrayMenuUnavailableException(
        'App-drawn tray menu is unsupported here.',
      );
    }
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _ensureMenuWindow();
        final selected = await _controlChannel.invokeMethod<int>(
          'showMenu',
          request.toMap(),
        );
        return selected ?? -1;
      } catch (e) {
        lastError = e;
        debugPrint('App-drawn tray menu attempt ${attempt + 1} failed: $e');
        await _discardMenuWindow();
      }
    }
    throw TrayMenuUnavailableException('$lastError');
  }

  /// 退出应用前通知菜单子引擎关闭窗口并释放本地引用。
  Future<void> shutdown() => dispose();

  /// 关闭菜单子窗口并销毁其 Flutter 引擎。
  Future<void> dispose() async {
    _disposed = true;
    final completer = _readyCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(
        const TrayMenuUnavailableException('Tray menu service disposed.'),
      );
    }
    if (_controller != null) {
      try {
        await _controlChannel
            .invokeMethod<dynamic>('closeSelf')
            .timeout(const Duration(milliseconds: 500));
      } catch (_) {}
    }
    await _discardMenuWindow();
  }
}
