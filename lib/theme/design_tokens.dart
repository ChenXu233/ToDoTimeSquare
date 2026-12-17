import 'package:material_ui/material_ui.dart';

class DesignTokens {
  // ===== 圆角 - 4 档 =====
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 20.0;
  static const double radiusXLarge = 24.0;

  // ===== 间距 - 基于 8px 网格 =====
  static const double spacingXs = 8.0;
  static const double spacingSm = 12.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;

  // ===== 图标 - 3 档 =====
  static const double iconSizeSmall = 16.0;
  static const double iconSizeMedium = 20.0;
  static const double iconSizeLarge = 24.0;

  // ===== 动画时长 =====
  static const Duration durationShort = Duration(milliseconds: 200);
  static const Duration durationMedium = Duration(milliseconds: 300);
  static const Duration durationLong = Duration(milliseconds: 400);

  // ===== 透明度辅助 =====
  static Color alpha(Color color, double value) =>
      color.withValues(alpha: value);

  // ===== 常用圆角 BorderRadius =====
  static BorderRadius borderRadiusSmall() =>
      BorderRadius.circular(radiusSmall);
  static BorderRadius borderRadiusMedium() =>
      BorderRadius.circular(radiusMedium);
  static BorderRadius borderRadiusLarge() =>
      BorderRadius.circular(radiusLarge);
  static BorderRadius borderRadiusXLarge() =>
      BorderRadius.circular(radiusXLarge);

  // ===== 常用 EdgeInsets =====
  static const EdgeInsets paddingXs = EdgeInsets.all(spacingXs);
  static const EdgeInsets paddingSm = EdgeInsets.all(spacingSm);
  static const EdgeInsets paddingMd = EdgeInsets.all(spacingMd);
  static const EdgeInsets paddingLg = EdgeInsets.all(spacingLg);
}
