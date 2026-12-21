/// 原生菜单项描述（非 Windows 平台占位）。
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

bool get supportsNonBlockingNativeTrayMenu => false;

Future<int?> showNonBlockingNativeTrayMenu(List<TrayMenuSpec> items) async =>
    null;
