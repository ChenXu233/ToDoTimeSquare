import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../i18n/i18n.dart';
import '../providers/pomodoro_provider.dart';
import '../services/desktop_background_service.dart';

/// 根级宿主：监听强制停止提示并在 Windows/macOS/Linux 上把窗口带到前台。
class ForcedStopPromptHost extends StatefulWidget {
  final Widget child;

  const ForcedStopPromptHost({super.key, required this.child});

  @override
  State<ForcedStopPromptHost> createState() => _ForcedStopPromptHostState();
}

class _ForcedStopPromptHostState extends State<ForcedStopPromptHost> {
  PomodoroProvider? _provider;
  bool _wasPending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<PomodoroProvider>();
    if (!identical(_provider, provider)) {
      _provider?.removeListener(_onProviderChanged);
      _provider = provider;
      _wasPending = provider.forcedStopPromptPending;
      provider.addListener(_onProviderChanged);
    }
  }

  void _onProviderChanged() {
    final provider = _provider;
    if (provider == null) return;
    final pending = provider.forcedStopPromptPending;
    if (pending && !_wasPending) {
      DesktopBackgroundService.instance.bringToForeground();
    }
    _wasPending = pending;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _provider?.removeListener(_onProviderChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    if (provider == null) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (provider.forcedStopPromptPending)
          Positioned.fill(
            child: ForcedStopPromptOverlay(provider: provider),
          ),
      ],
    );
  }
}

/// 不可点击穿透的全屏强制停止提示遮罩。
class ForcedStopPromptOverlay extends StatelessWidget {
  final PomodoroProvider provider;

  const ForcedStopPromptOverlay({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final taskTitle = provider.currentTaskTitle;
    return Material(
      key: const ValueKey('forced-stop-overlay'),
      color: Colors.black.withAlpha(isDark ? 220 : 190),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A2329) : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: scheme.primary.withAlpha(150)),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 32,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.timer_off_outlined,
                      size: 44,
                      color: Colors.redAccent,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    i18n.promptForcedStopTitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    i18n.promptForcedStopBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  if (taskTitle != null && taskTitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withAlpha(120),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.task_alt,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              taskTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('forced-stop-ack'),
                      onPressed: () => provider.acknowledgeForcedStopPrompt(),
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: Text(i18n.promptForcedStopAcknowledge),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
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
