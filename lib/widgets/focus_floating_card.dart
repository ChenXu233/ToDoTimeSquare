import 'package:material_ui/material_ui.dart';
import '../i18n/i18n.dart';
import '../providers/pomodoro_provider.dart';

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

/// 可复用悬浮卡片：同时用于桌面原生置顶悬浮窗与应用内可拖动悬浮窗。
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
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color accent;
    final String statusLabel;
    if (data.isRinging) {
      accent = Colors.redAccent;
      statusLabel = i18n.focusFloatingStatusFinished;
    } else if (data.isRunning) {
      accent = data.isBreak ? const Color(0xFF2E9E6B) : scheme.primary;
      statusLabel = data.isBreak
          ? i18n.focusFloatingStatusBreak
          : i18n.focusFloatingStatusFocusing;
    } else if (data.remainingSeconds <= 0) {
      accent = Colors.redAccent;
      statusLabel = i18n.focusFloatingStatusFinished;
    } else if (data.remainingSeconds < data.totalSeconds) {
      accent = Colors.orange;
      statusLabel = i18n.focusFloatingStatusPaused;
    } else {
      accent = scheme.primary;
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

    final cardBackground = Color.alphaBlend(
      accent.withAlpha(isDark ? 26 : 16),
      isDark ? const Color(0xFF17232B) : Colors.white,
    );
    final draggableHeader = GestureDetector(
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
              size: 18,
              color: scheme.onSurfaceVariant.withAlpha(170),
            ),
            const SizedBox(width: 2),
            Icon(Icons.picture_in_picture_alt_rounded, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                i18n.focusFloatingTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            SizedBox(
              width: 28,
              height: 28,
              child: IconButton(
                key: const ValueKey('focus-floating-close'),
                padding: EdgeInsets.zero,
                iconSize: 17,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      key: const ValueKey('focus-floating-card'),
      constraints: const BoxConstraints(maxWidth: 316),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withAlpha(130), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 90 : 36),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            draggableHeader,
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withAlpha(isDark ? 95 : 130),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      data.hasBoundTask
                          ? Icons.task_alt_rounded
                          : Icons.link_off_rounded,
                      size: 17,
                      color: data.hasBoundTask ? accent : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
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
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: data.hasBoundTask
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        if (!data.hasBoundTask) ...[
                          const SizedBox(height: 2),
                          Text(
                            i18n.focusFloatingNoTaskHint,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _formatTime(data.remainingSeconds),
                  key: const ValueKey('focus-floating-time'),
                  style: TextStyle(
                    fontSize: 34,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: scheme.onSurface,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(isDark ? 45 : 28),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusLabel,
                    key: const ValueKey('focus-floating-status'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: data.progress,
                minHeight: 4,
                color: accent,
                backgroundColor: scheme.surfaceContainerHighest.withAlpha(130),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 36,
                  height: 34,
                  child: IconButton.outlined(
                    key: const ValueKey('focus-floating-open'),
                    padding: EdgeInsets.zero,
                    iconSize: 17,
                    onPressed: onOpenPomodoro,
                    icon: const Icon(Icons.open_in_new_rounded),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: FilledButton.icon(
                      key: const ValueKey('focus-floating-toggle'),
                      onPressed: onToggleTimer,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: Icon(toggleIcon, size: 17),
                      label: Text(
                        toggleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
