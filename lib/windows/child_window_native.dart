import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 原生外观与背景模式信息（由 Windows runner 返回）。
class ChildWindowBackdropInfo {
  /// 'acrylic' / 'blur' / 'none'。
  final String backdrop;
  final double cornerRadius;

  const ChildWindowBackdropInfo({
    required this.backdrop,
    required this.cornerRadius,
  });

  bool get hasNativeBackdrop => backdrop == 'acrylic' || backdrop == 'blur';
}

/// 子窗口原生配置桥接。
///
/// Windows 上统一走 `todotimesquare/window_native` 通道交给 runner 的 C++
/// 平台线程处理：无边框样式、DWM 圆角阴影、亚克力参数与窗口定位/尺寸都在
/// 窗口所属线程一次完成，避免 Dart UI 线程跨线程改样式与 nativeapi 子类化
/// 状态互相覆盖导致的直角灰边、背景发灰与尺寸错位。
class ChildWindowNative {
  static const MethodChannel channel = MethodChannel(
    'todotimesquare/window_native',
  );

  static ChildWindowBackdropInfo? _parseInfo(dynamic raw) {
    if (raw is! Map) return null;
    final backdrop = raw['backdrop'];
    final radius = raw['cornerRadius'];
    return ChildWindowBackdropInfo(
      backdrop: backdrop is String ? backdrop : 'none',
      cornerRadius: radius is num ? radius.toDouble() : 8.0,
    );
  }

  static Future<ChildWindowBackdropInfo?> configureChildWindow({
    required bool isDark,
    required double width,
    required double height,
    bool topmost = true,
    bool center = false,
  }) async {
    try {
      final raw = await channel.invokeMethod<dynamic>('configureChildWindow', {
        'isDark': isDark,
        'width': width,
        'height': height,
        'topmost': topmost,
        'center': center,
      });
      return _parseInfo(raw);
    } catch (e) {
      debugPrint('Child window native configure unavailable: $e');
      return null;
    }
  }

  static Future<ChildWindowBackdropInfo?> applyBackdrop({
    required bool isDark,
  }) async {
    try {
      final raw = await channel.invokeMethod<dynamic>('applyBackdrop', {
        'isDark': isDark,
      });
      return _parseInfo(raw);
    } catch (e) {
      debugPrint('Child window applyBackdrop unavailable: $e');
      return null;
    }
  }

  static Future<bool> positionAtCursor({
    required double width,
    required double height,
  }) async {
    try {
      final ok = await channel.invokeMethod<bool>('positionAtCursor', {
        'width': width,
        'height': height,
      });
      return ok == true;
    } catch (e) {
      debugPrint('Child window positionAtCursor unavailable: $e');
      return false;
    }
  }

  static Future<bool> positionAt({
    required double x,
    required double y,
  }) async {
    try {
      final ok = await channel.invokeMethod<bool>('positionChildWindow', {
        'x': x,
        'y': y,
      });
      return ok == true;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> show({required bool activate}) async {
    try {
      final ok = await channel.invokeMethod<bool>('showWindow', {
        'activate': activate,
      });
      return ok == true;
    } catch (e) {
      debugPrint('Child window native show unavailable: $e');
      return false;
    }
  }

  static Future<bool> hide() async {
    try {
      final ok = await channel.invokeMethod<bool>('hideWindow');
      return ok == true;
    } catch (e) {
      debugPrint('Child window native hide unavailable: $e');
      return false;
    }
  }

  static Future<bool> startDrag() async {
    try {
      final ok = await channel.invokeMethod<bool>('startWindowDrag');
      return ok == true;
    } catch (e) {
      return false;
    }
  }
}
