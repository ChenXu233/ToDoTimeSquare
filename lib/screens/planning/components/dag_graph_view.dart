import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../i18n/i18n.dart';
import '../../../models/planning/task_planning_layout.dart';
import '../../../models/repositories/todo_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../widgets/glass/glass_popup_menu.dart';
import 'task_detail_dialog.dart';

/// DAG 依赖图：按拓扑层级从左到右排列玻璃任务节点，绘制依赖箭头，
/// 支持搜索、主任务/全部范围过滤、隐藏已完成、平移缩放与上下游高亮。
class DagGraphView extends StatefulWidget {
  final List<TaskModel> tasks;
  final Map<String, Set<String>> dependencies;
  final ValueChanged<TaskModel>? onTaskTap;
  final ValueChanged<TaskModel>? onTaskToggle;
  final void Function(TaskModel task, Offset globalPosition)?
  onTaskSecondaryTap;
  final VoidCallback? onAddTask;
  final String? highlightedTaskId;

  const DagGraphView({
    super.key,
    required this.tasks,
    required this.dependencies,
    this.onTaskTap,
    this.onTaskToggle,
    this.onTaskSecondaryTap,
    this.onAddTask,
    this.highlightedTaskId,
  });

  @override
  State<DagGraphView> createState() => _DagGraphViewState();
}

class _DagGraphViewState extends State<DagGraphView> {
  static const double _nodeWidth = 224;
  static const double _nodeHeight = 112;
  static const double _horizontalGap = 76;
  static const double _verticalGap = 20;
  static const double _canvasPadding = 32;

  final TextEditingController _searchController = TextEditingController();
  final TransformationController _transformController =
      TransformationController();
  String _query = '';
  bool _mainOnly = false;
  bool _hideCompleted = false;
  Size _viewportSize = Size.zero;
  String? _centeredHighlightId;
  bool _initialFitDone = false;

