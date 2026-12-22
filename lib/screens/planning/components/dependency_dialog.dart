import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/repositories/todo_repository.dart';
import '../../../providers/todo_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';

/// 打开 DAG 依赖管理对话框（勾选当前任务的前置任务）。
Future<bool?> showDependencyDialog(
  BuildContext context, {
  required TaskModel task,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: APPi18n.of(context)!.manageDependencies,
    barrierColor: Colors.black.withAlpha(isDark ? 70 : 26),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, animation, secondaryAnimation) =>
        _DependencyDialog(task: task),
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

class _DependencyDialog extends StatefulWidget {
  final TaskModel task;
  const _DependencyDialog({required this.task});

  @override
  State<_DependencyDialog> createState() => _DependencyDialogState();
}

class _DependencyDialogState extends State<_DependencyDialog> {
  final TextEditingController _searchController = TextEditingController();
  late Set<String> _selected;
  String _query = '';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = {
      ...context.read<TodoProvider>().dependenciesOf(widget.task.id),
    };
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final i18n = APPi18n.of(context)!;
    setState(() {
      _saving = true;
      _error = null;
    });
    final provider = context.read<TodoProvider>();
    final ok = await provider.setDependenciesFor(widget.task.id, _selected);
    if (!mounted) return;
    if (ok) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context, true);
      messenger?.showSnackBar(SnackBar(content: Text(i18n.dependenciesSaved)));
    } else {
      setState(() {
        _saving = false;
        _error = i18n.dependencyInvalidCycle;
      });
    }
  }

  void _toggle(String id) {
    if (_saving) return;
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
      _error = null;
    });
  }

  Widget _buildCandidateRow(
    TaskModel candidate,
    bool isDark,
    ColorScheme scheme,
  ) {
    final i18n = APPi18n.of(context)!;
    final checked = _selected.contains(candidate.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: checked
                ? scheme.primary.withAlpha(isDark ? 36 : 24)
                : (isDark
                      ? Colors.white.withAlpha(12)
                      : Colors.black.withAlpha(6)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: checked
                  ? scheme.primary.withAlpha(130)
                  : scheme.outlineVariant.withAlpha(80),
            ),
          ),
          child: InkWell(
            key: ValueKey('dependency-option-${candidate.id}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _toggle(candidate.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: checked ? scheme.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: checked ? scheme.primary : scheme.outlineVariant,
                        width: 1.5,
                      ),
                    ),
                    child: checked
                        ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          candidate.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (candidate.isCompleted)
                          Text(
                            i18n.completed,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.success,
                            ),
                          ),
                      ],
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

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final provider = context.watch<TodoProvider>();
    final currentTask =
        provider.todos.where((t) => t.id == widget.task.id).firstOrNull ??
        widget.task;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final totalCandidates = provider.todos
        .where((t) => t.id != currentTask.id)
        .length;
    final candidates =
        provider.todos.where((t) => t.id != currentTask.id).where((t) {
          if (_query.isEmpty) return true;
          final q = _query.toLowerCase();
          return t.title.toLowerCase().contains(q) ||
              (t.description?.toLowerCase().contains(q) ?? false);
        }).toList()..sort((a, b) {
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          return a.title.compareTo(b.title);
        });

    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 500, maxHeight: maxHeight),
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
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              i18n.manageDependencies,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                currentTask.title,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GlassIconButton(
                        icon: Icons.close_rounded,
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        semanticLabel: i18n.cancel,
                        size: 32,
                        iconSize: 16,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (totalCandidates > 0) ...[
                    GlassContainer(
                      blur: 0,
                      color: isDark ? Colors.black : Colors.white,
                      opacity: isDark ? 0.2 : 0.5,
                      borderRadius: BorderRadius.circular(12),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      border: Border.all(
                        color: scheme.outlineVariant.withAlpha(100),
                      ),
                      child: TextField(
                        key: const ValueKey('dependency-search-field'),
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _query = value.trim()),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: scheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          icon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: scheme.primary,
                          ),
                          hintText: i18n.searchTasks,
                          hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                          suffixIcon: _query.isEmpty
                              ? null
                              : InkWell(
                                  onTap: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    '${i18n.prerequisites} (${_selected.length})',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: totalCandidates == 0
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                i18n.noPrerequisites,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : candidates.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                i18n.noResultsFound,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(right: 4),
                              itemCount: candidates.length,
                              itemBuilder: (context, index) =>
                                  _buildCandidateRow(
                                    candidates[index],
                                    isDark,
                                    scheme,
                                  ),
                            ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer.withAlpha(
                          isDark ? 120 : 170,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 16,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: scheme.onErrorContainer,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GlassButton(
                        label: i18n.cancel,
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 10),
                      GlassButton(
                        key: const ValueKey('dependency-save-button'),
                        label: _saving ? '...' : i18n.save,
                        icon: Icons.check_rounded,
                        primary: true,
                        onPressed: _saving ? null : _save,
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
