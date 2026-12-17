import 'package:material_ui/material_ui.dart';

class AppColors {
  // ===== 主色系（可用户自定义）=====
  static const Color primary = Color(0xFF2196F3);
  static const Color primaryDark = Color(0xFF1976D2);
  static const Color primaryLight = Color(0xFF64B5F6);

  // ===== 语义色（重要性）=====
  static const Color importanceHigh = Color(0xFFE53935);
  static const Color importanceMedium = Color(0xFFFFA726);
  static const Color importanceLow = Color(0xFF66BB6A);

  // ===== 排名色=====
  static const Color gold = Color(0xFFFFD700);
  static const Color silver = Color(0xFFC0C0C0);
  static const Color bronze = Color(0xFFCD7F32);

  // ===== 系统色=====
  static const Color closeButtonHover = Color(0xFFD32F2F);
  static const Color closeButtonDown = Color(0xFFB71C1C);
  static const Color success = Color(0xFF4CAF50);
  static const Color darkSurface = Color(0xFF2C2C2C);

  // ===== Glass 背景色=====
  static const Color glassBackground = Color(0x1AFFFFFF);
  static const Color glassBorder = Color(0x33FFFFFF);

  // ===== 辅助方法：生成主色系 =====
  static ColorScheme get lightColorScheme => ColorScheme.fromSeed(
    seedColor: primary,
    brightness: Brightness.light,
  );

  static ColorScheme get darkColorScheme => ColorScheme.fromSeed(
    seedColor: primary,
    brightness: Brightness.dark,
  );
}
