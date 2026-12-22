import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/repositories/todo_repository.dart';
import '../../../providers/todo_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../widgets/glass/glass_popup_menu.dart';
import '../../todo/components/add_todo/add_todo_modal.dart';
import 'dependency_dialog.dart';
import 'task_agent_dialog.dart';

Color taskStatusAccent(TaskModel task, bool blocked, ColorScheme scheme) {
  if (task.isCompleted) return AppColors.success;
  if (blocked) return const Color(0xFFE08A1E);
  return scheme.primary;
}

IconData taskStatusIcon(TaskModel task, bool blocked) {
  if (task.isCompleted) return Icons.check_circle_rounded;
  if (blocked) return Icons.lock_clock_outlined;
  return Icons.play_circle_outline_rounded;
}

String taskStatusLabel(TaskModel task, bool blocked, APPi18n i18n) {
  if (task.isCompleted) return i18n.completed;
  if (blocked) return i18n.dependencyBlocked;
  return i18n.dependencyReady;
}

/// 统一的任务操作详情弹窗：从 DAG 节点或甘特图打开，直接复用 Todo 页的
/// 完成/编辑/专注/AI 拆解/依赖能力，状态变更实时写回 [TodoProvider]。
Future<void> showTaskDetailDialog(
  BuildContext context, {
  required TaskModel task,
  void Function(String taskId)? onJumpToTask,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final hostContext = context;
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: task.title,
    barrierColor: Colors.black.withAlpha(isDark ? 70 : 26),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondaryAnimation) => _TaskDetailDialog(
      taskId: task.id,
      hostContext: hostContext,
      onJumpToTask: onJumpToTask,
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 统一的玻璃右键/长按任务菜单：DAG 节点与 Todo 列表共用同一组动作。
Future<void> showTaskContextMenu(
  BuildContext context,
  TaskModel task,
  Offset position, {
  VoidCallback? onShowInDag,
}) async {
  final i18n = APPi18n.of(context)!;
  final onSurface = Theme.of(context).colorScheme.onSurface;

  GlassPopupMenuItem<String> item(
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) {
    final c = color ?? onSurface;
    return GlassPopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: c),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  final selected = await showGlassMenu<String>(
    context: context,
    position: position,
    width: 240,
    items: [
      if (!task.isCompleted)
        item(
          'start',
          Icons.play_circle_outline_rounded,
          i18n.startTask,
          color: Theme.of(context).colorScheme.primary,
        ),
      item(
        task.isCompleted ? 'incomplete' : 'complete',
        task.isCompleted
            ? Icons.undo_rounded
            : Icons.check_circle_outline_rounded,
        task.isCompleted ? i18n.markIncomplete : i18n.completeTask,
      ),
      item(
        'dependencies',
        Icons.account_tree_outlined,
        i18n.manageDependencies,
      ),
      if (onShowInDag != null)
        item('viewDag', Icons.hub_outlined, i18n.dagFocusInGraph),
      if (!task.isCompleted) item('ai', Icons.auto_awesome, i18n.aiBreakdown),
      item('edit', Icons.edit_outlined, i18n.edit),
      item(
        'delete',
        Icons.delete_outline_rounded,
        i18n.delete,
        color: AppColors.importanceHigh,
      ),
    ],
  );

  if (selected == null || !context.mounted) return;
  final provider = context.read<TodoProvider>();
  final current =
      provider.todos.where((t) => t.id == task.id).firstOrNull ?? task;
  switch (selected) {
    case 'start':
      context.go('/pomodoro', extra: current);
    case 'complete':
    case 'incomplete':
      await provider.toggleTodo(current.id);
    case 'dependencies':
      await showDependencyDialog(context, task: current);
    case 'viewDag':
      onShowInDag?.call();
    case 'ai':
      await showTaskAgentDialog(context, initialTask: current);
    case 'edit':
      await showAddTodoModal(context, todo: current);
    case 'delete':
      await provider.removeTodo(current.id);
  }
}

class _TaskDetailDialog extends StatelessWidget {
  final String taskId;
  final BuildContext hostContext;
  final void Function(String taskId)? onJumpToTask;

  const _TaskDetailDialog({
    required this.taskId,
    required this.hostContext,
    this.onJumpToTask,
  });

  String _formatDateTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
  }

  Widget _buildRelationChip(
    BuildContext context, {
    required TaskModel related,
    required Map<String, TaskModel> tasksById,
    required Map<String, Set<String>> dependencies,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blocked =
        !related.isCompleted &&
        (dependencies[related.id] ?? const <String>{}).any((depId) {
          final dep = tasksById[depId];
          return dep != null && !dep.isCompleted;
        });
    final accent = taskStatusAccent(related, blocked, scheme);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Material(
        color: Colors.transparent,
        child: GlassContainer(
          blur: 0,
          color: accent,
          opacity: isDark ? 0.12 : 0.09,
          borderRadius: BorderRadius.circular(12),
          padding: EdgeInsets.zero,
          border: Border.all(color: accent.withAlpha(80)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onJumpToTask == null
                ? null
                : () {
                    Navigator.pop(context);
                    onJumpToTask!(related.id);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    taskStatusIcon(related, blocked),
                    size: 14,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      related.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                        decoration: related.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  if (onJumpToTask != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.north_east_rounded,
                      size: 11,
                      color: accent.withAlpha(160),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _metaText(BuildContext context, IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  Widget _statusBadge(
    ColorScheme scheme,
    bool isDark,
    APPi18n i18n,
    TaskModel task,
    bool blocked,
    Color accent,
  ) {
    return GlassContainer(
      blur: 0,
      color: accent,
      opacity: isDark ? 0.2 : 0.12,
      borderRadius: BorderRadius.circular(999),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      border: Border.all(color: accent.withAlpha(90)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(taskStatusIcon(task, blocked), size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            taskStatusLabel(task, blocked, i18n),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final provider = context.watch<TodoProvider>();
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final task = provider.todos.where((t) => t.id == taskId).firstOrNull;
    if (task == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.pop(context);
      });
      return const SizedBox.shrink();
    }

    final tasksById = {for (final t in provider.todos) t.id: t};
    final dependencies = provider.dependencies;
    final blocked = provider.isBlockedByDependencies(task.id);
    final accent = taskStatusAccent(task, blocked, scheme);
    final prereqs = (dependencies[task.id] ?? const <String>{})
        .map((id) => tasksById[id])
        .whereType<TaskModel>()
        .toList();
    final dependents = provider
        .dependentsOf(task.id)
        .map((id) => tasksById[id])
        .whereType<TaskModel>()
        .toList();

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: GlassContainer(
            margin: const EdgeInsets.all(20),
            padding: EdgeInsets.zero,
            blur: 24,
            color: isDark ? const Color(0xFF1B242E) : Colors.white,
            opacity: isDark ? 0.72 : 0.86,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark ? Colors.white.withAlpha(42) : Colors.white,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _statusBadge(
                              scheme,
                              isDark,
                              i18n,
                              task,
                              blocked,
                              accent,
                            ),
                            if (task.parentId != null)
                              Text(
                                i18n.dagSubtaskBadge,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        icon: Icons.close_rounded,
                        onPressed: () => Navigator.pop(context),
                        semanticLabel: i18n.cancel,
                        size: 32,
                        iconSize: 16,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    task.title,
                    key: const ValueKey('task-detail-title'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (task.description != null &&
                      task.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      task.description!,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      if (task.estimatedDuration != null)
                        _metaText(
                          context,
                          Icons.schedule_rounded,
                          '${task.estimatedDuration} ${i18n.min}',
                        ),
                      if (task.plannedStartTime != null)
                        _metaText(
                          context,
                          Icons.calendar_today_rounded,
                          _formatDateTime(task.plannedStartTime!),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '${i18n.prerequisites} (${prereqs.length})',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (prereqs.isEmpty)
                    Text(
                      i18n.noPrerequisites,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in prereqs)
                          _buildRelationChip(
                            context,
                            related: p,
                            tasksById: tasksById,
                            dependencies: dependencies,
                          ),
                      ],
                    ),
                  if (dependents.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      '${i18n.dependentTasks} (${dependents.length})',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in dependents)
                          _buildRelationChip(
                            context,
                            related: d,
                            tasksById: tasksById,
                            dependencies: dependencies,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (!task.isCompleted)
                        GlassButton(
                          key: const ValueKey('task-detail-start'),
                          label: i18n.startFocusNow,
                          icon: Icons.play_arrow_rounded,
                          primary: true,
                          onPressed: () {
                            final router = GoRouter.of(hostContext);
                            Navigator.pop(context);
                            router.go('/pomodoro', extra: task);
                          },
                        ),
                      GlassButton(
                        key: const ValueKey('task-detail-toggle-complete'),
                        label: task.isCompleted
                            ? i18n.markIncomplete
                            : i18n.completeTask,
                        icon: task.isCompleted
                            ? Icons.undo_rounded
                            : Icons.check_circle_outline_rounded,
                        onPressed: () => provider.toggleTodo(task.id),
                      ),
                      GlassButton(
                        key: const ValueKey('task-detail-dependencies'),
                        label: i18n.manageDependencies,
                        icon: Icons.account_tree_outlined,
                        onPressed: () =>
                            showDependencyDialog(context, task: task),
                      ),
                      GlassButton(
                        key: const ValueKey('task-detail-edit'),
                        label: i18n.edit,
                        icon: Icons.edit_outlined,
                        onPressed: () => showAddTodoModal(context, todo: task),
                      ),
                      if (!task.isCompleted)
                        GlassButton(
                          label: i18n.aiBreakdown,
                          icon: Icons.auto_awesome,
                          onPressed: () =>
                              showTaskAgentDialog(context, initialTask: task),
                        ),
                      GlassButton(
                        key: const ValueKey('task-detail-delete'),
                        label: i18n.delete,
                        icon: Icons.delete_outline_rounded,
                        onPressed: () {
                          Navigator.pop(context);
                          provider.removeTodo(task.id);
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
  }
}
