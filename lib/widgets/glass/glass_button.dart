import 'package:material_ui/material_ui.dart';

import '../../theme/design_tokens.dart';
import 'glass_container.dart';

/// 玻璃按钮：复用应用现有的 [GlassContainer] 透明组件，保持与页面卡片一致的设计语言。
class GlassButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? accent;
  final bool primary;
  final double height;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.accent,
    this.primary = false,
    this.height = 40,
    this.padding = const EdgeInsets.symmetric(horizontal: 14),
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = accent ?? scheme.primary;
    final isDarkAccent = ThemeData.estimateBrightnessForColor(base) == Brightness.dark;
    final foreground = primary
        ? (isDarkAccent ? Colors.white : const Color(0xFF06232C))
        : scheme.onSurface;
    return _GlassButtonSurface(
      onTap: onPressed,
      accent: base,
      primary: primary,
      foreground: foreground,
      height: height,
      padding: padding,
      semanticLabel: semanticLabel ?? label,
      borderRadius: DesignTokens.borderRadiusMedium(),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: 7),
            ],
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
                color: foreground,
                shadows: primary
                    ? [
                        Shadow(
                          color: Colors.black.withAlpha(isDarkAccent ? 80 : 22),
                          blurRadius: 8,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 玻璃图标按钮：同样基于 [GlassContainer]，用于打开番茄钟与关闭悬浮窗。
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final Color? accent;
  final bool primary;
  final double size;
  final double iconSize;
  final BorderRadius? borderRadius;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.accent,
    this.primary = false,
    this.size = 38,
    this.iconSize = 17,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = accent ?? scheme.primary;
    final isDarkAccent = ThemeData.estimateBrightnessForColor(base) == Brightness.dark;
    final foreground = primary
        ? (isDarkAccent ? Colors.white : const Color(0xFF06232C))
        : scheme.onSurface;
    return _GlassButtonSurface(
      onTap: onPressed,
      accent: base,
      primary: primary,
      foreground: foreground,
      height: size,
      padding: EdgeInsets.zero,
      semanticLabel: semanticLabel,
      borderRadius: borderRadius ?? DesignTokens.borderRadiusMedium(),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: Icon(icon, size: iconSize, color: foreground)),
      ),
    );
  }
}

class _GlassButtonSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color accent;
  final bool primary;
  final Color foreground;
  final double height;
  final EdgeInsetsGeometry padding;
  final String semanticLabel;
  final BorderRadius borderRadius;

  const _GlassButtonSurface({
    required this.child,
    required this.onTap,
    required this.accent,
    required this.primary,
    required this.foreground,
    required this.height,
    required this.padding,
    required this.semanticLabel,
    required this.borderRadius,
  });

  @override
  State<_GlassButtonSurface> createState() => _GlassButtonSurfaceState();
}

class _GlassButtonSurfaceState extends State<_GlassButtonSurface> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _enabled => widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color glassColor;
    final double opacity;
    final Color borderColor;
    if (widget.primary) {
      glassColor = widget.accent;
      opacity = isDark
          ? (_hovered ? 0.86 : 0.78)
          : (_hovered ? 0.92 : 0.84);
      borderColor = Colors.white.withAlpha(isDark ? 96 : 160);
    } else {
      glassColor = Colors.white;
      opacity = isDark
          ? (_pressed ? 0.06 : (_hovered ? 0.18 : 0.11))
          : (_pressed ? 0.28 : (_hovered ? 0.48 : 0.34));
      borderColor = Colors.white.withAlpha(
        isDark ? (_hovered ? 70 : 42) : (_hovered ? 235 : 190),
      );
    }
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      excludeSemantics: true,
      onTap: _enabled ? widget.onTap : null,
      child: MouseRegion(
        cursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: _enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: _enabled ? (_) => setState(() => _hovered = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          child: AnimatedScale(
            scale: _pressed ? 0.965 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: _enabled ? 1.0 : 0.42,
              duration: const Duration(milliseconds: 160),
              child: GlassContainer(
                color: glassColor,
                opacity: opacity,
                blur: 12,
                borderRadius: widget.borderRadius,
                border: Border.all(color: borderColor, width: 1),
                padding: widget.padding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: widget.height),
                  child: Center(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
