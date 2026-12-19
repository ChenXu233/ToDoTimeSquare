import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../i18n/i18n.dart';
import '../../../providers/todo_provider.dart';
import '../../../providers/habit_provider.dart';
import '../../../models/models.dart';
import '../../../theme/app_colors.dart';
import '../components/add_todo/add_todo_modal.dart';
import 'todo_item.dart';
import 'todo_drag_target.dart';
import '../../../widgets/glass/glass_popup_menu.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../statistics/components/habit_form_dialog.dart';
import '../../planning/components/task_agent_dialog.dart';

class TodoListWidget extends StatefulWidget {
  final bool isCompact;
  const TodoListWidget({super.key, this.isCompact = false});

  @override
  State<TodoListWidget> createState() => _TodoListWidgetState();
}

class _TodoListWidgetState extends State<TodoListWidget>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Add FAB Animation Controller
  late AnimationController _fabController;
  late Animation<double> _fabAnimation;
  bool _isFabOpen = false;

  @override
  void initState() {
    super.initState();
    _fabController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _fabAnimation = CurvedAnimation(
      parent: _fabController,
      curve: Curves.easeOutBack,
    );
  }

  void _toggleFab() {
    setState(() {
      _isFabOpen = !_isFabOpen;
      if (_isFabOpen) {
        _fabController.forward();
      } else {
        _fabController.reverse();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _fabController.dispose();
    super.dispose();
  }

  List<TaskModel> get _filteredTodos {
    final todoProvider = Provider.of<TodoProvider>(context, listen: false);
    final allTodos = todoProvider.todos
        .where((t) => t.parentId == null)
        .toList();

    if (_searchQuery.isEmpty) return allTodos;

    final query = _searchQuery.toLowerCase();
    return allTodos
        .where(
          (t) =>
              t.title.toLowerCase().contains(query) ||
              (t.description?.toLowerCase().contains(query) ?? false),
        )
        .toList();
  }

  void _showAddTodoModal(BuildContext context, {TaskModel? todo}) {
    final i18n = APPi18n.of(context)!;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: todo != null ? i18n.editTodo : i18n.addTodoTitle,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) {
        return AddTodoModal(todo: todo);
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
    );
  }

  /// 显示操作菜单（长按/右键）
  void _showContextMenu(BuildContext context, TaskModel todo, Offset position) {
    final i18n = APPi18n.of(context)!;
    showGlassMenu(
      context: context,
      position: position - const Offset(-10, 20),
      items: [
        if (!todo.isCompleted)
          GlassPopupMenuItem(
            value: 'start',
            child: Row(
              children: [
                Icon(
                  Icons.play_circle_outline,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  i18n.startTask,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        if (!todo.isCompleted)
          GlassPopupMenuItem(
            value: 'ai',
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  i18n.aiBreakdown,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        GlassPopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              Icon(Icons.edit, color: Theme.of(context).colorScheme.onSurface),
              const SizedBox(width: 8),
              Text(
                i18n.edit,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        GlassPopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete, color: AppColors.importanceHigh),
              const SizedBox(width: 8),
              Text(
                i18n.delete,
                style: const TextStyle(color: AppColors.importanceHigh),
              ),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (!context.mounted) return;
      if (value == 'start') {
        context.go('/pomodoro', extra: todo);
      } else if (value == 'ai') {
        showTaskAgentDialog(context, initialTask: todo);
      } else if (value == 'edit') {
        _showAddTodoModal(context, todo: todo);
      } else if (value == 'delete') {
        Provider.of<TodoProvider>(context, listen: false).removeTodo(todo.id);
      }
    });
  }

  /// 构建主任务项（带拖拽）
  Widget _buildTodoItem(
    BuildContext context,
    TaskModel todo,
    TodoProvider provider,
  ) {
    // 获取习惯信息
    final habitProvider = Provider.of<HabitProvider>(context, listen: false);
    final (isHabit, habitTargetType) = habitProvider.getHabitInfoByTodoId(
      todo.id,
    );

    return Padding(
      key: Key(todo.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: TodoDragTarget(
        todo: todo,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 主任务（可拖拽）- 拖拽仅由项内的手柄触发
            TodoItem(
              todo: todo,
              enableReorder: true,
              isHabit: isHabit,
              habitTargetType: habitTargetType,
              onToggle: () => provider.toggleTodo(todo.id),
              onShowMenu: (position) =>
                  _showContextMenu(context, todo, position),
              onEdit: () => _showAddTodoModal(context, todo: todo),
              onDelete: () => provider.removeTodo(todo.id),
            ),
            // 子任务（不可拖拽，但可操作）
            Consumer<TodoProvider>(
              builder: (context, subProvider, child) {
                final subTasks = subProvider.getSubTasks(todo.id);
                if (subTasks.isEmpty) return const SizedBox.shrink();

                return Padding(
                  padding: const EdgeInsets.only(left: 20.0, top: 8),
                  child: Column(
                    children: subTasks.map((subTask) {
                      final (subIsHabit, subHabitTargetType) = habitProvider
                          .getHabitInfoByTodoId(subTask.id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TodoDragTarget(
                          todo: subTask,
                          child: TodoItem(
                            todo: subTask,
                            enableReorder: true,
                            isHabit: subIsHabit,
                            habitTargetType: subHabitTargetType,
                            onToggle: () => subProvider.toggleTodo(subTask.id),
                            onShowMenu: (position) =>
                                _showContextMenu(context, subTask, position),
                            onEdit: () =>
                                _showAddTodoModal(context, todo: subTask),
                            onDelete: () => subProvider.removeTodo(subTask.id),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: GlassContainer(
        blur: 15,
        opacity: 0.15,
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        child: TextField(
          controller: _searchController,
          onChanged: (value) {
            setState(() {
              _searchQuery = value;
            });
          },
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          decoration: InputDecoration(
            hintText: APPi18n.of(context)?.searchTasks ?? 'Search tasks...',
            hintStyle: TextStyle(
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear_rounded,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                      });
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTasksSection(
    List<TaskModel> activeTodos,
    TodoProvider todoProvider,
  ) {
    if (activeTodos.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: activeTodos
          .map((todo) => _buildTodoItem(context, todo, todoProvider))
          .toList(),
    );
  }

  Widget _buildCompletedTasksSection(
    List<TaskModel> completedTodos,
    TodoProvider todoProvider,
  ) {
    if (completedTodos.isEmpty) return const SizedBox.shrink();

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        title: Text(
          '${APPi18n.of(context)?.completedTasks ?? 'Completed'} (${completedTodos.length})',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        initiallyExpanded: false,
        children: completedTodos
            .map(
              (todo) => Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: _buildTodoItem(context, todo, todoProvider),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildFab() {
    final i18n = APPi18n.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Stack(
      alignment: Alignment.bottomRight,
      children: [
        // Backdrop overlay for focus (Optional)
        if (_isFabOpen)
          Positioned.fill(
            child: GestureDetector(
              onTap: _toggleFab,
              behavior: HitTestBehavior.opaque,
              child: Container(color: Colors.transparent),
            ),
          ),

        // Habit Option
        Positioned(
          bottom: 80.0,
          right: 8.0,
          child: ScaleTransition(
            scale: _fabAnimation,
            child: FadeTransition(
              opacity: _fabAnimation,
              child: Row(
                children: [
                  GlassContainer(
                    color: colorScheme.surfaceContainerHighest,
                    opacity: 0.3,
                    blur: 15,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      i18n?.addHabit ?? 'Add Habit',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () {
                      _toggleFab();
                      HabitFormDialog.show(
                        context,
                        i18n: APPi18n.of(context)!,
                        onSave: (name, description, color) async {
                          final habitProvider = context.read<HabitProvider>();
                          await habitProvider.addHabit(
                            name: name,
                            description: description,
                            color: color,
                          );
                        },
                      );
                    },
                    child: GlassContainer(
                      color: colorScheme.secondaryContainer,
                      opacity: 0.5,
                      blur: 15,
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.repeat_rounded,
                          size: 20,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Todo Option
        Positioned(
          bottom: 140.0,
          right: 8.0,
          child: ScaleTransition(
            scale: _fabAnimation,
            child: FadeTransition(
              opacity: _fabAnimation,
              child: Row(
                children: [
                  GlassContainer(
                    color: colorScheme.surfaceContainerHighest,
                    opacity: 0.3,
                    blur: 15,
                    borderRadius: BorderRadius.circular(8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      i18n?.addTodo ?? 'Add Todo',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () {
                      _toggleFab();
                      _showAddTodoModal(context);
                    },
                    child: GlassContainer(
                      color: colorScheme.tertiaryContainer,
                      opacity: 0.5,
                      blur: 15,
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.task_alt_rounded,
                          size: 20,
                          color: colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Main FAB
        Positioned(
          bottom: 16,
          right: 16,
          child: GestureDetector(
            onTap: () {
              // Instead of calling Dialog, we toggle our Expandable FAB
              _toggleFab();
            },
            child: GlassContainer(
              color: colorScheme.primaryContainer,
              opacity: 0.5,
              blur: 20,
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                width: 56,
                height: 56,
                child: Center(
                  child: AnimatedIcon(
                    icon: AnimatedIcons.menu_close,
                    progress: _fabController,
                    size: 28,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final todoProvider = Provider.of<TodoProvider>(context);
    final filteredTodos = _filteredTodos;

    // 分离活跃任务和已完成任务
    final activeTodos = filteredTodos.where((t) => !t.isCompleted).toList();
    final completedTodos = filteredTodos.where((t) => t.isCompleted).toList();

    final isEmpty = activeTodos.isEmpty && completedTodos.isEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Main Body
          Column(
            children: [
              // Search Bar
              _buildSearchBar(),
              Expanded(
                child: isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _searchQuery.isEmpty
                                  ? Icons.task_alt_rounded
                                  : Icons.search_off_rounded,
                              size: 64,
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _searchQuery.isEmpty
                                  ? (APPi18n.of(context)?.noTasksYet ??
                                        'No tasks...')
                                  : (APPi18n.of(context)?.noResultsFound ??
                                        'No results found'),
                              style: TextStyle(
                                fontSize: 16,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                        physics: const BouncingScrollPhysics(),
                        children: [
                          // Drop target at the top
                          DragTarget<TaskModel>(
                            onWillAcceptWithDetails: (details) =>
                                details.data.parentId != null,
                            onAcceptWithDetails: (details) {
                              todoProvider.detachFromParent(details.data.id);
                            },
                            builder: (context, candidateData, rejectedData) {
                              final isActive = candidateData.isNotEmpty;
                              final i18n = APPi18n.of(context);
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                height: isActive ? 60 : 8,
                                margin: EdgeInsets.only(
                                  bottom: isActive ? 16 : 0,
                                ),
                                curve: Curves.easeInOut,
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                            .withValues(alpha: 0.5)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isActive
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: isActive
                                    ? Center(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.arrow_upward_rounded,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              i18n?.dropToMainTask ??
                                                  'Move to main task',
                                              style: TextStyle(
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              );
                            },
                          ),

                          // Active Tasks Section
                          _buildActiveTasksSection(activeTodos, todoProvider),

                          // Completed Tasks Section
                          if (completedTodos.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _buildCompletedTasksSection(
                              completedTodos,
                              todoProvider,
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),

          // Custom Expandable FAB overlay
          _buildFab(),
        ],
      ),
    );
  }
}
