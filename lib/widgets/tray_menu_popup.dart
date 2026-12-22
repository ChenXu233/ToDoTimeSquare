import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;

import '../services/tray_menu_protocol.dart';
import 'glass/glass_container.dart';

const double kTrayMenuMinWidth = 208;
const double kTrayMenuMaxWidth = 360;
const double kTrayMenuContainerPadding = 6;
const double kTrayMenuItemHPadding = 12;
const double kTrayMenuActionHeight = 36;
const double kTrayMenuInfoHeight = 32;
const double kTrayMenuSeparatorHeight = 9;
const double kTrayMenuMeasurementSlack = 4;
const double kTrayMenuBorderWidth = 1;
// 预留少量高度吸收原生窗口按物理像素取整带来的逻辑尺寸误差。
const double kTrayMenuSizeSafety = 2;

TextStyle trayMenuActionTextStyle({required bool isDark}) => TextStyle(
  inherit: false,
  color: isDark ? const Color(0xFFF2F5F8) : const Color(0xFF18202A),
  fontSize: 13.5,
  fontWeight: FontWeight.w500,
  height: 1.2,
  letterSpacing: 0,
);

TextStyle trayMenuInfoTextStyle({required bool isDark}) => TextStyle(
  inherit: false,
  color: isDark ? const Color(0xFFB4BFCC) : const Color(0xFF5B6775),
  fontSize: 12.5,
  fontWeight: FontWeight.w500,
  height: 1.2,
  letterSpacing: 0,
);

/// 使用与 [Text] 相同的固定样式单行测量标签宽度，用于在弹出前配置原生窗口的
/// 逻辑尺寸，避免窗口先以默认大小显示再跳变。
Size measureTrayMenuLabel(String label, TextStyle style, {Locale? locale}) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    locale: locale,
  )..layout();
  final size = Size(painter.width, painter.height);
  painter.dispose();
  return size;
}

/// 根据菜单项和标签宽度计算弹出层逻辑尺寸。
Size computeTrayMenuPopupSize(
  List<TrayMenuSpec> items, {
  required double Function(String label, bool isInfo) measureLabel,
}) {
  var maxLabelWidth = 0.0;
  var height =
      kTrayMenuContainerPadding * 2 +
      kTrayMenuBorderWidth * 2 +
      kTrayMenuSizeSafety;
  for (final item in items) {
    if (item.separator) {
      height += kTrayMenuSeparatorHeight;
      continue;
    }
    final isInfo = !item.enabled;
    maxLabelWidth = math.max(maxLabelWidth, measureLabel(item.label, isInfo));
    height += isInfo ? kTrayMenuInfoHeight : kTrayMenuActionHeight;
  }
  final rawWidth =
      maxLabelWidth +
      kTrayMenuItemHPadding * 2 +
      kTrayMenuContainerPadding * 2 +
      kTrayMenuBorderWidth * 2 +
      kTrayMenuMeasurementSlack;
  final width = rawWidth.clamp(kTrayMenuMinWidth, kTrayMenuMaxWidth).toDouble();
  return Size(width.ceilToDouble(), height.ceilToDouble());
}

double _clampAxis(double preferred, double min, double max) {
  if (max < min) return min;
  return preferred.clamp(min, max).toDouble();
}

/// 计算菜单窗口的逻辑矩形：默认以光标为右下角向上弹出，并限制在当前显示器
/// 的工作区内。传入显示器的完整矩形与工作区（不含任务栏/菜单栏）。
Rect computeTrayMenuRect({
  required Offset cursor,
  required Size menuSize,
  required List<Rect> displayBounds,
  required List<Rect> workAreas,
  double margin = 8,
}) {
  if (displayBounds.isEmpty) {
    return Rect.fromLTWH(
      cursor.dx - menuSize.width,
      cursor.dy - menuSize.height,
      menuSize.width,
      menuSize.height,
    );
  }
  var displayIndex = displayBounds.indexWhere((rect) => rect.contains(cursor));
  if (displayIndex < 0) displayIndex = 0;
  var work = displayIndex < workAreas.length
      ? workAreas[displayIndex]
      : Rect.zero;
  if (work.width <= 0 || work.height <= 0) {
    work = displayBounds[displayIndex];
  }
  final availableWidth = work.width - margin * 2;
  final availableHeight = work.height - margin * 2;
  final left = availableWidth >= menuSize.width
      ? _clampAxis(
          cursor.dx - menuSize.width,
          work.left + margin,
          work.right - margin - menuSize.width,
        )
      : work.left + margin;
  final top = availableHeight >= menuSize.height
      ? _clampAxis(
          cursor.dy - menuSize.height,
          work.top + margin,
          work.bottom - margin - menuSize.height,
        )
      : work.top + margin;
  return Rect.fromLTWH(left, top, menuSize.width, menuSize.height);
}

/// 统一自绘托盘菜单：玻璃卡片、信息行置灰、操作行 hover / 键盘导航。
class TrayMenuPopup extends StatefulWidget {
  final List<TrayMenuSpec> items;
  final bool isDark;
  final bool useSystemBackdrop;
  final ValueChanged<int> onSelect;
  final VoidCallback onDismiss;
  final double? width;
  final double? height;
  final double cornerRadius;

