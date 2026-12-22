import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException;
import 'package:nativeapi/nativeapi.dart' as na;
import 'package:window_manager/window_manager.dart';

import 'focus_floating_lookup_io.dart' show findFocusFloatingSubwindow;

const MethodChannel _windowNativeChannel = MethodChannel(
  'todotimesquare/window_native',
);

/// 解析当前子 Flutter 引擎自己的原生窗口。
///
/// 主窗口可能同时存在专注悬浮窗与托盘菜单两个子窗口；不再按窗口类名猜测。
/// Windows/macOS/Linux runner 在创建每个子引擎时注册 `todotimesquare/window_native`
/// 通道返回该引擎对应的原生窗口句柄，这样即使窗口仍处于隐藏状态也能精确取得。
Future<Window?> resolveCurrentChildWindow({
  required int? mainWindowId,
  int channelAttempts = 30,
}) async {
  for (var attempt = 0; attempt < channelAttempts; attempt++) {
    try {
      final handle = await _windowNativeChannel.invokeMethod<int>(
        'getWindowHandle',
      );
      if (handle != null && handle != 0) {
        final window = na.Window.createWithNativeWindow(
          ffi.Pointer<ffi.Void>.fromAddress(handle),
        );
        if (window != null) return window;
      }
    } on MissingPluginException {
      break;
    } catch (e) {
      if (attempt == channelAttempts - 1) {
        debugPrint('Child native window channel lookup failed: $e');
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }

  // 兼容旧 runner / 测试环境的兜底查找。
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
  if (fallback == null ||
      (mainWindowId != null && fallback.id == mainWindowId)) {
    return null;
  }
  return fallback;
}
