import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../i18n/i18n.dart';
import '../../../models/planning/task_planning_layout.dart';
import '../../../models/repositories/todo_repository.dart';

/// DAG 依赖图：按拓扑层级从左到右排列任务节点，并绘制依赖箭头。
class DagGraphView extends StatelessWidget {
  final List<TaskModel> tasks;
  final Map<String, Set<String>> dependencies;
  final ValueChanged<TaskModel>? onTaskTap;

  const DagGraphView({
    super.key,
    required this.tasks,
    required this.dependencies,
    this.onTaskTap,
  });

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    if (tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_tree_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.onSurfaceVariant.withAlpha(130),
            ),
            const SizedBox(height: 12),
            Text(
              i18n.noTasksForPlan,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    final layout = TaskPlanningLayout.computeDag(tasks, dependencies);
    final tasksById = {for (final t in tasks) t.id: t};
    const nodeWidth = 214.0;
    const nodeHeight = 104.0;
    const horizontalGap = 76.0;
    const verticalGap = 20.0;
    const padding = 24.0;
    final columns = layout.columnCount;
    final rows = layout.maxRows;
    final contentWidth = math.max(
      320.0,
      padding * 2 + columns * nodeWidth + math.max(0, columns - 1) * horizontalGap,
    );
    final contentHeight = math.max(
      200.0,
      padding * 2 + rows * nodeHeight + math.max(0, rows - 1) * verticalGap,
    );
    final positions = <String, Rect>{};
    for (final entry in layout.tasksByLayer.entries) {
      final layer = entry.key;
      for (var row = 0; row < entry.value.length; row++) {
        final x = padding + layer * (nodeWidth + horizontalGap);
        final y = padding + row * (nodeHeight + verticalGap);
        positions[entry.value[row]] = Rect.fromLTWH(x, y, nodeWidth, nodeHeight);
      }
    }
    final edges = <(String, String)>[];
    for (final task in tasks) {
      for (final dep in dependencies[task.id] ?? const <String>{}) {
        if (positions.containsKey(task.id) && positions.containsKey(dep)) {
          edges.add((dep, task.id));
        }
      }
    }
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: contentWidth,
          height: contentHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _DagEdgePainter(
                    edges: edges,
                    positions: positions,
                    completedIds: {
                      for (final task in tasks)
                        if (task.isCompleted) task.id,
                    },
                    defaultColor: scheme.outlineVariant,
                    completeColor: Colors.green.withAlpha(isDark ? 190 : 170),
                  ),
                ),
              ),
              for (final task in tasks)
                if (positions[task.id] != null)
                  Positioned.fromRect(
                    rect: positions[task.id]!,
                    child: _DagNodeCard(
                      key: ValueKey('dag-node-${task.id}'),
                      task: task,
                      dependencyCount: dependencies[task.id]?.length ?? 0,
                      blocked: _isBlocked(task, tasksById, dependencies),
                      onTap: onTaskTap == null ? null : () => onTaskTap!(task),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isBlocked(
    TaskModel task,
    Map<String, TaskModel> tasksById,
    Map<String, Set<String>> dependencies,
  ) {
    if (task.isCompleted) return false;
    for (final depId in dependencies[task.id] ?? const <String>{}) {
      final dep = tasksById[depId];
      if (dep != null && !dep.isCompleted) return true;
    }
    return false;
  }
}

class _DagNodeCard extends StatelessWidget {
  final TaskModel task;
  final int dependencyCount;
  final bool blocked;
  final VoidCallback? onTap;

  const _DagNodeCard({
    super.key,
    required this.task,
    required this.dependencyCount,
    required this.blocked,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color accent;
    final IconData statusIcon;
    final String statusLabel;
    if (task.isCompleted) {
      accent = Colors.green;
      statusIcon = Icons.check_circle;
      statusLabel = i18n.completed;
    } else if (blocked) {
      accent = Colors.orange;
      statusIcon = Icons.lock_clock_outlined;
      statusLabel = i18n.dependencyBlocked;
    } else {
      accent = scheme.primary;
      statusIcon = Icons.play_circle_outline;
      statusLabel = i18n.dependencyReady;
    }
    final duration = task.estimatedDuration;
    final background = Color.alphaBlend(
      accent.withAlpha(isDark ? 30 : 18),
      isDark ? const Color(0xFF18242B) : Colors.white.withAlpha(235),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withAlpha(180), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 50 : 18),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(statusIcon, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onTap != null)
                    Icon(
                      Icons.account_tree_outlined,
                      size: 14,
                      color: scheme.onSurfaceVariant.withAlpha(150),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: scheme.onSurface,
                    decoration: task.isCompleted
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                ),
              ),
              Row(
                children: [
                  if (duration != null) ...[
                    Icon(Icons.schedule, size: 13, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 3),
                    Text(
                      '$duration ${i18n.min}',
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 10),
                  ],
                  if (dependencyCount > 0) ...[
                    Icon(Icons.link, size: 13, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 3),
                    Text(
                      '$dependencyCount',
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DagEdgePainter extends CustomPainter {
  final List<(String, String)> edges;
  final Map<String, Rect> positions;
  final Set<String> completedIds;
  final Color defaultColor;
  final Color completeColor;

  const _DagEdgePainter({
    required this.edges,
    required this.positions,
    required this.completedIds,
    required this.defaultColor,
    required this.completeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final (fromId, toId) in edges) {
      final from = positions[fromId];
      final to = positions[toId];
      if (from == null || to == null) continue;
      final start = from.centerRight;
      final end = to.centerLeft;
      final color = completedIds.contains(fromId) ? completeColor : defaultColor;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      final dx = math.max(32.0, (end.dx - start.dx).abs() * 0.45);
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(start.dx + dx, start.dy, end.dx - dx, end.dy, end.dx, end.dy);
      canvas.drawPath(path, paint);
      final arrow = Path()
        ..moveTo(end.dx, end.dy)
        ..lineTo(end.dx - 8, end.dy - 4.5)
        ..lineTo(end.dx - 8, end.dy + 4.5)
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
      canvas.drawCircle(start, 3.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _DagEdgePainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.positions != positions ||
        oldDelegate.completedIds != completedIds ||
        oldDelegate.defaultColor != defaultColor ||
        oldDelegate.completeColor != completeColor;
  }
}
