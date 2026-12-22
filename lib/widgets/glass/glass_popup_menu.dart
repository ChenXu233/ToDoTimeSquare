import 'package:material_ui/material_ui.dart';
import 'glass_container.dart';

class GlassPopupMenuItem<T> extends StatelessWidget {
  final T value;
  final Widget child;
  final VoidCallback? onTap;

  const GlassPopupMenuItem({
    super.key,
    required this.value,
    required this.child,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        if (onTap != null) {
          onTap!();
        }
        Navigator.of(context).pop(value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: child,
      ),
    );
  }
}

/// 弹出玻璃菜单，自动把菜单限制在 Overlay 可视区域内，避免贴边/右下角时溢出屏幕。
Future<T?> showGlassMenu<T>({
  required BuildContext context,
  required Offset position,
  required List<GlassPopupMenuItem<T>> items,
  double? width,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      pageBuilder: (context, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: animation,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                behavior: HitTestBehavior.translucent,
                child: const SizedBox.expand(),
              ),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _GlassMenuPositionDelegate(position: position),
                  child: Material(
                    color: Colors.transparent,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: width ?? 320,
                        maxHeight: MediaQuery.sizeOf(context).height - 16,
                      ),
                      child: GlassContainer(
                        blur: 24,
                        color: isDark ? const Color(0xFF1A232D) : Colors.white,
                        opacity: isDark ? 0.86 : 0.78,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withAlpha(40)
                              : Colors.white.withAlpha(180),
                          width: 1,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: IntrinsicWidth(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: items,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _GlassMenuPositionDelegate extends SingleChildLayoutDelegate {
  final Offset position;

  _GlassMenuPositionDelegate({required this.position});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = constraints.maxWidth.isFinite
        ? constraints.maxWidth - 16
        : double.infinity;
    final maxH = constraints.maxHeight.isFinite
        ? constraints.maxHeight - 16
        : double.infinity;
    return BoxConstraints.loose(
      Size(
        maxW.clamp(80.0, double.infinity),
        maxH.clamp(80.0, double.infinity),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxLeft = (size.width - childSize.width - 8).clamp(
      8.0,
      double.infinity,
    );
    final maxTop = (size.height - childSize.height - 8).clamp(
      8.0,
      double.infinity,
    );
    return Offset(
      position.dx.clamp(8.0, maxLeft).toDouble(),
      position.dy.clamp(8.0, maxTop).toDouble(),
    );
  }

  @override
  bool shouldRelayout(_GlassMenuPositionDelegate oldDelegate) =>
      position != oldDelegate.position;
}
