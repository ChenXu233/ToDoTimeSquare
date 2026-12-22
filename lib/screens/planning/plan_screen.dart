import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../i18n/i18n.dart';
import '../../models/repositories/todo_repository.dart';
import '../../providers/todo_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/glass/glass_button.dart';
import '../../widgets/glass/glass_container.dart';
import '../../widgets/glass/gradient_background.dart';
import '../todo/components/add_todo/add_todo_modal.dart';
import 'components/dag_graph_view.dart';
import 'components/gantt_view.dart';
import 'components/task_agent_dialog.dart';
import 'components/task_detail_dialog.dart';

enum PlanningViewMode { dag, gantt }

/// 任务规划页：玻璃工具栏 + DAG 依赖图 / 甘特图切换，与 Todo 页共享任务状态与操作。
class PlanScreen extends StatefulWidget {
  final PlanningViewMode initialMode;
  final DateTime? initialGanttDate;
  final String? initialFocusTaskId;

  const PlanScreen({
    super.key,
    this.initialMode = PlanningViewMode.dag,
    this.initialGanttDate,
    this.initialFocusTaskId,
  });

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late PlanningViewMode _mode;
  String? _highlightedTaskId;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _highlightedTaskId = widget.initialFocusTaskId;
    final initialId = widget.initialFocusTaskId;
    if (initialId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final task = context
            .read<TodoProvider>()
            .todos
            .where((t) => t.id == initialId)
            .firstOrNull;
        if (task != null) {
          _openTaskDetail(task);
        }
      });
    }
  }

  Future<void> _openTaskDetail(TaskModel task) async {
    if (!mounted) return;
    setState(() => _highlightedTaskId = task.id);
    await showTaskDetailDialog(
      context,
      task: task,
      onJumpToTask: (nextId) {
        if (!mounted) return;
        final next = context
            .read<TodoProvider>()
            .todos
            .where((t) => t.id == nextId)
            .firstOrNull;
        if (next == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _mode = PlanningViewMode.dag;
          });
          _openTaskDetail(next);
        });
      },
    );
    if (mounted && _highlightedTaskId == task.id) {
      setState(() => _highlightedTaskId = null);
    }
  }

  Widget _buildModeSwitch(ColorScheme scheme, bool isDark, APPi18n i18n) {
    return GlassContainer(
      blur: 0,
      color: isDark ? Colors.black : Colors.white,
      opacity: isDark ? 0.2 : 0.35,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.all(3),
      border: Border.all(color: scheme.outlineVariant.withAlpha(100)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeSegment(
            key: const ValueKey('plan-mode-dag'),
            label: i18n.dagView,
            icon: Icons.account_tree_outlined,
            selected: _mode == PlanningViewMode.dag,
            onTap: () => setState(() => _mode = PlanningViewMode.dag),
          ),
          const SizedBox(width: 2),
          _modeSegment(
            key: const ValueKey('plan-mode-gantt'),
            label: i18n.ganttView,
            icon: Icons.view_timeline_outlined,
            selected: _mode == PlanningViewMode.gantt,
            onTap: () => setState(() => _mode = PlanningViewMode.gantt),
          ),
        ],
      ),
    );
  }

  Widget _modeSegment({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = selected ? scheme.primary : scheme.onSurfaceVariant;
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withAlpha(isDark ? 44 : 30)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          border: selected
              ? Border.all(color: scheme.primary.withAlpha(90))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/');
    }
  }

  Widget _buildHeader(APPi18n i18n, ColorScheme scheme, bool isDark) {
    final backButton = GlassIconButton(
      key: const ValueKey('plan-back-button'),
      icon: Icons.arrow_back_rounded,
      onPressed: _goBack,
      semanticLabel: MaterialLocalizations.of(context).backButtonTooltip,
      size: 36,
      iconSize: 18,
    );
    final titleText = Text(
      i18n.taskPlanning,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 19,
      ),
    );
    return GlassContainer(
      blur: 18,
      color: isDark ? Colors.black : Colors.white,
      opacity: isDark ? 0.16 : 0.36,
      borderRadius: DesignTokens.borderRadiusXLarge(),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      border: Border.all(
        color: isDark
            ? Colors.white.withAlpha(38)
            : Colors.white.withAlpha(165),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final modeSwitch = _buildModeSwitch(scheme, isDark, i18n);
          if (constraints.maxWidth >= 780) {
            return Row(
              children: [
                backButton,
                const SizedBox(width: 12),
                Expanded(child: titleText),
                const SizedBox(width: 16),
                modeSwitch,
                const Spacer(),
                const SizedBox(width: 16),
                GlassButton(
                  key: const ValueKey('plan-agent-action'),
                  label: i18n.aiBreakdown,
                  icon: Icons.auto_awesome,
                  onPressed: () => showTaskAgentDialog(context),
                ),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  backButton,
                  const SizedBox(width: 10),
                  Expanded(child: titleText),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    key: const ValueKey('plan-agent-action'),
                    icon: Icons.auto_awesome,
                    semanticLabel: i18n.aiBreakdown,
                    size: 36,
                    iconSize: 18,
                    onPressed: () => showTaskAgentDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              modeSwitch,
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final provider = context.watch<TodoProvider>();
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final horizontal = MediaQuery.sizeOf(context).width < 600 ? 12.0 : 24.0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GradientBackground(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 10, horizontal, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(i18n, scheme, isDark),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        i18n.taskPlanningHint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: _mode == PlanningViewMode.dag
                          ? DagGraphView(
                              tasks: provider.todos,
                              dependencies: provider.dependencies,
                              highlightedTaskId: _highlightedTaskId,
                              onTaskTap: (task) => _openTaskDetail(task),
                              onTaskToggle: (task) =>
                                  provider.toggleTodo(task.id),
                              onTaskSecondaryTap: (task, pos) =>
                                  showTaskContextMenu(context, task, pos),
                              onAddTask: () => showAddTodoModal(context),
                            )
                          : GanttView(
                              tasks: provider.todos,
                              dependencies: provider.dependencies,
                              initialDate: widget.initialGanttDate,
                              onTaskTap: (task) => _openTaskDetail(task),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
