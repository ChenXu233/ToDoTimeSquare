import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../providers/pomodoro_provider.dart';
import '../theme/design_tokens.dart';
import 'glass/glass_button.dart';
import 'glass/glass_container.dart';

/// 悬浮窗紧凑形态的边长，同时也是拖拽缩放时的最小边长（逻辑像素）。
const double kFocusFloatingCompactSize = 132.0;

/// 悬浮窗可拖拽缩放到的最大边长（逻辑像素）。
const double kFocusFloatingMaxSize = 560.0;

/// 达到该尺寸后，悬浮窗从紧凑方形切换为展示标题/任务/状态的扩展布局。
const double kFocusFloatingExpandedWidth = 220.0;
const double kFocusFloatingExpandedHeight = 168.0;

/// 悬浮窗展示所需的专注状态快照。
class FocusFloatingData {
  final bool isRunning;
  final bool isBreak;
  final bool isRinging;
  final int remainingSeconds;
  final int totalSeconds;
  final String? taskTitle;
  final String? languageCode;
  final bool isDark;

  const FocusFloatingData({
    required this.isRunning,
    required this.isBreak,
    required this.isRinging,
    required this.remainingSeconds,
    required this.totalSeconds,
    this.taskTitle,
    this.languageCode,
    this.isDark = false,
  });

  bool get hasBoundTask => taskTitle != null && taskTitle!.trim().isNotEmpty;

  bool get inProgress =>
      totalSeconds > 0 && remainingSeconds < totalSeconds;

  double get progress {
    if (totalSeconds <= 0) return 0;
    final value = 1 - (remainingSeconds / totalSeconds);
    return value.clamp(0.0, 1.0);
  }

  factory FocusFloatingData.fromPomodoro(PomodoroProvider provider) {
    final isBreak = provider.status == PomodoroStatus.shortBreak;
    final total = isBreak ? provider.shortBreakDuration : provider.focusDuration;
    return FocusFloatingData(
      isRunning: provider.isRunning,
      isBreak: isBreak,
      isRinging: provider.isRinging,
      remainingSeconds:
          provider.remainingSeconds < 0 ? 0 : provider.remainingSeconds,
      totalSeconds: total,
      taskTitle: provider.currentTaskTitle,
    );
  }

  factory FocusFloatingData.fromMap(Map<dynamic, dynamic> map) {
    int readInt(String key, int fallback) {
      final value = map[key];
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value) ?? fallback;
      return fallback;
    }

    bool readBool(String key) => map[key] == true;
    final title = map['taskTitle'];
    final locale = map['languageCode'];
    return FocusFloatingData(
      isRunning: readBool('isRunning'),
      isBreak: readBool('isBreak'),
      isRinging: readBool('isRinging'),
      remainingSeconds: readInt('remainingSeconds', 0),
      totalSeconds: readInt('totalSeconds', 0),
      taskTitle: title is String && title.trim().isNotEmpty ? title : null,
      languageCode: locale is String && locale.isNotEmpty ? locale : null,
      isDark: readBool('isDark'),
    );
  }

  Map<String, dynamic> toMap() => {
    'isRunning': isRunning,
    'isBreak': isBreak,
    'isRinging': isRinging,
    'remainingSeconds': remainingSeconds,
    'totalSeconds': totalSeconds,
    'taskTitle': taskTitle,
    'languageCode': languageCode,
    'isDark': isDark,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FocusFloatingData &&
        other.isRunning == isRunning &&
        other.isBreak == isBreak &&
        other.isRinging == isRinging &&
        other.remainingSeconds == remainingSeconds &&
        other.totalSeconds == totalSeconds &&
        other.taskTitle == taskTitle &&
        other.languageCode == languageCode &&
        other.isDark == isDark;
  }

  @override
  int get hashCode => Object.hash(
    isRunning,
    isBreak,
    isRinging,
    remainingSeconds,
    totalSeconds,
    taskTitle,
    languageCode,
    isDark,
  );
}

