import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../i18n/i18n.dart';
import '../../models/repositories/todo_repository.dart';
import '../../providers/todo_provider.dart';
import '../../widgets/glass/gradient_background.dart';
import 'components/dag_graph_view.dart';
import 'components/dependency_dialog.dart';
import 'components/gantt_view.dart';
import 'components/task_agent_dialog.dart';

enum PlanningViewMode { dag, gantt }

/// 任务规划页：在 DAG 依赖图与甘特图时间块之间切换，并提供 AI Agent 入口。
class PlanScreen extends StatefulWidget {
  final PlanningViewMode initialMode;
  final DateTime? initialGanttDate;

  const PlanScreen({
    super.key,
    this.initialMode = PlanningViewMode.dag,
    this.initialGanttDate,
  });

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late PlanningViewMode _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  Future<void> _manageDependencies(TaskModel task) async {
    final saved = await showDependencyDialog(context, task: task);
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(APPi18n.of(context)!.dependenciesSaved)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final provider = context.watch<TodoProvider>();
    final paddingTop = MediaQuery.paddingOf(context).top + kToolbarHeight + 8;
    final horizontal = MediaQuery.sizeOf(context).width < 600 ? 12.0 : 24.0;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(i18n.taskPlanning),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/');
            }
          },
        ),
        actions: [
          IconButton(
            key: const ValueKey('plan-agent-action'),
            tooltip: i18n.aiAgent,
            onPressed: () => showTaskAgentDialog(context),
            icon: const Icon(Icons.auto_awesome),
          ),
        ],
      ),
      body: GradientBackground(
        child: Padding(
          padding: EdgeInsets.fromLTRB(horizontal, paddingTop, horizontal, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<PlanningViewMode>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 12),
                          ),
                        ),
                        segments: [
                          ButtonSegment(
                            value: PlanningViewMode.dag,
                            icon: const Icon(Icons.account_tree_outlined),
                            label: Text(i18n.dagView, maxLines: 1, softWrap: false),
                          ),
                          ButtonSegment(
                            value: PlanningViewMode.gantt,
                            icon: const Icon(Icons.view_timeline_outlined),
                            label: Text(i18n.ganttView, maxLines: 1, softWrap: false),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (selection) => setState(() {
                          if (selection.isNotEmpty) _mode = selection.first;
                        }),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => showTaskAgentDialog(context),
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: Text(i18n.aiBreakdown),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    i18n.taskPlanningHint,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _mode == PlanningViewMode.dag
                        ? DagGraphView(
                            tasks: provider.todos,
                            dependencies: provider.dependencies,
                            onTaskTap: _manageDependencies,
                          )
                        : GanttView(
                            tasks: provider.todos,
                            dependencies: provider.dependencies,
                            initialDate: widget.initialGanttDate,
                            onTaskTap: (task) => showTaskAgentDialog(
                              context,
                              initialTask: task,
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
