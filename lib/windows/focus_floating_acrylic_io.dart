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
      accent.ref.accentFlags = 2;
      accent.ref.gradientColor = _argbToAbgr(
        isDark ? 0x40101824 : 0x40FFFFFF,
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
