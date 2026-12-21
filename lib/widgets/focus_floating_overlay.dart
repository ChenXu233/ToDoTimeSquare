import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/pomodoro_provider.dart';
import '../services/focus_floating_window_service.dart';
import 'focus_floating_card.dart';

/// 应用内可拖动悬浮窗宿主。原生悬浮窗可用时不会显示此层。
class FocusFloatingOverlayHost extends StatefulWidget {
  final Widget child;
  final VoidCallback? onOpenPomodoro;

  const FocusFloatingOverlayHost({
    super.key,
    required this.child,
    this.onOpenPomodoro,
  });

  @override
  State<FocusFloatingOverlayHost> createState() =>
      _FocusFloatingOverlayHostState();
}

class _FocusFloatingOverlayHostState
    extends State<FocusFloatingOverlayHost> {
  Offset? _position;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<FocusFloatingWindowService>();
    if (!service.showsInAppOverlay) {
      return widget.child;
    }
    final pomodoro = context.watch<PomodoroProvider>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        // 与原生悬浮窗一致的紧凑方形，不展示标题/状态/拖拽圆点。
        const cardWidth = kFocusFloatingCompactSize;
        const cardHeight = kFocusFloatingCompactSize;
        final minX = 8.0;
        final minY = 8.0;
        final maxX = (width - cardWidth - 8)
            .clamp(minX, double.infinity)
            .toDouble();
        final maxY = (height - cardHeight - 8)
            .clamp(minY, double.infinity)
            .toDouble();
        final defaultPosition = Offset(maxX, maxY);
        final raw = _position ?? defaultPosition;
        final position = Offset(
          raw.dx.clamp(minX, maxX).toDouble(),
          raw.dy.clamp(minY, maxY).toDouble(),
        );

        void toggleTimer() {
          if (pomodoro.isRinging) {
            pomodoro.stopAlarm();
          } else if (pomodoro.isRunning) {
            pomodoro.pauseTimer();
          } else {
            pomodoro.startTimer();
          }
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            Positioned(
              left: position.dx,
              top: position.dy,
              width: cardWidth,
              height: cardHeight,
              child: FocusFloatingCard(
                data: FocusFloatingData.fromPomodoro(pomodoro),
                onClose: () => service.setEnabled(false),
                onToggleTimer: toggleTimer,
                onOpenPomodoro: widget.onOpenPomodoro,
                onPanStart: (_) {},
                onPanUpdate: (details) {
                  final current = _position ?? defaultPosition;
                  setState(() {
                    _position = Offset(
                      (current.dx + details.delta.dx)
                          .clamp(minX, maxX)
                          .toDouble(),
                      (current.dy + details.delta.dy)
                          .clamp(minY, maxY)
                          .toDouble(),
                    );
                  });
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