  const TrayMenuPopup({
    super.key,
    required this.items,
    required this.isDark,
    this.useSystemBackdrop = false,
    required this.onSelect,
    required this.onDismiss,
    this.width,
    this.height,
    this.cornerRadius = 14,
  });

  @override
  State<TrayMenuPopup> createState() => _TrayMenuPopupState();
}

class _TrayMenuPopupState extends State<TrayMenuPopup> {
  int _keyboardIndex = -1;
  int _hoveredIndex = -1;

  int get _highlightedIndex =>
      _keyboardIndex >= 0 ? _keyboardIndex : _hoveredIndex;

  Iterable<int> get _enabledActionIndices sync* {
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      if (!item.separator && item.enabled) yield i;
    }
  }

  void _moveHighlight(int delta) {
    final enabled = _enabledActionIndices.toList(growable: false);
    if (enabled.isEmpty) return;
    final current = _highlightedIndex;
    final position = enabled.indexOf(current);
    final int nextPosition;
    if (position < 0) {
      nextPosition = delta > 0 ? 0 : enabled.length - 1;
    } else {
      nextPosition = (position + delta) % enabled.length;
    }
    setState(() {
      _keyboardIndex = enabled[nextPosition];
      _hoveredIndex = -1;
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onDismiss();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveHighlight(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveHighlight(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      final index = _highlightedIndex;
      if (index >= 0 && index < widget.items.length) {
        final item = widget.items[index];
        if (!item.separator && item.enabled) {
          widget.onSelect(index);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  void _setHovered(int? index) {
    if (_hoveredIndex == index) return;
    setState(() => _hoveredIndex = index ?? -1);
  }

  Widget _buildRow(int index, TrayMenuSpec item, Locale? locale) {
    if (item.separator) {
      final dividerColor = widget.isDark
          ? Colors.white.withAlpha(34)
          : const Color(0xFF18202A).withAlpha(28);
      return SizedBox(
        key: ValueKey<String>('tray-menu-separator-$index'),
        height: kTrayMenuSeparatorHeight,
        child: Center(
          child: Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            color: dividerColor,
          ),
        ),
      );
    }
    final isInfo = !item.enabled;
    final highlighted = item.enabled && _highlightedIndex == index;
    final textColor = isInfo
        ? trayMenuInfoTextStyle(isDark: widget.isDark).color!
        : trayMenuActionTextStyle(isDark: widget.isDark).color!;
    final hoverColor = widget.isDark
        ? Colors.white.withAlpha(30)
        : const Color(0xFF1F6FEB).withAlpha(22);
    final textStyle =
        (isInfo
                ? trayMenuInfoTextStyle(isDark: widget.isDark)
                : trayMenuActionTextStyle(isDark: widget.isDark))
            .copyWith(
              color: highlighted
                  ? (widget.isDark ? Colors.white : const Color(0xFF0B57D0))
                  : textColor,
            );

    final row = MouseRegion(
      cursor: item.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: item.enabled ? (_) => _setHovered(index) : null,
      onExit: item.enabled
          ? (_) {
              if (_hoveredIndex == index) _setHovered(null);
            }
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: item.enabled ? () => widget.onSelect(index) : null,
        child: Container(
          height: isInfo ? kTrayMenuInfoHeight : kTrayMenuActionHeight,
          padding: const EdgeInsets.symmetric(
            horizontal: kTrayMenuItemHPadding,
          ),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: highlighted ? hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            item.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textScaler: TextScaler.noScaling,
            locale: locale,
            style: textStyle,
          ),
        ),
      ),
    );

    if (item.enabled) {
      return Semantics(
        key: ValueKey<String>('tray-menu-item-$index'),
        button: true,
        enabled: true,
        label: item.label,
        excludeSemantics: true,
        onTap: () => widget.onSelect(index),
        child: row,
      );
    }
    return Semantics(
      key: ValueKey<String>('tray-menu-item-$index'),
      container: true,
      label: item.label,
      excludeSemantics: true,
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final measuredSize = computeTrayMenuPopupSize(
      widget.items,
      measureLabel: (label, isInfo) {
        final style = isInfo
            ? trayMenuInfoTextStyle(isDark: widget.isDark)
            : trayMenuActionTextStyle(isDark: widget.isDark);
        return measureTrayMenuLabel(label, style, locale: locale).width;
      },
    );
    final width = widget.width ?? measuredSize.width;
    final height = widget.height ?? measuredSize.height;
    final panelColor = widget.isDark
        ? const Color(0xFF151A22)
        : const Color(0xFFFAFCFF);
    final panelOpacity = widget.useSystemBackdrop
        ? (widget.isDark ? 0.22 : 0.28)
        : (widget.isDark ? 0.94 : 0.96);
    final borderColor = widget.isDark
        ? Colors.white.withAlpha(36)
        : Colors.white.withAlpha(170);

    return Material(
      color: Colors.transparent,
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: SizedBox(
          width: width,
          height: height,
          child: GlassContainer(
            blur: 0,
            color: panelColor,
            opacity: panelOpacity,
            borderRadius: BorderRadius.circular(widget.cornerRadius),
            border: Border.all(color: borderColor, width: 1),
            padding: const EdgeInsets.symmetric(
              horizontal: kTrayMenuContainerPadding,
              vertical: kTrayMenuContainerPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < widget.items.length; i++)
                  _buildRow(i, widget.items[i], locale),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
