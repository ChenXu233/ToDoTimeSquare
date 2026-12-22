import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../../../i18n/i18n.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../providers/pomodoro_provider.dart';
import '../../../screens/settings/components/duration_setting.dart';

Future<void> showPomodoroSettingsDialog(BuildContext context) {
  final provider = Provider.of<PomodoroProvider>(context, listen: false);
  final i18n = APPi18n.of(context)!;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  int focus = provider.focusDuration ~/ 60;
  int short = provider.shortBreakDuration ~/ 60;

  return showDialog(
    context: context,
    barrierColor: Colors.black.withAlpha(isDark ? 60 : 24),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final isMobile = viewportWidth < 600;
        final dialogWidth = viewportWidth < 560
            ? (viewportWidth - 48).clamp(280.0, 480.0)
            : 480.0;
        return Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          child: GlassContainer(
            color: isDark ? Colors.black : Colors.white,
            opacity: isDark ? 0.32 : 0.62,
            padding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: dialogWidth,
                maxHeight: MediaQuery.sizeOf(context).height * 0.88,
              ),
              child: SizedBox(
                width: dialogWidth,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              i18n.settings,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          GlassIconButton(
                            icon: Icons.close_rounded,
                            onPressed: () => Navigator.pop(context),
                            semanticLabel: i18n.cancel,
                            size: 32,
                            iconSize: 16,
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      DurationSetting(
                        title: i18n.focusTime,
                        value: focus,
                        onChanged: (val) => setState(() => focus = val),
                        isDark: isDark,
                        showsSlider: !isMobile,
                        sliderSize: 210,
                      ),
                      const SizedBox(height: 16),
                      DurationSetting(
                        title: i18n.shortBreak,
                        value: short,
                        onChanged: (val) => setState(() => short = val),
                        isDark: isDark,
                        showsSlider: !isMobile,
                        sliderSize: 210,
                      ),
                      const SizedBox(height: 24),
                      Text(i18n.alarmSound, style: const TextStyle(fontSize: 15)),
                      const SizedBox(height: 8),
                      Consumer<PomodoroProvider>(
                        builder: (context, provider, _) {
                          final path = provider.alarmSoundPath;
                          final name = path.startsWith('http')
                              ? 'Default'
                              : (kIsWeb
                                    ? path.split('/').last
                                    : path.split(Platform.pathSeparator).last);
                          final scheme = Theme.of(context).colorScheme;
                          return GlassContainer(
                            blur: 0,
                            color: isDark ? Colors.black : Colors.white,
                            opacity: isDark ? 0.12 : 0.32,
                            borderRadius: BorderRadius.circular(12),
                            padding: EdgeInsets.zero,
                            border: Border.all(
                              color: scheme.outlineVariant.withAlpha(110),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                final result = await FilePicker.platform
                                    .pickFiles(type: FileType.audio);
                                if (result != null &&
                                    result.files.single.path != null) {
                                  provider.setAlarmSound(
                                    result.files.single.path!,
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.music_note_rounded,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 28),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          GlassButton(
                            label: i18n.cancel,
                            onPressed: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 12),
                          GlassButton(
                            label: i18n.save,
                            icon: Icons.check_rounded,
                            primary: true,
                            onPressed: () {
                              provider.updateSettings(
                                focus: focus * 60,
                                shortBreak: short * 60,
                              );
                              Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
