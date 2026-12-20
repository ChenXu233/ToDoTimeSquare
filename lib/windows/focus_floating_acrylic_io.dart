import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart' as pkg_ffi;
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

final class _AccentPolicy extends ffi.Struct {
  @ffi.Int32()
  external int accentState;
  @ffi.Int32()
  external int accentFlags;
  @ffi.Uint32()
  external int gradientColor;
  @ffi.Int32()
  external int animationId;
}

final class _WindowCompositionAttributeData extends ffi.Struct {
  @ffi.Int32()
  external int attribute;
  external ffi.Pointer<_AccentPolicy> data;
  @ffi.Size()
  external int size;
}

typedef _SetWindowCompositionAttributeNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> hwnd,
      ffi.Pointer<_WindowCompositionAttributeData> data,
    );
typedef _SetWindowCompositionAttributeDart =
    int Function(
      ffi.Pointer<ffi.Void> hwnd,
      ffi.Pointer<_WindowCompositionAttributeData> data,
    );

int _argbToAbgr(int argb) =>
    ((argb & 0xFF000000) |
        ((argb & 0xFF) << 16) |
        (argb & 0xFF00) |
        ((argb >> 16) & 0xFF)) &
    0xFFFFFFFF;

/// Windows 11 的 DWM 系统 backdrop 只会模糊壁纸且带固定深色底，
/// 无法把悬浮窗下方的实时应用/桌面内容透出来。这里使用经典的
/// ACCENT_ENABLE_ACRYLICBLURBEHIND，让毛玻璃采样窗口背后的真实画面。
bool applyWindowsAcrylic(Window window, {required bool isDark}) {
  if (!Platform.isWindows) return false;
  final hwnd = window.nativeObject;
  if (hwnd == ffi.nullptr) return false;
  try {
    final user32 = ffi.DynamicLibrary.open('user32.dll');
    final setWca = user32.lookupFunction<
      _SetWindowCompositionAttributeNative,
      _SetWindowCompositionAttributeDart
    >('SetWindowCompositionAttribute');
    final accent = pkg_ffi.calloc<_AccentPolicy>();
    final data = pkg_ffi.calloc<_WindowCompositionAttributeData>();
    try {
      accent.ref.accentState = 4; // ACCENT_ENABLE_ACRYLICBLURBEHIND
      // 模糊类 accent 不能绘制高不透明度渐变层（flags=2 会整体发黑）；
      // 这里只保留模糊，玻璃色调交给 Flutter 侧的 GlassContainer。
      accent.ref.accentFlags = 0;
      accent.ref.gradientColor = _argbToAbgr(
        isDark ? 0x01101824 : 0x01FFFFFF,
      );
      accent.ref.animationId = 0;
      data.ref.attribute = 19; // WCA_ACCENT_POLICY
      data.ref.data = accent;
      data.ref.size = ffi.sizeOf<_AccentPolicy>();
      return setWca(hwnd, data) != 0;
    } finally {
      pkg_ffi.calloc.free(accent);
      pkg_ffi.calloc.free(data);
    }
  } catch (e) {
    debugPrint('Windows acrylic backdrop unavailable: $e');
    return false;
  }
}

typedef _DwmSetWindowAttributeNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> hwnd,
      ffi.Uint32 attribute,
      ffi.Pointer<ffi.Void> data,
      ffi.Uint32 size,
    );
typedef _DwmSetWindowAttributeDart =
    int Function(
      ffi.Pointer<ffi.Void> hwnd,
      int attribute,
      ffi.Pointer<ffi.Void> data,
      int size,
    );
typedef _GetWindowLongPtrNative =
    ffi.IntPtr Function(ffi.Pointer<ffi.Void> hwnd, ffi.Int32 index);
typedef _GetWindowLongPtrDart =
    int Function(ffi.Pointer<ffi.Void> hwnd, int index);
typedef _SetWindowLongPtrNative =
    ffi.IntPtr Function(ffi.Pointer<ffi.Void> hwnd, ffi.Int32 index, ffi.IntPtr value);
