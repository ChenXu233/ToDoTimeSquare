import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../i18n/i18n.dart';
import '../../../models/planning/task_planning_layout.dart';
import '../../../models/repositories/todo_repository.dart';

/// 甘特图：按天展示已排期任务的时间块，并列出未排期任务。
class GanttView extends StatefulWidget {
  final List<TaskModel> tasks;
  final Map<String, Set<String>> dependencies;
  final ValueChanged<TaskModel>? onTaskTap;
  final DateTime? initialDate;

  const GanttView({
    super.key,
    required this.tasks,
    this.dependencies = const {},
    this.onTaskTap,
    this.initialDate,
  });

  @override
  State<GanttView> createState() => _GanttViewState();
}

class _GanttViewState extends State<GanttView> {
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = TaskPlanningLayout.dateOnly(
      widget.initialDate ?? DateTime.now(),
    );
  }

  String _formatDay(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final dayData = TaskPlanningLayout.ganttDataForDay(
      widget.tasks,
      _selectedDay,
    );
    final today = TaskPlanningLayout.dateOnly(DateTime.now());
    final isToday = TaskPlanningLayout.isSameDay(_selectedDay, today);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassContainer(
          blur: 12,
          color: isDark ? Colors.black : Colors.white,
          opacity: isDark ? 0.14 : 0.3,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          border: Border.all(color: scheme.outlineVariant.withAlpha(90)),
          child: Row(
            children: [
              GlassIconButton(
                key: const ValueKey('gantt-prev-day'),
                icon: Icons.chevron_left_rounded,
                semanticLabel: i18n.previousDay,
                size: 34,
                iconSize: 20,
                onPressed: () => setState(() {
                  _selectedDay = _selectedDay.subtract(const Duration(days: 1));
                }),
              ),
              Expanded(
                child: Text(
                  _formatDay(_selectedDay),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              GlassIconButton(
                key: const ValueKey('gantt-next-day'),
                icon: Icons.chevron_right_rounded,
                semanticLabel: i18n.nextDay,
                size: 34,
                iconSize: 20,
                onPressed: () => setState(() {
                  _selectedDay = _selectedDay.add(const Duration(days: 1));
                }),
              ),
              const SizedBox(width: 8),
              GlassButton(
                key: const ValueKey('gantt-today'),
                label: i18n.todayLabel,
                icon: Icons.today_rounded,
                height: 34,
                onPressed: isToday
                    ? null
                    : () => setState(() {
                        _selectedDay = TaskPlanningLayout.dateOnly(
                          DateTime.now(),
                        );
                      }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: GlassContainer(
            blur: 12,
            color: isDark ? Colors.black : Colors.white,
            opacity: isDark ? 0.14 : 0.28,
            borderRadius: BorderRadius.circular(20),
            padding: const EdgeInsets.all(12),
            border: Border.all(color: scheme.outlineVariant.withAlpha(90)),
            child: dayData.scheduled.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.view_timeline_outlined,
                          size: 52,
                          color: scheme.onSurfaceVariant.withAlpha(140),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          i18n.noScheduledTasksForDay,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                : _buildTimeline(context, dayData, i18n),
          ),
        ),
        if (dayData.unscheduled.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassContainer(
            blur: 10,
            color: isDark ? Colors.black : Colors.white,
            opacity: isDark ? 0.14 : 0.26,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            border: Border.all(color: scheme.outlineVariant.withAlpha(90)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${i18n.unscheduledTasks} (${dayData.unscheduled.length})',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 118),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: dayData.unscheduled.map((task) {
                        final blocked = _isBlocked(task);
                        final chipColor = blocked
                            ? const Color(0xFFE08A1E)
                            : scheme.primary;
                        return Material(
                          color: Colors.transparent,
                          child: GlassContainer(
                            blur: 0,
                            color: chipColor,
                            opacity: isDark ? 0.14 : 0.1,
                            borderRadius: BorderRadius.circular(12),
                            padding: EdgeInsets.zero,
                            border: Border.all(color: chipColor.withAlpha(80)),
                            child: InkWell(
                              key: ValueKey('gantt-unscheduled-${task.id}'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: widget.onTaskTap == null
                                  ? null
                                  : () => widget.onTaskTap!(task),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      blocked
                                          ? Icons.lock_clock_outlined
                                          : Icons.schedule_rounded,
                                      size: 15,
                                      color: chipColor,
                                    ),
                                    const SizedBox(width: 6),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 200,
                                      ),
                                      child: Text(
                                        task.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  bool _isBlocked(TaskModel task) {
    if (task.isCompleted) return false;
    for (final depId in widget.dependencies[task.id] ?? const <String>{}) {
      for (final dep in widget.tasks) {
        if (dep.id == depId) {
          if (!dep.isCompleted) return true;
          break;
        }
      }
    }
    return false;
  }

  Widget _buildTimeline(
    BuildContext context,
    GanttDayData dayData,
    APPi18n i18n,
  ) {
    const hourWidth = 64.0;
    const rowHeight = 48.0;
    const headerHeight = 30.0;
    const labelWidth = 164.0;
    final totalWidth = hourWidth * 24;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: headerHeight),
                for (final task in dayData.scheduled)
                  SizedBox(
                    height: rowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: task.isCompleted
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: headerHeight,
                      child: Stack(
                        children: [
                          for (var hour = 0; hour <= 22; hour += 2)
                            Positioned(
                              left: hour * hourWidth + 2,
                              top: 5,
                              child: Text(
                                '${hour.toString().padLeft(2, '0')}:00',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (final task in dayData.scheduled)
                      _buildRow(
                        context,
                        task,
                        dayData.date,
                        hourWidth,
                        rowHeight,
                        totalWidth,
                        scheme,
                        isDark,
                        i18n,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    TaskModel task,
    DateTime date,
    double hourWidth,
    double rowHeight,
    double totalWidth,
    ColorScheme scheme,
    bool isDark,
    APPi18n i18n,
  ) {
    final geometry = TaskPlanningLayout.ganttGeometryFor(task, date);
    final left = (geometry?.leftFraction ?? 0) * totalWidth;
    final rawWidth = (geometry?.widthFraction ?? 0) * totalWidth;
    final width = math.max(rawWidth, 34.0);
    final blockColor = _colorForImportance(task.importance);
    final isBlocked = _isBlocked(task);
    final start = task.plannedStartTime;
    final startLabel = start == null
        ? ''
        : '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';

    return SizedBox(
      height: rowHeight,
      width: totalWidth,
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: scheme.outlineVariant.withAlpha(90),
                      width: 0.6,
                    ),
                  ),
                  color: isDark
                      ? Colors.white.withAlpha(4)
                      : Colors.black.withAlpha(3),
                ),
              ),
            ),
            if (geometry != null)
              Positioned(
                left: left,
                top: 6,
                width: width,
                height: rowHeight - 12,
                child: Tooltip(
                  message:
                      '${task.title}\n$startLabel · ${geometry.durationMinutes} ${i18n.min}',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('gantt-block-${task.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: widget.onTaskTap == null
                          ? null
                          : () => widget.onTaskTap!(task),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: blockColor.withAlpha(
                            task.isCompleted ? 95 : (isDark ? 210 : 225),
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isBlocked
                                ? Colors.orangeAccent
                                : blockColor.withAlpha(220),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (isBlocked)
                              const Padding(
                                padding: EdgeInsets.only(right: 3),
                                child: Icon(
                                  Icons.lock_clock_outlined,
                                  size: 12,
                                  color: Colors.white,
                                ),
                              ),
                            Expanded(
                              child: Text(
                                '$startLabel ${task.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Color _colorForImportance(int importance) {
    if (importance >= 3) return const Color(0xFFD84343);
    if (importance >= 2) return const Color(0xFFE08A1E);
    return const Color(0xFF2A9D8F);
  }
}
