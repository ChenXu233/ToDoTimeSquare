import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/repositories/todo_repository.dart';
import '../../../providers/todo_provider.dart';

/// 打开 DAG 依赖管理对话框（勾选当前任务的前置任务）。
Future<bool?> showDependencyDialog(
  BuildContext context, {
  required TaskModel task,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _DependencyDialog(task: task),
  );
}

class _DependencyDialog extends StatefulWidget {
  final TaskModel task;
  const _DependencyDialog({required this.task});

  @override
  State<_DependencyDialog> createState() => _DependencyDialogState();
}

class _DependencyDialogState extends State<_DependencyDialog> {
  late Set<String> _selected;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selected = {...context.read<TodoProvider>().dependenciesOf(widget.task.id)};
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final provider = context.read<TodoProvider>();
    final ok = await provider.setDependenciesFor(widget.task.id, _selected);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = APPi18n.of(context)!.dependencyInvalidCycle;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final provider = context.watch<TodoProvider>();
    final candidates = provider.todos
        .where((t) => t.id != widget.task.id)
        .toList();
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(i18n.manageDependencies),
          const SizedBox(height: 4),
          Text(
            widget.task.title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              i18n.prerequisites,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(i18n.noPrerequisites),
              )
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final candidate = candidates[index];
                      return CheckboxListTile(
                        key: ValueKey('dependency-option-${candidate.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _selected.contains(candidate.id),
                        title: Text(
                          candidate.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: candidate.isCompleted
                            ? Text(i18n.completed)
                            : null,
                        onChanged: _saving
                            ? null
                            : (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selected.add(candidate.id);
                                  } else {
                                    _selected.remove(candidate.id);
                                  }
                                  _error = null;
                                });
                              },
                      );
                    },
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: colorScheme.error, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(i18n.cancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(i18n.save),
        ),
      ],
    );
  }
}
