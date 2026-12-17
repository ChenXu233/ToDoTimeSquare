import 'package:material_ui/material_ui.dart';
import '../../../theme/design_tokens.dart';
import '../../../widgets/glass/glass_container.dart';

/// 统计页统一玻璃面板：统一圆角、内边距与边框，桌面/移动保持一致。
class StatsGlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const StatsGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DesignTokens.spacingLg),
    this.radius = DesignTokens.radiusXLarge,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return GlassContainer(
      color: isDark ? scheme.surface : Colors.white,
      opacity: isDark ? 0.14 : 0.34,
      blur: 18,
      borderRadius: BorderRadius.circular(radius),
      padding: padding,
      border: Border.all(
        color: scheme.outlineVariant.withAlpha(isDark ? 70 : 90),
        width: 1,
      ),
      child: child,
    );
  }
}
