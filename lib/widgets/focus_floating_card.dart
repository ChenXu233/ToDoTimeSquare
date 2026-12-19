import 'dart:ui' show ImageFilter;
import 'package:material_ui/material_ui.dart';
import '../i18n/i18n.dart';
import '../providers/pomodoro_provider.dart';
import 'glass/glass_button.dart';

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

/// 玻璃质感悬浮卡片：同时用于桌面原生透明置顶窗与应用内可拖动悬浮窗。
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

    final primaryText = isDark ? Colors.white : const Color(0xFF0B1F29);
    final secondaryText = isDark
        ? Colors.white.withAlpha(175)
        : const Color(0xFF294552);
    final taskAccent = data.hasBoundTask ? accent : secondaryText;
    final radius = BorderRadius.circular(28);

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
              color: secondaryText.withAlpha(isDark ? 135 : 150),
            ),
            const SizedBox(width: 4),
            Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withAlpha(isDark ? 70 : 55),
                    accent.withAlpha(isDark ? 24 : 16),
                  ],
                ),
                border: Border.all(
                  color: accent.withAlpha(isDark ? 115 : 95),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.picture_in_picture_alt_rounded,
                size: 14,
                color: isDark ? const Color(0xFFB8ECFC) : accent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                i18n.focusFloatingTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: secondaryText,
                ),
              ),
            ),
            GlassIconButton(
              key: const ValueKey('focus-floating-close'),
              icon: Icons.close_rounded,
              onPressed: onClose,
              semanticLabel: i18n.focusFloatingHide,
              size: 28,
              iconSize: 15,
              accent: accent,
              borderRadius: BorderRadius.circular(10),
            ),
          ],
        ),
      ),
    );

    final taskPanel = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(isDark ? 26 : 140),
            Colors.white.withAlpha(isDark ? 8 : 70),
          ],
        ),
        border: Border.all(
          color: Colors.white.withAlpha(isDark ? 38 : 190),
          width: 0.8,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: taskAccent.withAlpha(isDark ? 38 : 28),
              border: Border.all(
                color: taskAccent.withAlpha(isDark ? 85 : 70),
                width: 0.8,
              ),
            ),
            child: Icon(
              data.hasBoundTask
                  ? Icons.task_alt_rounded
                  : Icons.link_off_rounded,
              size: 16,
              color: taskAccent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                      letterSpacing: 0.1,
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
          ),
        ],
      ),
    );

    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withAlpha(isDark ? 52 : 38),
            accent.withAlpha(isDark ? 20 : 14),
          ],
        ),
        border: Border.all(
          color: accent.withAlpha(isDark ? 110 : 90),
          width: 0.8,
        ),
      ),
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
                BoxShadow(color: accent.withAlpha(130), blurRadius: 6),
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
              color: isDark
                  ? Color.lerp(accent, Colors.white, 0.25)!
                  : accent,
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
                      color: Colors.black.withAlpha(isDark ? 90 : 22),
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
                color: isDark
                    ? Colors.white.withAlpha(26)
                    : Colors.black.withAlpha(20),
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
                      Color.lerp(accent, Colors.white, 0.42)!,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withAlpha(130),
                      blurRadius: 8,
                    ),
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
          borderRadius: BorderRadius.circular(14),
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

    // Material 透明容器：提供正常的 Material 文字基准样式，避免脱离 Navigator 时
    // 继承 Flutter 兜底 DefaultTextStyle 的黄色双下划线。
    return Material(
      type: MaterialType.transparency,
      child: Container(
        key: const ValueKey('focus-floating-card'),
        constraints: const BoxConstraints(maxWidth: 336),
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 105 : 42),
              blurRadius: 28,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xDB1A2B34), Color(0xC70B171E)]
                    : const [Color(0xE8FFFFFF), Color(0xC9E8F5FA)],
              ),
              border: Border.all(
                color: Colors.white.withAlpha(isDark ? 58 : 220),
                width: 1,
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -70,
                  right: -44,
                  child: IgnorePointer(
                    child: Container(
                      width: 190,
                      height: 150,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            accent.withAlpha(isDark ? 78 : 46),
                            accent.withAlpha(0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: -58,
                  bottom: -82,
                  child: IgnorePointer(
                    child: Container(
                      width: 170,
                      height: 150,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF5B8CFF).withAlpha(
                              isDark ? 42 : 24,
                            ),
                            const Color(0xFF5B8CFF).withAlpha(0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withAlpha(isDark ? 30 : 96),
                            Colors.white.withAlpha(0),
                          ],
                          stops: const [0.0, 0.42],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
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
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