/// 把秒数格式化成悬浮窗上的 mm:ss 文本。
String formatFocusFloatingTime(int seconds) {
  final value = seconds < 0 ? 0 : seconds;
  final minutes = value ~/ 60;
  final secs = value % 60;
  return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

/// 悬浮窗/托盘菜单共用的状态文案。紧凑模式下不会展示，扩展模式与菜单里才出现。
String focusFloatingStatusLabel(FocusFloatingData data, APPi18n i18n) {
  if (data.isRinging) return i18n.focusFloatingStatusFinished;
  if (data.isRunning) {
    return data.isBreak
        ? i18n.focusFloatingStatusBreak
        : i18n.focusFloatingStatusFocusing;
  }
  if (data.remainingSeconds <= 0) return i18n.focusFloatingStatusFinished;
  if (data.inProgress) return i18n.focusFloatingStatusPaused;
  return i18n.focusFloatingStatusReady;
}

/// 悬浮窗/托盘菜单共用的主操作文案（继续、暂停、开始、停止提示）。
String focusFloatingToggleLabel(FocusFloatingData data, APPi18n i18n) {
  if (data.isRinging) return i18n.focusFloatingStopPrompt;
  if (data.isRunning) return i18n.focusFloatingPause;
  if (data.inProgress) return i18n.focusFloatingResume;
  return i18n.focusFloatingStart;
}

/// 只靠图标表达的主操作：播放=开始/继续，暂停=暂停中，停止=时间到。
IconData focusFloatingToggleIcon(FocusFloatingData data) {
  if (data.isRinging) return Icons.stop_circle_outlined;
  if (data.isRunning) return Icons.pause_rounded;
  return Icons.play_arrow_rounded;
}

Color focusFloatingAccent(
  FocusFloatingData data, {
  required bool isDark,
  required ColorScheme scheme,
}) {
  if (data.isRinging) return const Color(0xFFFF6B6B);
  if (data.isRunning) {
    return data.isBreak
        ? const Color(0xFF48D597)
        : (isDark ? const Color(0xFF74D9F5) : scheme.primary);
  }
  if (data.remainingSeconds <= 0) return const Color(0xFFFF6B6B);
  if (data.inProgress) return const Color(0xFFFFB454);
  return isDark ? const Color(0xFF74D9F5) : scheme.primary;
}

/// 沿用应用现有玻璃拟态语言的专注悬浮卡片。
///
/// 默认是仅有倒计时与两个等大图标按钮的紧凑方形：不显示标题、logo、状态文案
/// 和拖拽圆点。窗口被放大到阈值后，[FocusFloatingCard] 会自适应展示标题、
/// 状态、任务等更丰富的内容。
class FocusFloatingCard extends StatelessWidget {
  final FocusFloatingData data;
  final VoidCallback? onClose;
  final VoidCallback? onToggleTimer;
  final VoidCallback? onOpenPomodoro;
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;
  final GestureDragStartCallback? onResizeStart;
  final GestureDragUpdateCallback? onResizeUpdate;
  final GestureDragEndCallback? onResizeEnd;

  /// 玻璃层使用的背景模糊半径。原生悬浮窗已由系统亚克力负责模糊，传 0 可
  /// 跳过多层 BackdropFilter，缩放时更顺滑。
  final double backdropBlur;

  /// 卡片外层圆角；原生窗口下由宿主传入 DWM 实际生效的圆角半径，避免露底。
  final double cornerRadius;

  /// 可选的外层玻璃不透明度覆盖（例如原生亚克力不可用时提高不透明度保证可读）。
  final double? surfaceOpacity;

  const FocusFloatingCard({
    super.key,
    required this.data,
    this.onClose,
    this.onToggleTimer,
    this.onOpenPomodoro,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
    this.onResizeStart,
    this.onResizeUpdate,
    this.onResizeEnd,
    this.backdropBlur = 20,
    this.cornerRadius = DesignTokens.radiusSmall,
    this.surfaceOpacity,
  });

  bool get _draggable =>
      onPanStart != null || onPanUpdate != null || onPanEnd != null;

  bool get _resizable =>
      onResizeStart != null || onResizeUpdate != null || onResizeEnd != null;

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = focusFloatingAccent(data, isDark: isDark, scheme: scheme);
    final primaryText = isDark ? Colors.white : const Color(0xFF10242C);
    final secondaryText = isDark
        ? Colors.white.withAlpha(180)
        : const Color(0xFF36505C);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight;
        final expanded = bounded &&
            constraints.maxWidth >= kFocusFloatingExpandedWidth &&
            constraints.maxHeight >= kFocusFloatingExpandedHeight;
        Widget? surface;
        if (!bounded) {
          // 无界约束（例如未放进布局容器的测试/预览）时退回默认紧凑方形。
          surface = SizedBox(
            width: kFocusFloatingCompactSize,
            height: kFocusFloatingCompactSize,
            child: _buildSurface(
              context,
              i18n: i18n,
              expanded: false,
              constraints: const BoxConstraints.tightFor(
                width: kFocusFloatingCompactSize,
                height: kFocusFloatingCompactSize,
              ),
              accent: accent,
              primaryText: primaryText,
              secondaryText: secondaryText,
              isDark: isDark,
            ),
          );
          surface = Center(child: surface);
        } else {
          surface = _buildSurface(
            context,
            i18n: i18n,
            expanded: expanded,
            constraints: constraints,
            accent: accent,
            primaryText: primaryText,
            secondaryText: secondaryText,
            isDark: isDark,
          );
        }
        if (!_draggable) return surface;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: onPanStart,
          onPanUpdate: onPanUpdate,
          onPanEnd: onPanEnd,
          child: surface,
        );
      },
    );
  }

  Widget _buildSurface(
    BuildContext context, {
    required APPi18n i18n,
    required bool expanded,
    required BoxConstraints constraints,
    required Color accent,
    required Color primaryText,
    required Color secondaryText,
    required bool isDark,
  }) {
    final body = Stack(
      fit: StackFit.expand,
      children: [
        if (expanded)
          _buildExpanded(
            context,
            i18n: i18n,
            constraints: constraints,
            accent: accent,
            primaryText: primaryText,
            secondaryText: secondaryText,
            isDark: isDark,
          )
        else
          _buildCompact(
            i18n: i18n,
            accent: accent,
            primaryText: primaryText,
            isDark: isDark,
          ),
        if (_resizable)
          Positioned(
            right: 4,
            bottom: 4,
            child: _ResizeGrip(
              label: i18n.focusFloatingResize,
              color: secondaryText.withAlpha(isDark ? 140 : 110),
              onStart: onResizeStart,
              onUpdate: onResizeUpdate,
              onEnd: onResizeEnd,
            ),
          ),
      ],
    );

    return Material(
      type: MaterialType.transparency,
      child: GlassContainer(
        key: const ValueKey('focus-floating-card'),
        color: isDark ? Colors.black : Colors.white,
        opacity: surfaceOpacity ?? (isDark ? 0.20 : 0.28),
        blur: backdropBlur,
        // 与原生窗口外轮廓圆角一致，避免裁剪与卡片圆角错位露出外圈底色。
        borderRadius: BorderRadius.circular(cornerRadius),
        border: Border.all(
          color: isDark ? Colors.white.withAlpha(44) : Colors.white.withAlpha(165),
          width: 1,
        ),
        padding: EdgeInsets.zero,
        child: body,
      ),
    );
  }

  Widget _buildCompact({
    required APPi18n i18n,
    required Color accent,
    required Color primaryText,
    required bool isDark,
  }) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _timerText(
                      fontSize: 30,
                      primaryText: primaryText,
                      isDark: isDark,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _progressBar(accent, primaryText, isDark),
              const SizedBox(height: 10),
              _actionRow(i18n: i18n, size: 38),
            ],
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: _closeButton(i18n: i18n, size: 22, iconSize: 12),
        ),
      ],
    );
  }

  Widget _buildExpanded(
    BuildContext context, {
    required APPi18n i18n,
    required BoxConstraints constraints,
    required Color accent,
    required Color primaryText,
    required Color secondaryText,
    required bool isDark,
  }) {
    final showTask = constraints.maxHeight >= 212 &&
        constraints.maxWidth >= kFocusFloatingExpandedWidth;
    final showStatus = constraints.maxWidth >= 246;
    final statusLabel = focusFloatingStatusLabel(data, i18n);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.picture_in_picture_alt_rounded,
                size: 15,
                color: isDark ? const Color(0xFF9EE8FA) : accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  i18n.focusFloatingTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: secondaryText,
                  ),
                ),
              ),
              _closeButton(i18n: i18n, size: 26, iconSize: 14),
            ],
          ),
          if (showTask) ...[
            const SizedBox(height: 8),
            data.hasBoundTask
                ? _taskPanel(
                    i18n: i18n,
                    accent: accent,
                    primaryText: primaryText,
                    isDark: isDark,
                  )
                : _unboundTaskPanel(
                    i18n: i18n,
                    accent: accent,
                    secondaryText: secondaryText,
                    isDark: isDark,
                  ),
          ],
          const SizedBox(height: 6),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _timerText(
                        fontSize: 46,
                        primaryText: primaryText,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),
                if (showStatus) ...[
                  const SizedBox(width: 8),
                  _statusPill(
                    label: statusLabel,
                    accent: accent,
                    isDark: isDark,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          _progressBar(accent, primaryText, isDark),
          const SizedBox(height: 10),
          _actionRow(i18n: i18n, size: 40),
        ],
      ),
    );
  }

  Widget _timerText({
    required double fontSize,
    required Color primaryText,
    required bool isDark,
  }) {
    return Text(
      formatFocusFloatingTime(data.remainingSeconds),
      key: const ValueKey('focus-floating-time'),
      style: TextStyle(
        fontSize: fontSize,
        height: 1,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: primaryText,
        shadows: [
          Shadow(
            color: Colors.black.withAlpha(isDark ? 70 : 16),
            blurRadius: 10,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }

  Widget _progressBar(Color accent, Color primaryText, bool isDark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 4,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: primaryText.withAlpha(isDark ? 24 : 20)),
            ),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: data.progress.clamp(0.0, 1.0),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    colors: [accent, Color.lerp(accent, Colors.white, 0.38)!],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionRow({required APPi18n i18n, required double size}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GlassIconButton(
          key: const ValueKey('focus-floating-open'),
          icon: Icons.open_in_new_rounded,
          onPressed: onOpenPomodoro,
          semanticLabel: i18n.focusFloatingOpenPomodoro,
          size: size,
          iconSize: size * 0.45,
          borderRadius: DesignTokens.borderRadiusMedium(),
          blur: backdropBlur,
        ),
        const SizedBox(width: 10),
        GlassIconButton(
          key: const ValueKey('focus-floating-toggle'),
          icon: focusFloatingToggleIcon(data),
          onPressed: onToggleTimer,
          semanticLabel: focusFloatingToggleLabel(data, i18n),
          size: size,
          iconSize: size * 0.5,
          borderRadius: DesignTokens.borderRadiusMedium(),
          primary: true,
          blur: backdropBlur,
        ),
      ],
    );
  }

  Widget _closeButton({
    required APPi18n i18n,
    required double size,
    required double iconSize,
  }) {
    return GlassIconButton(
      key: const ValueKey('focus-floating-close'),
      icon: Icons.close_rounded,
      onPressed: onClose,
      semanticLabel: i18n.focusFloatingHide,
      size: size,
      iconSize: iconSize,
      borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
      blur: backdropBlur,
    );
  }

  Widget _taskPanel({
    required APPi18n i18n,
    required Color accent,
    required Color primaryText,
    required bool isDark,
  }) {
    return GlassContainer(
      color: isDark ? Colors.white : Colors.black,
      opacity: isDark ? 0.05 : 0.04,
      blur: backdropBlur,
      borderRadius: DesignTokens.borderRadiusMedium(),
      border: Border.all(
        color: isDark ? Colors.white.withAlpha(28) : const Color(0x180B2833),
        width: 0.8,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GlassContainer(
            color: accent,
            opacity: isDark ? 0.12 : 0.10,
            blur: backdropBlur,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: accent.withAlpha(isDark ? 70 : 64),
              width: 0.8,
            ),
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: 28,
              height: 28,
              child: Icon(Icons.task_alt_rounded, size: 15, color: accent),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              (data.taskTitle ?? '').trim(),
              key: const ValueKey('focus-floating-task-title'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _unboundTaskPanel({
    required APPi18n i18n,
    required Color accent,
    required Color secondaryText,
    required bool isDark,
  }) {
    return GlassContainer(
      color: isDark ? Colors.white : Colors.black,
      opacity: isDark ? 0.05 : 0.04,
      blur: backdropBlur,
      borderRadius: DesignTokens.borderRadiusMedium(),
      border: Border.all(
        color: isDark ? Colors.white.withAlpha(28) : const Color(0x180B2833),
        width: 0.8,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          Icon(Icons.task_alt_rounded, size: 15, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              i18n.focusFloatingNoTask,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill({
    required String label,
    required Color accent,
    required bool isDark,
  }) {
    return GlassContainer(
      color: accent,
      opacity: isDark ? 0.12 : 0.10,
      blur: backdropBlur,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: accent.withAlpha(isDark ? 95 : 80),
        width: 0.8,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            key: const ValueKey('focus-floating-status'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: isDark ? Color.lerp(accent, Colors.white, 0.25)! : accent,
            ),
          ),
        ],
      ),
    );
  }
}

/// 右下角的拖拽缩放角标。只在宿主提供 resize 回调时出现。
class _ResizeGrip extends StatelessWidget {
  final String label;
  final Color color;
  final GestureDragStartCallback? onStart;
  final GestureDragUpdateCallback? onUpdate;
  final GestureDragEndCallback? onEnd;

  const _ResizeGrip({
    required this.label,
    required this.color,
    this.onStart,
    this.onUpdate,
    this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Tooltip(
        message: label,
        waitDuration: const Duration(milliseconds: 600),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: onStart,
            onPanUpdate: onUpdate,
            onPanEnd: onEnd,
            child: SizedBox(
              width: 20,
              height: 20,
              child: CustomPaint(painter: _ResizeGripPainter(color)),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResizeGripPainter extends CustomPainter {
  final Color color;

  const _ResizeGripPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    canvas.drawLine(Offset(w - 3, h - 3), Offset(w - 3, h - 3), paint);
    canvas.drawLine(Offset(w - 3, h - 7), Offset(w - 7, h - 3), paint);
    canvas.drawLine(Offset(w - 3, h - 11), Offset(w - 11, h - 3), paint);
  }

  @override
  bool shouldRepaint(covariant _ResizeGripPainter oldDelegate) =>
      oldDelegate.color != color;
}
