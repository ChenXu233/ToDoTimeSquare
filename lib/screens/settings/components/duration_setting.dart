import 'package:material_ui/material_ui.dart';
import '../../../i18n/i18n.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../widgets/glass/glass_dropdown.dart';

class DurationSetting extends StatelessWidget {
  final String title;
  final int value;
  final ValueChanged<int> onChanged;

  /// Minimum value for slider (default: 1)
  final int minValue;

  /// Maximum value for slider (default: 90)
  final int maxValue;

  final int? sliderSize;

  final bool? showsSlider;

  /// Preset values shown in dropdown for quick selection
  final List<int> presets;

  /// Optional override to force dark-mode appearance. When null, the
  /// current `Theme.of(context)` is used.
  final bool? isDark;

  /// Optional override for text color. When null, a sensible color will be
  /// chosen based on the effective theme (dark => white, light => black).
  final Color? textColor;

  const DurationSetting({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.minValue = 1,
    this.maxValue = 90,
    this.presets = const [5, 10, 15, 20, 25, 30, 45, 60, 75, 90],
    this.isDark,
    this.textColor,
    this.sliderSize,
    this.showsSlider,
  });

  @override
  Widget build(BuildContext context) {
    final sortedPresets = {...presets}.toList()..sort();
    final effectiveIsDark =
        isDark ?? Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final effectiveTextColor =
        textColor ?? (effectiveIsDark ? Colors.white : scheme.onSurface);
    final minText = APPi18n.of(context)!.min;
    final showSlider = showsSlider ?? true;
    final lo = minValue < maxValue ? minValue : maxValue;
    final hi = minValue < maxValue ? maxValue : minValue;
    final double sliderValue = value.toDouble().clamp(lo, hi).toDouble();

    final boxColor = effectiveIsDark ? Colors.black : Colors.white;
    final boxOpacity = effectiveIsDark ? 0.12 : 0.32;
    final borderColor = effectiveIsDark
        ? Colors.white.withAlpha(36)
        : scheme.outlineVariant.withAlpha(110);

    final sliderControl = GlassContainer(
      blur: 0,
      color: boxColor,
      opacity: boxOpacity,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      border: Border.all(color: borderColor, width: 1),
      child: SizedBox(
        height: 40,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbColor: scheme.primary,
            activeTrackColor: scheme.primary,
            inactiveTrackColor: scheme.primary.withAlpha(45),
            overlayColor: scheme.primary.withAlpha(32),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: Slider(
            key: ValueKey('duration_slider_$title'),
            min: minValue.toDouble(),
            max: maxValue.toDouble(),
            divisions: maxValue > minValue ? maxValue - minValue : null,
            value: sliderValue,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
      ),
    );

    final dropdownControl = GlassContainer(
      blur: 0,
      color: boxColor,
      opacity: boxOpacity,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      border: Border.all(color: borderColor, width: 1),
      child: SizedBox(
        height: 40,
        child: GlassDropdownFormField<int>(
          key: ValueKey('duration_dropdown_$title'),
          value: value,
          items: [
            for (final preset in sortedPresets)
              DropdownMenuItem<int>(
                value: preset,
                child: Text('$preset $minText', maxLines: 1, softWrap: false),
              ),
          ],
          // 滑块拖到非预设分钟数时，hint 保证下拉框仍显示实时数值。
          hint: Text('$value $minText', maxLines: 1, softWrap: false),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: effectiveTextColor,
          ),
          icon: Icon(
            Icons.arrow_drop_down_rounded,
            size: 20,
            color: effectiveTextColor.withAlpha(180),
          ),
          onChanged: (selected) {
            if (selected != null && selected != value) onChanged(selected);
          },
          decoration: const InputDecoration(
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          dropdownColor: effectiveIsDark ? AppColors.darkSurface : Colors.white,
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final titleWidget = Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: effectiveTextColor,
          ),
        );
        final maxSliderWidth = (sliderSize ?? 240).toDouble().clamp(
          140.0,
          400.0,
        );
        // 窄屏（如小窗/手机弹窗）改为上下两行：标题+预设在上，全宽滑块在下，避免挤压。
        if (constraints.maxWidth < 430) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: titleWidget),
                  const SizedBox(width: 12),
                  SizedBox(width: 124, child: dropdownControl),
                ],
              ),
              if (showSlider) ...[
                const SizedBox(height: 8),
                SizedBox(height: 44, child: sliderControl),
              ],
            ],
          );
        }
        return Row(
          children: [
            titleWidget,
            const SizedBox(width: 16),
            if (showSlider) ...[
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: 140,
                      maxWidth: maxSliderWidth.toDouble(),
                    ),
                    child: SizedBox(height: 44, child: sliderControl),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            SizedBox(width: 126, child: dropdownControl),
          ],
        );
      },
    );
  }
}
