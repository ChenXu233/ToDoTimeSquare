import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../providers/pomodoro_provider.dart';
import '../theme/design_tokens.dart';
import 'glass/glass_button.dart';
import 'glass/glass_container.dart';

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

  double get progress {
    if (totalSeconds <= 0) return 0;
    final value = 1 - (remainingSeconds / totalSeconds);
    return value.clamp(0.0, 1.0);
  }

  factory FocusFloatingData.fromPomodoro(PomodoroProvider provider) {
    final isBreak = provider.status == PomodoroStatus.shortBreak;
    final total = isBreak
        ? provider.shortBreakDuration
        : provider.focusDuration;
    return FocusFloatingData(
      isRunning: provider.isRunning,
      isBreak: isBreak,
      isRinging: provider.isRinging,
      remainingSeconds: provider.remainingSeconds < 0
          ? 0
          : provider.remainingSeconds,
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
}

/// 沿用应用现有的玻璃拟态语言（[GlassContainer] + DesignTokens）的专注悬浮卡片。
/// 原生窗口由系统 Acrylic 采样桌面内容，卡片本身保持半透明；
/// Web/移动端应用内悬浮时由 [GlassContainer] 的 BackdropFilter 模糊背后的页面。
class FocusFloatingCard extends StatelessWidget {
  final FocusFloatingData data;
  final VoidCallback? onClose;
  final VoidCallback? onToggleTimer;
  final VoidCallback? onOpenPomodoro;
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;

  const FocusFloatingCard({
    super.key,
    required this.data,
    this.onClose,
    this.onToggleTimer,
    this.onOpenPomodoro,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
  });

  String _formatTime(int seconds) {
    final value = seconds < 0 ? 0 : seconds;
    final minutes = value ~/ 60;
    final secs = value % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final Color accent;
    final String statusLabel;
    if (data.isRinging) {
      accent = const Color(0xFFFF6B6B);
      statusLabel = i18n.focusFloatingStatusFinished;
    } else if (data.isRunning) {
      accent = data.isBreak
          ? const Color(0xFF48D597)
          : (isDark ? const Color(0xFF74D9F5) : scheme.primary);
      statusLabel = data.isBreak
          ? i18n.focusFloatingStatusBreak
          : i18n.focusFloatingStatusFocusing;
    } else if (data.remainingSeconds <= 0) {
      accent = const Color(0xFFFF6B6B);
      statusLabel = i18n.focusFloatingStatusFinished;
    } else if (data.remainingSeconds < data.totalSeconds) {
      accent = const Color(0xFFFFB454);
      statusLabel = i18n.focusFloatingStatusPaused;
    } else {
      accent = isDark ? const Color(0xFF74D9F5) : scheme.primary;
      statusLabel = i18n.focusFloatingStatusReady;
    }

    final String toggleLabel;
    final IconData toggleIcon;
    if (data.isRinging) {
      toggleLabel = i18n.focusFloatingStopPrompt;
      toggleIcon = Icons.stop_circle_outlined;
    } else if (data.isRunning) {
      toggleLabel = i18n.focusFloatingPause;
      toggleIcon = Icons.pause_rounded;
    } else if (data.remainingSeconds > 0 &&
        data.remainingSeconds < data.totalSeconds) {
      toggleLabel = i18n.focusFloatingResume;
      toggleIcon = Icons.play_arrow_rounded;
    } else {
      toggleLabel = i18n.focusFloatingStart;
      toggleIcon = Icons.play_arrow_rounded;
    }

    final primaryText = isDark ? Colors.white : const Color(0xFF10242C);
    final secondaryText = isDark
        ? Colors.white.withAlpha(180)
        : const Color(0xFF36505C);
    final taskAccent = data.hasBoundTask ? accent : secondaryText;

    final header = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onPanStart,
      onPanUpdate: onPanUpdate,
      onPanEnd: onPanEnd,
      child: MouseRegion(
        cursor: (onPanStart != null || onPanUpdate != null)
            ? SystemMouseCursors.move
            : SystemMouseCursors.basic,
        child: Row(
          children: [
            Icon(
              Icons.drag_indicator_rounded,
              size: 17,
              color: secondaryText.withAlpha(isDark ? 140 : 150),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.picture_in_picture_alt_rounded,
              size: 16,
              color: isDark ? const Color(0xFF9EE8FA) : accent,
            ),
            const SizedBox(width: 7),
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
            GlassIconButton(
              key: const ValueKey('focus-floating-close'),
              icon: Icons.close_rounded,
              onPressed: onClose,
              semanticLabel: i18n.focusFloatingHide,
              accent: accent,
              size: 30,
              iconSize: 16,
              borderRadius: BorderRadius.circular(DesignTokens.radiusSmall + 2),
            ),
          ],
        ),
      ),
    );

    final taskPanel = GlassContainer(
      color: isDark ? Colors.white : Colors.black,
      opacity: isDark ? 0.065 : 0.05,
      blur: 10,
      borderRadius: DesignTokens.borderRadiusMedium(),
      border: Border.all(
        color: isDark
            ? Colors.white.withAlpha(30)
            : const Color(0x1A0B2833),
        width: 0.8,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GlassContainer(
            color: taskAccent,
            opacity: isDark ? 0.14 : 0.12,
            blur: 8,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: taskAccent.withAlpha(isDark ? 76 : 70),
              width: 0.8,
            ),
            padding: EdgeInsets.zero,
            child: SizedBox(
              width: 30,
              height: 30,
              child: Icon(
                data.hasBoundTask
                    ? Icons.task_alt_rounded
                    : Icons.link_off_rounded,
                size: 16,
                color: taskAccent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  data.hasBoundTask
                      ? data.taskTitle!.trim()
                      : i18n.focusFloatingNoTask,
                  key: const ValueKey('focus-floating-task-title'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: data.hasBoundTask ? primaryText : secondaryText,
                  ),
                ),
                if (!data.hasBoundTask) ...[
                  const SizedBox(height: 3),
                  Text(
                    i18n.focusFloatingNoTaskHint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.8,
                      height: 1.25,
                      color: secondaryText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final statusPill = GlassContainer(
      color: accent,
      opacity: isDark ? 0.16 : 0.14,
      blur: 8,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: accent.withAlpha(isDark ? 105 : 85),
        width: 0.8,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent,
              boxShadow: [
                BoxShadow(color: accent.withAlpha(120), blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            statusLabel,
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

    final timerRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                _formatTime(data.remainingSeconds),
                key: const ValueKey('focus-floating-time'),
                style: TextStyle(
                  fontSize: 36,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: primaryText,
                  shadows: [
                    Shadow(
                      color: Colors.black.withAlpha(isDark ? 90 : 24),
                      blurRadius: 12,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        statusPill,
      ],
    );

    final progressBar = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 5,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: primaryText.withAlpha(isDark ? 24 : 20),
              ),
            ),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: data.progress.clamp(0.0, 1.0),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    colors: [
                      accent,
                      Color.lerp(accent, Colors.white, 0.38)!,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(color: accent.withAlpha(120), blurRadius: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final actionRow = Row(
      children: [
        GlassIconButton(
          key: const ValueKey('focus-floating-open'),
          icon: Icons.open_in_new_rounded,
          onPressed: onOpenPomodoro,
          semanticLabel: i18n.focusFloatingOpenPomodoro,
          accent: accent,
          size: 40,
          iconSize: 17,
          borderRadius: DesignTokens.borderRadiusMedium(),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GlassButton(
            key: const ValueKey('focus-floating-toggle'),
            label: toggleLabel,
            icon: toggleIcon,
            onPressed: onToggleTimer,
            accent: accent,
            primary: true,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
        ),
      ],
    );

    return Material(
      type: MaterialType.transparency,
      child: GlassContainer(
        key: const ValueKey('focus-floating-card'),
        color: isDark ? Colors.black : Colors.white,
        opacity: isDark ? 0.26 : 0.48,
        blur: 20,
        borderRadius: BorderRadius.circular(DesignTokens.radiusLarge),
        border: Border.all(
          color: Colors.white.withAlpha(isDark ? 46 : 205),
          width: 1,
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 10),
            taskPanel,
            const SizedBox(height: 12),
            timerRow,
            const SizedBox(height: 10),
            progressBar,
            const SizedBox(height: 12),
            actionRow,
          ],
        ),
      ),
    );
  }
}