  @override
  void dispose() {
    _searchController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  List<TaskModel> get _filteredTasks {
    final q = _query.toLowerCase();
    return widget.tasks.where((task) {
      if (_mainOnly && task.parentId != null) return false;
      if (_hideCompleted && task.isCompleted) return false;
      if (q.isNotEmpty) {
        return task.title.toLowerCase().contains(q) ||
            (task.description?.toLowerCase().contains(q) ?? false);
      }
      return true;
    }).toList();
  }

  /// 计算节点矩形：按前置节点重心排序同层节点减少交叉连线，并将每层垂直居中。
  Map<String, Rect> _computePositions(DagLayoutResult layout) {
    final orderedByLayer = <int, List<String>>{};
    layout.tasksByLayer.forEach((layer, ids) {
      orderedByLayer[layer] = [...ids];
    });
    final maxLayer = layout.tasksByLayer.keys.isEmpty
        ? 0
        : layout.tasksByLayer.keys.reduce(math.max);
    final positions = <String, Rect>{};
    for (var layer = 0; layer <= maxLayer; layer++) {
      final ids = orderedByLayer[layer];
      if (ids == null || ids.isEmpty) continue;
      if (layer > 0) {
        final barycenter = <String, double>{};
        for (var i = 0; i < ids.length; i++) {
          final id = ids[i];
          final depCenters = <double>[];
          for (final dep in widget.dependencies[id] ?? const <String>{}) {
            final r = positions[dep];
            if (r != null) depCenters.add(r.center.dy);
          }
          barycenter[id] = depCenters.isEmpty
              ? i.toDouble()
              : depCenters.reduce((a, b) => a + b) / depCenters.length;
        }
        final originalOrder = {for (var i = 0; i < ids.length; i++) ids[i]: i};
        ids.sort((a, b) {
          final c = barycenter[a]!.compareTo(barycenter[b]!);
          if (c != 0) return c;
          return originalOrder[a]!.compareTo(originalOrder[b]!);
        });
      }
      final layerHeight =
          ids.length * _nodeHeight + math.max(0, ids.length - 1) * _verticalGap;
      final rows = math.max(layout.maxRows, 1);
      final canvasHeight = math.max(
        240.0,
        _canvasPadding * 2 +
            rows * _nodeHeight +
            math.max(0, rows - 1) * _verticalGap,
      );
      final startY = math.max(_canvasPadding, (canvasHeight - layerHeight) / 2);
      for (var row = 0; row < ids.length; row++) {
        final x = _canvasPadding + layer * (_nodeWidth + _horizontalGap);
        final y = startY + row * (_nodeHeight + _verticalGap);
        positions[ids[row]] = Rect.fromLTWH(x, y, _nodeWidth, _nodeHeight);
      }
    }
    return positions;
  }

  void _applyTransformToCenter(Offset target, double scale) {
    if (_viewportSize.isEmpty) return;
    final s = scale.clamp(0.25, 2.5).toDouble();
    final tx = _viewportSize.width / 2 - target.dx * s;
    final ty = _viewportSize.height / 2 - target.dy * s;
    final m = Matrix4.diagonal3Values(s, s, 1.0);
    m.storage[12] = tx;
    m.storage[13] = ty;
    _transformController.value = m;
  }

  void _fitCanvas(Size canvasSize) {
    if (_viewportSize.isEmpty || canvasSize.isEmpty) return;
    final scaleX = (_viewportSize.width - 24) / canvasSize.width;
    final scaleY = (_viewportSize.height - 24) / canvasSize.height;
    final scale = math
        .min(1.0, math.min(scaleX, scaleY))
        .clamp(0.25, 1.0)
        .toDouble();
    final tx = (_viewportSize.width - canvasSize.width * scale) / 2;
    final ty = (_viewportSize.height - canvasSize.height * scale) / 2;
    final m = Matrix4.diagonal3Values(scale, scale, 1.0);
    m.storage[12] = tx;
    m.storage[13] = ty;
    _transformController.value = m;
  }

  void _zoomBy(double factor) {
    final current = _transformController.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(0.25, 2.5).toDouble();
    final viewportCenter = _viewportSize.center(Offset.zero);
    final sceneCenter = _transformController.toScene(viewportCenter);
    final m = Matrix4.diagonal3Values(next, next, 1.0);
    m.storage[12] = viewportCenter.dx - sceneCenter.dx * next;
    m.storage[13] = viewportCenter.dy - sceneCenter.dy * next;
    _transformController.value = m;
  }

  Future<void> _showScopeMenu(BuildContext buttonContext) async {
    final i18n = APPi18n.of(context)!;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    var pos = Offset.zero;
    if (box != null && overlay != null) {
      pos = box.localToGlobal(
        Offset(0, box.size.height + 6),
        ancestor: overlay,
      );
    }
    final value = await showGlassMenu<bool>(
      context: context,
      position: pos,
      items: [
        GlassPopupMenuItem<bool>(
          value: false,
          child: _scopeItemRow(!_mainOnly, i18n.dagScopeAll),
        ),
        GlassPopupMenuItem<bool>(
          value: true,
          child: _scopeItemRow(_mainOnly, i18n.dagScopeMain),
        ),
      ],
    );
    if (value != null && mounted) {
      setState(() => _mainOnly = value);
    }
  }

  Widget _scopeItemRow(bool selected, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_off_rounded,
          size: 16,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: scheme.onSurface)),
      ],
    );
  }

  Widget _buildToolbar(APPi18n i18n, ColorScheme scheme, bool isDark) {
    return GlassContainer(
      blur: 14,
      color: isDark ? Colors.black : Colors.white,
      opacity: isDark ? 0.14 : 0.32,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: Border.all(
        color: isDark
            ? Colors.white.withAlpha(36)
            : Colors.white.withAlpha(150),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 206,
            child: GlassContainer(
              blur: 0,
              color: isDark ? Colors.black : Colors.white,
              opacity: isDark ? 0.18 : 0.48,
              borderRadius: BorderRadius.circular(12),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              border: Border.all(color: scheme.outlineVariant.withAlpha(100)),
              child: SizedBox(
                height: 38,
                child: TextField(
                  key: const ValueKey('dag-search-field'),
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: TextStyle(fontSize: 13, color: scheme.onSurface),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: i18n.searchTasks,
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                    icon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : InkWell(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          Builder(
            builder: (buttonContext) => GlassButton(
              key: const ValueKey('dag-scope-button'),
              label: _mainOnly ? i18n.dagScopeMain : i18n.dagScopeAll,
              icon: Icons.filter_alt_outlined,
              primary: _mainOnly,
              onPressed: () => _showScopeMenu(buttonContext),
            ),
          ),
          Tooltip(
            message: _hideCompleted
                ? i18n.dagShowCompleted
                : i18n.dagHideCompleted,
            child: GlassIconButton(
              key: const ValueKey('dag-hide-completed'),
              icon: _hideCompleted
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              primary: _hideCompleted,
              semanticLabel: _hideCompleted
                  ? i18n.dagShowCompleted
                  : i18n.dagHideCompleted,
              size: 38,
              iconSize: 18,
              onPressed: () => setState(() => _hideCompleted = !_hideCompleted),
            ),
          ),
          if (widget.onAddTask != null)
            Tooltip(
              message: i18n.addTodo,
              child: GlassIconButton(
                key: const ValueKey('dag-add-task'),
                icon: Icons.add_task_rounded,
                semanticLabel: i18n.addTodo,
                size: 38,
                iconSize: 18,
                onPressed: widget.onAddTask,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildToolbar(i18n, scheme, isDark),
        const SizedBox(height: 12),
        Expanded(
          child: GlassContainer(
            blur: 12,
            color: isDark ? Colors.black : Colors.white,
            opacity: isDark ? 0.14 : 0.26,
            borderRadius: BorderRadius.circular(22),
            padding: EdgeInsets.zero,
            border: Border.all(
              color: isDark
                  ? Colors.white.withAlpha(36)
                  : Colors.white.withAlpha(150),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: widget.tasks.isEmpty
                    ? _buildEmpty(i18n, scheme)
                    : _buildCanvas(i18n, scheme, isDark),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(APPi18n i18n, ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_tree_outlined,
              size: 52,
              color: scheme.onSurfaceVariant.withAlpha(140),
            ),
            const SizedBox(height: 12),
            Text(
              i18n.noTasksForPlan,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (widget.onAddTask != null) ...[
              const SizedBox(height: 18),
              GlassButton(
                label: i18n.addTodo,
                icon: Icons.add_rounded,
                primary: true,
                onPressed: widget.onAddTask,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas(APPi18n i18n, ColorScheme scheme, bool isDark) {
    final filtered = _filteredTasks;
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          i18n.noResultsFound,
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    final layout = TaskPlanningLayout.computeDag(filtered, widget.dependencies);
    final positions = _computePositions(layout);
    final tasksById = {for (final t in filtered) t.id: t};
    final columns = math.max(1, layout.columnCount);
    final rows = math.max(1, layout.maxRows);
    final contentWidth = math.max(
      360.0,
      _canvasPadding * 2 +
          columns * _nodeWidth +
          math.max(0, columns - 1) * _horizontalGap,
    );
    final contentHeight = math.max(
      240.0,
      _canvasPadding * 2 +
          rows * _nodeHeight +
          math.max(0, rows - 1) * _verticalGap,
    );
    final canvasSize = Size(contentWidth, contentHeight);
    final edges = <(String, String)>[];
    for (final task in filtered) {
      for (final dep in widget.dependencies[task.id] ?? const <String>{}) {
        if (positions.containsKey(task.id) && positions.containsKey(dep)) {
          edges.add((dep, task.id));
        }
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportSize = constraints.biggest;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final highlight = widget.highlightedTaskId;
          if (highlight == null) {
            _centeredHighlightId = null;
          }
          if (highlight != null &&
              positions.containsKey(highlight) &&
              _centeredHighlightId != highlight) {
            _centeredHighlightId = highlight;
            _applyTransformToCenter(positions[highlight]!.center, 1.0);
            return;
          }
          if (!_initialFitDone) {
            _initialFitDone = true;
            _fitCanvas(canvasSize);
          }
        });

        return Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _transformController,
                constrained: false,
                minScale: 0.25,
                maxScale: 2.5,
                boundaryMargin: const EdgeInsets.all(240),
                child: SizedBox(
                  width: contentWidth,
                  height: contentHeight,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: DagEdgePainter(
                            edges: edges,
                            positions: positions,
                            completedIds: {
                              for (final task in filtered)
                                if (task.isCompleted) task.id,
                            },
                            defaultColor: isDark
                                ? Colors.white.withAlpha(78)
                                : scheme.onSurfaceVariant.withAlpha(110),
                            completeColor: AppColors.success.withAlpha(
                              isDark ? 200 : 175,
                            ),
                            highlightColor: scheme.primary,
                            highlightedTaskId: widget.highlightedTaskId,
                          ),
                        ),
                      ),
                      for (final task in filtered)
                        if (positions[task.id] != null)
                          Positioned.fromRect(
                            rect: positions[task.id]!,
                            child: _DagNodeCard(
                              key: ValueKey('dag-node-${task.id}'),
                              task: task,
                              dependencyCount:
                                  (widget.dependencies[task.id] ??
                                          const <String>{})
                                      .length,
                              remainingPrerequisites:
                                  (widget.dependencies[task.id] ??
                                          const <String>{})
                                      .where(
                                        (id) =>
                                            tasksById[id] != null &&
                                            !tasksById[id]!.isCompleted,
                                      )
                                      .length,
                              blocked: _isBlocked(task, tasksById),
                              highlighted: widget.highlightedTaskId == task.id,
                              onTap: widget.onTaskTap == null
                                  ? null
                                  : () => widget.onTaskTap!(task),
                              onSecondaryTap: widget.onTaskSecondaryTap,
                              onToggle: widget.onTaskToggle == null
                                  ? null
                                  : () => widget.onTaskToggle!(task),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            // 右下角玻璃缩放控制条。
            Positioned(
              right: 12,
              bottom: 12,
              child: GlassContainer(
                blur: 16,
                color: isDark ? Colors.black : Colors.white,
                opacity: isDark ? 0.22 : 0.5,
                borderRadius: BorderRadius.circular(14),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                border: Border.all(color: scheme.outlineVariant.withAlpha(100)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassIconButton(
                      key: const ValueKey('dag-zoom-out'),
                      icon: Icons.remove_rounded,
                      semanticLabel: '-',
                      size: 30,
                      iconSize: 16,
                      blur: 0,
                      onPressed: () => _zoomBy(1 / 1.2),
                    ),
                    GlassIconButton(
                      key: const ValueKey('dag-zoom-in'),
                      icon: Icons.add_rounded,
                      semanticLabel: '+',
                      size: 30,
                      iconSize: 16,
                      blur: 0,
                      onPressed: () => _zoomBy(1.2),
                    ),
                    Tooltip(
                      message: i18n.dagFitView,
                      child: GlassIconButton(
                        key: const ValueKey('dag-fit-view'),
                        icon: Icons.fit_screen_rounded,
                        semanticLabel: i18n.dagFitView,
                        size: 30,
                        iconSize: 16,
                        blur: 0,
                        onPressed: () => _fitCanvas(canvasSize),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  bool _isBlocked(TaskModel task, Map<String, TaskModel> tasksById) {
    if (task.isCompleted) return false;
    for (final depId in widget.dependencies[task.id] ?? const <String>{}) {
      final dep = tasksById[depId];
      if (dep != null && !dep.isCompleted) return true;
    }
    return false;
  }
}

class _DagNodeCard extends StatelessWidget {
  final TaskModel task;
  final int dependencyCount;
  final int remainingPrerequisites;
  final bool blocked;
  final bool highlighted;
  final VoidCallback? onTap;
  final void Function(TaskModel task, Offset globalPosition)? onSecondaryTap;
  final VoidCallback? onToggle;

  const _DagNodeCard({
    super.key,
    required this.task,
    required this.dependencyCount,
    required this.remainingPrerequisites,
    required this.blocked,
    required this.highlighted,
    this.onTap,
    this.onSecondaryTap,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = taskStatusAccent(task, blocked, scheme);
    final statusIcon = taskStatusIcon(task, blocked);
    final statusLabel = taskStatusLabel(task, blocked, i18n);
    final duration = task.estimatedDuration;
    final borderColor = highlighted
        ? scheme.primary
        : accent.withAlpha(isDark ? 130 : 105);

    return GlassContainer(
      blur: 0,
      color: isDark ? const Color(0xFF17232D) : Colors.white,
      opacity: isDark ? 0.88 : 0.9,
      borderRadius: BorderRadius.circular(18),
      padding: EdgeInsets.zero,
      border: Border.all(color: borderColor, width: highlighted ? 2.2 : 1.2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          onSecondaryTapDown: onSecondaryTap == null
              ? null
              : (details) => onSecondaryTap!(task, details.globalPosition),
          onLongPress: onSecondaryTap == null
              ? null
              : () {
                  final box = context.findRenderObject() as RenderBox?;
                  final origin =
                      box?.localToGlobal(box.size.center(Offset.zero)) ??
                      Offset.zero;
                  onSecondaryTap!(task, origin);
                },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 24,
                  child: Row(
                    children: [
                      Icon(statusIcon, size: 15, color: accent),
                      const SizedBox(width: 5),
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
                      if (onToggle != null)
                        GlassIconButton(
                          key: ValueKey('dag-toggle-${task.id}'),
                          icon: task.isCompleted
                              ? Icons.undo_rounded
                              : Icons.check_rounded,
                          onPressed: onToggle,
                          semanticLabel: task.isCompleted
                              ? i18n.markIncomplete
                              : i18n.completeTask,
                          size: 24,
                          iconSize: 13,
                          primary: !task.isCompleted,
                          blur: 0,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: task.isCompleted
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                ),
                SizedBox(
                  height: 18,
                  child: Row(
                    children: [
                      if (duration != null) ...[
                        Icon(
                          Icons.schedule_rounded,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$duration ${i18n.min}',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (dependencyCount > 0) ...[
                        Icon(
                          blocked
                              ? Icons.lock_outline_rounded
                              : Icons.link_rounded,
                          size: 12,
                          color: blocked ? accent : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            blocked
                                ? i18n.remainingPrerequisites(
                                    remainingPrerequisites,
                                  )
                                : '$dependencyCount',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: blocked
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: blocked ? accent : scheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 依赖箭头绘制器：端点与箭头都落在卡片之间的间隙中，不被卡片遮住。
class DagEdgePainter extends CustomPainter {
  final List<(String, String)> edges;
  final Map<String, Rect> positions;
  final Set<String> completedIds;
  final Color defaultColor;
  final Color completeColor;
  final Color highlightColor;
  final String? highlightedTaskId;

  const DagEdgePainter({
    required this.edges,
    required this.positions,
    required this.completedIds,
    required this.defaultColor,
    required this.completeColor,
    required this.highlightColor,
    this.highlightedTaskId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final (fromId, toId) in edges) {
      final from = positions[fromId];
      final to = positions[toId];
      if (from == null || to == null) continue;
      final isConnected =
          highlightedTaskId != null &&
          (fromId == highlightedTaskId || toId == highlightedTaskId);
      final isDimmed = highlightedTaskId != null && !isConnected;
      final baseColor = isConnected
          ? highlightColor
          : (completedIds.contains(fromId) ? completeColor : defaultColor);
      final color = isDimmed ? baseColor.withAlpha(50) : baseColor;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isConnected ? 2.5 : 1.8
        ..strokeCap = StrokeCap.round;
      final start = Offset(from.right + 2.5, from.center.dy);
      final end = Offset(to.left - 3.5, to.center.dy);
      final dx = math.max(26.0, (end.dx - start.dx).abs() * 0.45);
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(start.dx + dx, start.dy, end.dx - dx, end.dy, end.dx, end.dy);
      canvas.drawPath(path, paint);
      final arrow = Path()
        ..moveTo(end.dx + 1.5, end.dy)
        ..lineTo(end.dx - 7, end.dy - 4.5)
        ..lineTo(end.dx - 7, end.dy + 4.5)
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
      canvas.drawCircle(start, 2.8, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant DagEdgePainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.positions != positions ||
        oldDelegate.completedIds != completedIds ||
        oldDelegate.defaultColor != defaultColor ||
        oldDelegate.completeColor != completeColor ||
        oldDelegate.highlightColor != highlightColor ||
        oldDelegate.highlightedTaskId != highlightedTaskId;
  }
}
