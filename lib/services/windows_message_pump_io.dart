import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart' as pkg_ffi;
import 'package:flutter/foundation.dart';

typedef _PeekMessageNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Void> lpMsg,
  ffi.Pointer<ffi.Void> hWnd,
  ffi.Uint32 wMsgFilterMin,
  ffi.Uint32 wMsgFilterMax,
  ffi.Uint32 wRemoveMsg,
);
typedef _PeekMessageDart = int Function(
  ffi.Pointer<ffi.Void> lpMsg,
  ffi.Pointer<ffi.Void> hWnd,
  int wMsgFilterMin,
  int wMsgFilterMax,
  int wRemoveMsg,
);
typedef _TranslateMessageNative = ffi.Int32 Function(ffi.Pointer<ffi.Void>);
typedef _TranslateMessageDart = int Function(ffi.Pointer<ffi.Void>);
typedef _DispatchMessageNative = ffi.IntPtr Function(ffi.Pointer<ffi.Void>);
typedef _DispatchMessageDart = int Function(ffi.Pointer<ffi.Void>);

const int _pmRemove = 0x0001;

Timer? _pumpTimer;
ffi.Pointer<ffi.Void>? _msgBuffer;

/// 在 Windows 的 Dart UI 线程上抽送 Win32 消息队列。
///
/// tray_manager 0.9 的托盘图标通过 nativeapi 在调用线程（Dart UI 线程）上创建
/// 消息宿主窗口，而这个线程平时并不运行 Win32 消息循环。于是任务栏发来的
/// 托盘点击消息永远得不到派发，右键菜单与左键恢复主窗口就都没有反应。
/// 这里用一个轻量定时器周期性 PeekMessage + DispatchMessage，处理该线程上
/// 窗口（托盘宿主窗口）的消息。
void startWindowsUiThreadMessagePump() {
  if (!Platform.isWindows || _pumpTimer != null) return;
  try {
    final user32 = ffi.DynamicLibrary.open('user32.dll');
    final peekMessage = user32.lookupFunction<_PeekMessageNative,
        _PeekMessageDart>('PeekMessageW');
    final translateMessage = user32.lookupFunction<_TranslateMessageNative,
        _TranslateMessageDart>('TranslateMessage');
    final dispatchMessage = user32.lookupFunction<_DispatchMessageNative,
        _DispatchMessageDart>('DispatchMessageW');
    // MSG 在 x64 上为 48 字节；多留一些余量，不需要读取字段。
    final msg = pkg_ffi.calloc<ffi.Uint8>(128).cast<ffi.Void>();
    _msgBuffer = msg;

    _pumpTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      try {
        // 每次最多处理少量消息，避免按钮持续按键时长时间占住 Dart 事件循环。
        for (var i = 0; i < 64; i++) {
          final has = peekMessage(msg, ffi.nullptr, 0, 0, _pmRemove);
          if (has == 0) break;
          translateMessage(msg);
          dispatchMessage(msg);
        }
      } catch (e) {
        debugPrint('Windows UI message pump error: $e');
      }
    });
  } catch (e) {
    debugPrint('Windows UI message pump unavailable: $e');
  }
}

/// 停止消息抽送（主要供测试/退出使用）。
void stopWindowsUiThreadMessagePump() {
  _pumpTimer?.cancel();
  _pumpTimer = null;
  final msg = _msgBuffer;
  if (msg != null) {
    pkg_ffi.calloc.free(msg);
    _msgBuffer = null;
  }
}
