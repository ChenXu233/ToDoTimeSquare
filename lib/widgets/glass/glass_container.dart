import 'dart:ui';
import 'package:material_ui/material_ui.dart';

import '../../theme/design_tokens.dart';

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final Color color;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Border? border;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = 20.0,
    this.opacity = 0.1,
    this.color = Colors.white,
    this.borderRadius,
    this.padding,
    this.margin,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(DesignTokens.radiusLarge);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color.withAlpha(((opacity) * 255).round()),
        borderRadius: radius,
        border:
            border ??
            Border.all(
              color: Colors.white.withAlpha(((0.2) * 255).round()),
              width: 1.0,
            ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withAlpha(((opacity + 0.05) * 255).round()),
            color.withAlpha(((opacity) * 255).round()),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(((0.05) * 255).round()),
            blurRadius: 10,
            spreadRadius: 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: radius,
        // blur <= 0 时跳过高开销的 BackdropFilter（例如背景已由系统亚克力
        // 模糊的原生悬浮窗，或在缩放过程中不需要重复实时模糊的卡片）。
        child: blur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: content,
              )
            : content,
      ),
    );
  }
}