typedef _SetWindowLongPtrDart =
    int Function(ffi.Pointer<ffi.Void> hwnd, int index, int value);
typedef _SetWindowPosNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> hwnd,
      ffi.Pointer<ffi.Void> insertAfter,
      ffi.Int32 x,
      ffi.Int32 y,
      ffi.Int32 cx,
      ffi.Int32 cy,
      ffi.Uint32 flags,
    );
typedef _SetWindowPosDart =
    int Function(
      ffi.Pointer<ffi.Void> hwnd,
      ffi.Pointer<ffi.Void> insertAfter,
      int x,
      int y,
      int cx,
      int cy,
      int flags,
    );

/// 亚克力背景由 DWM 直接绘制，SetWindowRgn 裁剪不到它；改用 Win32 无边框
/// 样式 + DWM 原生圆角偏好，让 DWM 自己把亚克力层裁成圆角。
bool applyWindowsRoundedCorners(Window window) {
  if (!Platform.isWindows) return false;
  final hwnd = window.nativeObject;
  if (hwnd == ffi.nullptr) return false;
  try {
    final user32 = ffi.DynamicLibrary.open('user32.dll');
    final dwmapi = ffi.DynamicLibrary.open('dwmapi.dll');
    final getLong = user32.lookupFunction<
      _GetWindowLongPtrNative,
      _GetWindowLongPtrDart
    >('GetWindowLongPtrW');
    final setLong = user32.lookupFunction<
      _SetWindowLongPtrNative,
      _SetWindowLongPtrDart
    >('SetWindowLongPtrW');
    final setWindowPos = user32.lookupFunction<
      _SetWindowPosNative,
      _SetWindowPosDart
    >('SetWindowPos');
    final dwmSetAttribute = dwmapi.lookupFunction<
      _DwmSetWindowAttributeNative,
      _DwmSetWindowAttributeDart
    >('DwmSetWindowAttribute');

    const gwlStyle = -16;
    const wsCaption = 0x00C00000;
    const wsThickFrame = 0x00040000;
    const wsMinimizeBox = 0x00020000;
    const wsMaximizeBox = 0x00010000;
    const wsSysMenu = 0x00080000;
    const wsPopup = 0x80000000;
    final style = getLong(hwnd, gwlStyle);
    final borderless =
        (style & ~(wsCaption | wsThickFrame | wsMinimizeBox | wsMaximizeBox | wsSysMenu)) |
        wsPopup;
    if (borderless != style) {
      setLong(hwnd, gwlStyle, borderless);
      // SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED
      setWindowPos(hwnd, ffi.nullptr, 0, 0, 0, 0, 0x0037);
    }

    final intData = pkg_ffi.calloc<ffi.Int32>();
    final uintData = pkg_ffi.calloc<ffi.Uint32>();
    try {
      // DWMWA_NCRENDERING_POLICY = DWMNCRP_USEWINDOWSTYLE
      intData.value = 0;
      final hrRendering = dwmSetAttribute(
        hwnd,
        2,
        intData.cast<ffi.Void>(),
        ffi.sizeOf<ffi.Int32>(),
      );
      // DWMWA_WINDOW_CORNER_PREFERENCE = DWMWCP_ROUND
      intData.value = 2;
      final hrCorner = dwmSetAttribute(
        hwnd,
        33,
        intData.cast<ffi.Void>(),
        ffi.sizeOf<ffi.Int32>(),
      );
      // DWMWA_BORDER_COLOR = DWMWA_COLOR_NONE
      uintData.value = 0xFFFFFFFE;
      dwmSetAttribute(
        hwnd,
        34,
        uintData.cast<ffi.Void>(),
        ffi.sizeOf<ffi.Uint32>(),
      );
      return hrRendering == 0 && hrCorner == 0;
    } finally {
      pkg_ffi.calloc.free(intData);
      pkg_ffi.calloc.free(uintData);
    }
  } catch (e) {
    debugPrint('Windows rounded acrylic corners unavailable: $e');
    return false;
  }
}
