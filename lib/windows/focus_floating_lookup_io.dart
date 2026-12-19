import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart' as pkg_ffi;
import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as na;
import 'package:window_manager/window_manager.dart';

typedef _EnumWindowsProcNative = ffi.Int32 Function(
  ffi.IntPtr hwnd,
  ffi.IntPtr lParam,
);
typedef _EnumWindowsNative = ffi.Int32 Function(
  ffi.Pointer<ffi.NativeFunction<_EnumWindowsProcNative>> callback,
  ffi.IntPtr lParam,
);
typedef _EnumWindowsDart = int Function(
  ffi.Pointer<ffi.NativeFunction<_EnumWindowsProcNative>> callback,
  int lParam,
);
typedef _GetClassNameNative = ffi.Int32 Function(
  ffi.IntPtr hwnd,
  ffi.Pointer<ffi.Uint16> buffer,
  ffi.Int32 maxCount,
);
typedef _GetClassNameDart = int Function(
  int hwnd,
  ffi.Pointer<ffi.Uint16> buffer,
  int maxCount,
);
typedef _GetWindowThreadProcessIdNative = ffi.Uint32 Function(
  ffi.IntPtr hwnd,
  ffi.Pointer<ffi.Uint32> processId,
);
typedef _GetWindowThreadProcessIdDart = int Function(
  int hwnd,
  ffi.Pointer<ffi.Uint32> processId,
);

const _multiWindowClass = 'FLUTTER_MULTI_WINDOW_WIN32_WINDOW';

/// 直接按窗口类名枚举当前进程的原生悬浮窗 HWND。
/// 不依赖前台/焦点状态，因此启动恢复与隐藏创建时同样可靠。
Window? findFocusFloatingSubwindow() {
  if (!Platform.isWindows) return null;
  try {
    final user32 = ffi.DynamicLibrary.open('user32.dll');
    final kernel32 = ffi.DynamicLibrary.open('kernel32.dll');
    final enumWindows = user32.lookupFunction<
      _EnumWindowsNative,
      _EnumWindowsDart
    >('EnumWindows');
    final getClassName = user32.lookupFunction<
      _GetClassNameNative,
      _GetClassNameDart
    >('GetClassNameW');
    final getWindowThreadProcessId = user32.lookupFunction<
      _GetWindowThreadProcessIdNative,
      _GetWindowThreadProcessIdDart
    >('GetWindowThreadProcessId');
    final getCurrentProcessId = kernel32.lookupFunction<
      ffi.Uint32 Function(),
      int Function()
    >('GetCurrentProcessId');
    final currentProcessId = getCurrentProcessId();
    final pidPtr = pkg_ffi.calloc<ffi.Uint32>();
    final classBuffer = pkg_ffi.calloc<ffi.Uint16>(128);
    var foundHwnd = 0;
    final callback = ffi.NativeCallable<_EnumWindowsProcNative>.isolateLocal((
      int hwnd,
      int lParam,
    ) {
      getWindowThreadProcessId(hwnd, pidPtr);
      if (pidPtr.value != currentProcessId) return 1;
      final length = getClassName(hwnd, classBuffer, 128);
      if (length > 0 &&
          classBuffer.cast<pkg_ffi.Utf16>().toDartString(length: length) ==
              _multiWindowClass) {
        foundHwnd = hwnd;
        return 0;
      }
      return 1;
    }, exceptionalReturn: 0);
    try {
      enumWindows(callback.nativeFunction, 0);
    } finally {
      callback.close();
      pkg_ffi.calloc.free(pidPtr);
      pkg_ffi.calloc.free(classBuffer);
    }
    if (foundHwnd == 0) return null;
    return na.Window.createWithNativeWindow(
      ffi.Pointer<ffi.Void>.fromAddress(foundHwnd),
    );
  } catch (e) {
    debugPrint('Focus floating window HWND lookup failed: $e');
    return null;
  }
}
