import 'package:material_ui/material_ui.dart';

/// 玻璃拟态主按钮：半透明渐变玻璃、镜面高光描边、柔和投影与按压缩放。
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
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = accent ?? scheme.primary;
    final foreground = primary ? Colors.white : scheme.onSurface;
    return _GlassButtonSurface(
      onTap: onPressed,
      accent: tint,
      primary: primary,
      height: height,
      padding: padding,
      semanticLabel: semanticLabel ?? label,
      borderRadius: BorderRadius.circular(14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 17,
                color: primary
                    ? Colors.white
                    : (isDark ? Colors.white.withAlpha(225) : scheme.onSurface),
              ),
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
                color: primary ? Colors.white : foreground,
                shadows: primary
                    ? [
                        Shadow(
                          color: Colors.black.withAlpha(isDark ? 70 : 45),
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

/// 玻璃拟态图标按钮，与 [GlassButton] 共用材质与交互态。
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
    this.size = 34,
    this.iconSize = 17,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = accent ?? scheme.primary;
    return _GlassButtonSurface(
      onTap: onPressed,
      accent: tint,
      primary: primary,
      height: size,
      padding: EdgeInsets.zero,
      semanticLabel: semanticLabel,
      borderRadius: borderRadius ?? BorderRadius.circular(size * 0.4),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(
            icon,
            size: iconSize,
            color: primary
                ? Colors.white
                : (isDark
                      ? Colors.white.withAlpha(230)
                      : scheme.onSurface.withAlpha(220)),
          ),
        ),
      ),
    );
  }
}

class _GlassButtonSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color accent;
  final bool primary;
  final double height;
  final EdgeInsetsGeometry padding;
  final String semanticLabel;
  final BorderRadius borderRadius;

  const _GlassButtonSurface({
    required this.child,
    required this.onTap,
    required this.accent,
    required this.primary,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.accent;
    final boost = _hovered ? 18 : 0;

    final Color topColor;
    final Color bottomColor;
    if (widget.primary) {
      final base = isDark ? const Color(0xFF0B181F) : Colors.white;
      topColor = Color.alphaBlend(
        accent.withAlpha((isDark ? 205 : 232) + (_hovered ? 12 : 0)),
        base,
      );
      bottomColor = Color.alphaBlend(
        accent.withAlpha(isDark ? 142 : 188),
        base,
      );
    } else {
      topColor = _pressed
          ? Color.alphaBlend(
              accent.withAlpha(42),
              isDark
                  ? Colors.white.withAlpha(23)
                  : Colors.white.withAlpha(112),
            )
          : isDark
          ? Colors.white.withAlpha(23 + boost)
          : Colors.white.withAlpha(112 + boost);
      bottomColor = _pressed
          ? Color.alphaBlend(
              accent.withAlpha(26),
              isDark
                  ? Colors.white.withAlpha(9)
                  : Colors.white.withAlpha(56),
            )
          : isDark
          ? Colors.white.withAlpha(9 + boost ~/ 2)
          : Colors.white.withAlpha(56 + boost ~/ 2);
    }

    final borderColor = widget.primary
        ? Colors.white.withAlpha(isDark ? 100 : 185)
        : _hovered
        ? Colors.white.withAlpha(isDark ? 86 : 235)
        : isDark
        ? Colors.white.withAlpha(48)
        : Colors.white.withAlpha(215);

    final shadows = widget.primary
        ? [
            BoxShadow(
              color: accent.withAlpha(isDark ? 92 : 78),
              blurRadius: 18,
              spreadRadius: -5,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 64 : 22),
              blurRadius: 10,
              spreadRadius: -4,
              offset: const Offset(0, 3),
            ),
          ]
        : [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 42 : 18),
              blurRadius: 12,
              spreadRadius: -5,
              offset: const Offset(0, 4),
            ),
          ];

    final gloss = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withAlpha(isDark ? 33 : 100),
        Colors.white.withAlpha(0),
      ],
      stops: const [0.0, 0.52],
    );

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
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOut,
                constraints: BoxConstraints(minHeight: widget.height),
                decoration: BoxDecoration(
                  borderRadius: widget.borderRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [topColor, bottomColor],
                  ),
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: shadows,
                ),
                child: ClipRRect(
                  borderRadius: widget.borderRadius,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(gradient: gloss),
                          ),
                        ),
                      ),
                      Padding(
                        padding: widget.padding,
                        child: Center(child: widget.child),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
