import 'package:material_ui/material_ui.dart';

class GradientBackground extends StatelessWidget {
  final Widget child;
  const GradientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Scaffold.body 传入的是松约束；显式 expand 才能保证内容短于视口时
    // 渐变背景仍铺满整个可用高度，否则下方会露出 Scaffold 底色。
    return SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    const Color(0xFF0F2027),
                    const Color(0xFF203A43),
                    const Color(0xFF2C5364),
                  ]
                : [const Color(0xFFe3ffe7), const Color(0xFFd9e7ff)],
          ),
        ),
        child: child,
      ),
    );
  }
}
