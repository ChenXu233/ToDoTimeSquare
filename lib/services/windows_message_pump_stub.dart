/// Web 等没有 `dart:ffi` 的平台上的空实现。
///
/// Windows 桌面端才需要抽送 Dart UI 线程的 Win32 消息队列；其余平台与 Web
/// 不加载 `dart:ffi` / `package:ffi`，避免 Web 构建失败。
void startWindowsUiThreadMessagePump() {}

/// 停止消息抽送（空实现）。
void stopWindowsUiThreadMessagePump() {}
