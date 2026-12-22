import 'package:material_ui/material_ui.dart';

import '../../theme/design_tokens.dart';
import 'glass_container.dart';

/// 玻璃按钮：复用应用现有的 [GlassContainer] 透明组件，保持与页面卡片一致的设计语言。
/// 所有按钮均为透明玻璃拟态，不使用实色/高不透明度强调色填充。
class GlassButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onPressed;
  final bool primary;
  final double height;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.iconWidget,
    this.onPressed,
    this.primary = false,
    this.height = 40,
    this.padding = const EdgeInsets.symmetric(horizontal: 14),
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = primary ? scheme.primary : scheme.onSurface;
    return _GlassButtonSurface(
      onTap: onPressed,
      primary: primary,
      blur: 20,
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
            if (iconWidget != null) ...[
              iconWidget!,
              const SizedBox(width: 7),
            ] else if (icon != null) ...[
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
  final double size;
  final double iconSize;
  final BorderRadius? borderRadius;
  final bool primary;
  final double blur;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.size = 38,
    this.iconSize = 17,
    this.borderRadius,
    this.primary = false,
    this.blur = 20,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = primary ? scheme.primary : scheme.onSurface;
    return _GlassButtonSurface(
      onTap: onPressed,
      primary: primary,
      blur: blur,
      foreground: foreground,
      height: size,
      padding: EdgeInsets.zero,
      semanticLabel: semanticLabel,
      borderRadius: borderRadius ?? DesignTokens.borderRadiusMedium(),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(icon, size: iconSize, color: foreground),
        ),
      ),
    );
  }
}

class _GlassButtonSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool primary;
  final double blur;
  final Color foreground;
  final double height;
  final EdgeInsetsGeometry padding;
  final String semanticLabel;
  final BorderRadius borderRadius;

  const _GlassButtonSurface({
    required this.child,
    required this.onTap,
    required this.primary,
    required this.blur,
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
    final double opacity;
    final Color borderColor;
    if (isDark) {
      opacity = _pressed
          ? 0.06
          : (_hovered
                ? (widget.primary ? 0.18 : 0.14)
                : (widget.primary ? 0.12 : 0.09));
      borderColor = Colors.white.withAlpha(
        _hovered ? (widget.primary ? 110 : 82) : (widget.primary ? 74 : 52),
      );
    } else {
      opacity = _pressed
          ? 0.24
          : (_hovered
                ? (widget.primary ? 0.48 : 0.40)
                : (widget.primary ? 0.40 : 0.30));
      final scheme = Theme.of(context).colorScheme;
      borderColor = widget.primary
          ? scheme.primary.withAlpha(_hovered ? 130 : 88)
          : scheme.outlineVariant.withAlpha(_hovered ? 170 : 115);
    }
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      excludeSemantics: true,
      onTap: _enabled ? widget.onTap : null,
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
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
                color: Colors.white,
                opacity: opacity,
                blur: widget.blur,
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
