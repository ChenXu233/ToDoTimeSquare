import 'dart:convert';

/// 应用自绘托盘菜单子窗口的类型与跨窗口通道名。
const String trayMenuWindowType = 'tray_menu';
const String trayMenuControlChannel = 'tray_menu_control';
const String trayMenuEventsChannel = 'tray_menu_events';

/// 跨窗口传递的菜单项描述；不包含回调，只描述展示状态。
class TrayMenuSpec {
  final String label;
  final bool enabled;
  final bool separator;

  const TrayMenuSpec({
    required this.label,
    this.enabled = true,
    this.separator = false,
  });

  Map<String, dynamic> toMap() => <String, dynamic>{
    'label': label,
    'enabled': enabled,
    'separator': separator,
  };

  factory TrayMenuSpec.fromMap(Map<dynamic, dynamic> map) {
    final label = map['label'];
    return TrayMenuSpec(
      label: label is String ? label : '',
      enabled: map['enabled'] != false,
      separator: map['separator'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TrayMenuSpec &&
      other.label == label &&
      other.enabled == enabled &&
      other.separator == separator;

  @override
  int get hashCode => Object.hash(label, enabled, separator);
}

List<TrayMenuSpec> decodeTrayMenuItems(dynamic raw) {
  if (raw is! List) return const <TrayMenuSpec>[];
  final items = <TrayMenuSpec>[];
  for (final entry in raw) {
    if (entry is Map) {
      items.add(TrayMenuSpec.fromMap(entry));
    }
  }
  return List<TrayMenuSpec>.unmodifiable(items);
}

/// 打开自绘菜单时主窗口传给子窗口的完整请求。
class TrayMenuShowRequest {
  final List<TrayMenuSpec> items;
  final bool isDark;
  final String? languageCode;

  const TrayMenuShowRequest({
    required this.items,
    required this.isDark,
    this.languageCode,
  });

  Map<String, dynamic> toMap() => <String, dynamic>{
    'items': <Map<String, dynamic>>[for (final item in items) item.toMap()],
    'isDark': isDark,
    'languageCode': languageCode,
  };

  factory TrayMenuShowRequest.fromMap(Map<dynamic, dynamic> map) {
    final languageCode = map['languageCode'];
    return TrayMenuShowRequest(
      items: decodeTrayMenuItems(map['items']),
      isDark: map['isDark'] == true,
      languageCode: languageCode is String && languageCode.isNotEmpty
          ? languageCode
          : null,
    );
  }
}

/// 主题与语言设置（主窗口构建时读取并缓存，供跨窗口菜单渲染）。
class TrayMenuAppearance {
  final bool isDark;
  final String? languageCode;

  const TrayMenuAppearance({required this.isDark, this.languageCode});
}

/// 主窗口创建托盘菜单子窗口时传入的参数。
String encodeTrayMenuArguments({required int? mainWindowId}) {
  return jsonEncode(<String, dynamic>{
    'type': trayMenuWindowType,
    'mainWindowId': mainWindowId,
  });
}

bool isTrayMenuArguments(String arguments) {
  if (arguments.trim().isEmpty) return false;
  try {
    final decoded = jsonDecode(arguments);
    return decoded is Map && decoded['type'] == trayMenuWindowType;
  } catch (_) {
    return arguments == trayMenuWindowType;
  }
}

int? decodeTrayMenuMainWindowId(String arguments) {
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
