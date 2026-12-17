import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/entities/habit_model.dart';
import '../../../providers/habit_provider.dart';
import '../../../theme/app_colors.dart';
import 'habit_form_dialog.dart';
import 'stats_glass_panel.dart';

/// 习惯追踪区块：统一面板 + 紧凑行，减少逐卡片玻璃模糊。
class HabitTrackingSection extends StatefulWidget {
  final bool isDark;
  final APPi18n i18n;

  const HabitTrackingSection({
    super.key,
    required this.isDark,
    required this.i18n,
  });

  @override
  State<HabitTrackingSection> createState() => _HabitTrackingSectionState();
}

class _HabitTrackingSectionState extends State<HabitTrackingSection> {
  @override
  Widget build(BuildContext context) {
    final stats = context.watch<HabitProvider>();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return StatsGlassPanel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withAlpha(28),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.loop_rounded,
                  size: 19,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.i18n.habitTracking,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (stats.totalActiveHabits > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary.withAlpha(24),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${stats.checkedInTodayCount}/${stats.totalActiveHabits} ${widget.i18n.checkedIn}',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (stats.habits.isEmpty)
            _buildEmptyState(context)
          else
            _buildHabitList(context, stats),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          Icon(
            Icons.loop_rounded,
            size: 40,
            color: scheme.onSurfaceVariant.withAlpha(120),
          ),
          const SizedBox(height: 10),
          Text(
            widget.i18n.noHabitsYet,
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.i18n.createFirstHabit,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant.withAlpha(190),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: () => _showAddHabitDialog(context),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(widget.i18n.addHabit),
          ),
        ],
      ),
    );
  }

  Widget _buildHabitList(BuildContext context, HabitProvider stats) {
    final scheme = Theme.of(context).colorScheme;
    final habits = stats.habits;
    return Column(
      children: [
        for (var i = 0; i < habits.length; i++) ...[
          if (i > 0)
            Divider(height: 1, color: scheme.outlineVariant.withAlpha(70)),
          _buildHabitRow(context, habits[i], stats),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextButton.icon(
              onPressed: () => _showAddHabitDialog(context),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(widget.i18n.addHabit),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHabitRow(
    BuildContext context,
    HabitEntity habit,
    HabitProvider stats,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isCheckedIn = stats.isHabitCheckedInToday(habit.id);
    final streak = stats.getHabitStreak(habit.id);
    final color = _parseColor(habit.color);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  habit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (habit.description != null && habit.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      habit.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (streak > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.tertiary.withAlpha(28),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 13,
                            color: scheme.tertiary,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              '$streak ${widget.i18n.streakDays}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.tertiary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _buildCheckInButton(context, habit, isCheckedIn),
        ],
      ),
    );
  }

  Widget _buildCheckInButton(
    BuildContext context,
    HabitEntity habit,
    bool isCheckedIn,
  ) {
    final stats = context.read<HabitProvider>();
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: WidgetStateProperty.all(
        const EdgeInsets.symmetric(horizontal: 12),
      ),
      minimumSize: WidgetStateProperty.all(const Size(0, 36)),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

    Future<void> toggle() async {
      if (isCheckedIn) {
        await stats.uncheckHabit(habit.id);
      } else {
        await stats.checkInHabit(habit.id);
        if (context.mounted) _showCheckInSuccess(widget.i18n);
      }
    }

    if (isCheckedIn) {
      return FilledButton.tonalIcon(
        onPressed: toggle,
        style: style,
        icon: const Icon(Icons.check_circle_rounded, size: 16),
        label: Text(widget.i18n.checkedIn),
      );
    }
    return OutlinedButton.icon(
      onPressed: toggle,
      style: style,
      icon: const Icon(Icons.add_rounded, size: 16),
      label: Text(widget.i18n.checkIn),
    );
  }

  void _showAddHabitDialog(BuildContext context) {
    HabitFormDialog.show(
      context,
      i18n: widget.i18n,
      onSave: (name, description, color) async {
        await context.read<HabitProvider>().createHabit(
          name: name,
          description: description,
          color: color,
        );
      },
    );
  }

  void _showCheckInSuccess(APPi18n i18n) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(i18n.checkInSuccess),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Color _parseColor(String? hexColor) {
    if (hexColor == null || hexColor.isEmpty) {
      return AppColors.success;
    }
    try {
      return Color(int.parse(hexColor.replaceAll('#', '0xFF')));
    } catch (e) {
      return AppColors.success;
    }
  }
}
