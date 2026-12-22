import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// 托盘菜单的渲染方式。
enum TrayMenuRenderer {
  /// 应用自绘统一 Flutter 弹出窗口（Windows / macOS / Linux X11）。
  appWindow,

  /// 使用系统原生菜单兜底（Linux Wayland，以及自绘窗口不可用时的回退）。
  nativeFallback,
}

/// Linux Wayland 下普通顶层窗口不能被应用定位到任意全局光标位置，
/// 由桌面宿主导出并显示 SNI DBusMenu 才是可靠方案。
bool isWaylandSession({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final gdkBackend = (env['GDK_BACKEND'] ?? '').trim().toLowerCase();
  if (gdkBackend == 'x11') return false;
  if (gdkBackend == 'wayland') return true;
  if ((env['WAYLAND_DISPLAY'] ?? '').trim().isNotEmpty) return true;
  return (env['XDG_SESSION_TYPE'] ?? '').trim().toLowerCase() == 'wayland';
}

TrayMenuRenderer chooseTrayMenuRenderer({
  required bool isWindows,
  required bool isMacOS,
  required bool isLinux,
  Map<String, String> environment = const <String, String>{},
}) {
  if (isLinux) {
    return isWaylandSession(environment: environment)
        ? TrayMenuRenderer.nativeFallback
        : TrayMenuRenderer.appWindow;
  }
  if (isWindows || isMacOS) return TrayMenuRenderer.appWindow;
  return TrayMenuRenderer.nativeFallback;
}

TrayMenuRenderer get currentTrayMenuRenderer {
  if (kIsWeb) return TrayMenuRenderer.nativeFallback;
  return chooseTrayMenuRenderer(
    isWindows: Platform.isWindows,
    isMacOS: Platform.isMacOS,
    isLinux: Platform.isLinux,
    environment: Platform.environment,
  );
}

bool get supportsAppDrawnTrayMenu =>
    currentTrayMenuRenderer == TrayMenuRenderer.appWindow;
