// 桌面端 Win32 消息抽送入口。
//
// 仅在支持 `dart:io` 的平台加载 FFI 实现；Web 使用不含 `dart:ffi` 的空实现。
export 'windows_message_pump_stub.dart'
    if (dart.library.io) 'windows_message_pump_io.dart';
