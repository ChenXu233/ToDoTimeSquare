import 'dart:convert';

/// 悬浮窗子引擎的参数类型与跨窗口控制通道名。
const String focusFloatingWindowType = 'focus_floating';
const String focusFloatingControlChannel = 'focus_floating_control';
/// 主窗口向悬浮窗子引擎发送关闭命令（closeSelf）的单向通道。
const String focusFloatingHostChannel = 'focus_floating_host';

/// 主窗口创建悬浮窗时传入的参数。
String encodeFocusFloatingArguments({required int? mainWindowId}) {
  return jsonEncode({
    'type': focusFloatingWindowType,
    'mainWindowId': mainWindowId,
  });
}

/// 判断子引擎参数是否表示专注悬浮窗。
bool isFocusFloatingArguments(String arguments) {
  if (arguments.trim().isEmpty) return false;
  try {
    final decoded = jsonDecode(arguments);
    return decoded is Map && decoded['type'] == focusFloatingWindowType;
  } catch (_) {
    return arguments == focusFloatingWindowType;
  }
}

int? decodeFocusFloatingMainWindowId(String arguments) {
  try {
    final decoded = jsonDecode(arguments);
    if (decoded is Map) {
      final value = decoded['mainWindowId'];
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value);
    }
  } catch (_) {}
  return null;
}
