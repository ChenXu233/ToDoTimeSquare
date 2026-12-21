import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 原生菜单项描述。
class TrayMenuSpec {
  final String label;
  final bool enabled;
  final bool separator;

  const TrayMenuSpec({
    required this.label,
    this.enabled = true,
    this.separator = false,
  });
}

/// 当前平台是否支持在非 Dart UI 线程上弹出原生托盘菜单。
bool get supportsNonBlockingNativeTrayMenu => Platform.isWindows;

const MethodChannel _trayMenuChannel = MethodChannel(
  'todotimesquare/tray_menu',
);

/// 通过 Windows runner 的平台线程弹出原生菜单，返回选中项下标（取消为 -1）；
/// 无法弹出时返回 null。
///
/// Windows 上由 Dart 直接调用 `TrackPopupMenu` 会让弹出菜单的模态消息循环
/// 阻塞调用线程：如果该线程是 Flutter UI 线程，菜单打开期间所有 Dart 定时器
/// 与帧都会被冻结，计时悬浮窗和主窗口计时看上去就“停住”了。改由 runner 的
/// 原生平台线程负责弹出与消息循环，Dart UI 线程保持自由刷新。
Future<int?> showNonBlockingNativeTrayMenu(List<TrayMenuSpec> items) async {
  if (!Platform.isWindows) return null;
  try {
    final selected = await _trayMenuChannel.invokeMethod<int>('showTrayMenu', {
      'items': [
        for (final item in items)
          <String, Object>{
            'label': item.label,
            'enabled': item.enabled,
            'separator': item.separator,
          },
      ],
    });
    return selected;
  } on MissingPluginException {
    debugPrint('Tray menu channel is unavailable on this build.');
    return null;
  } catch (e) {
    debugPrint('Non-blocking tray menu failed: $e');
    return null;
  }
}
