import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../widgets/glass/glass_button.dart';
import '../../../widgets/glass/glass_container.dart';
import '../../../widgets/glass/glass_dropdown.dart';
import '../../../models/repositories/todo_repository.dart';
import '../../../providers/ai_settings_provider.dart';
import '../../../providers/todo_provider.dart';
import '../../../services/ai_config.dart';
import '../../../services/task_planning_agent.dart';

/// 打开 AI 任务 Agent 对话框：拆解任务并按时间块排期。
Future<void> showTaskAgentDialog(
  BuildContext context, {
  TaskModel? initialTask,
}) async {
  final ids = await showDialog<List<String>>(
    context: context,
    builder: (context) => TaskAgentDialog(initialTask: initialTask),
  );
  if (!context.mounted || ids == null) return;
  final i18n = APPi18n.of(context)!;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(i18n.aiApplied(ids.length))));
}

class TaskAgentDialog extends StatefulWidget {
  final TaskModel? initialTask;
  final TaskPlanningAgent? agent;
  final DateTime? now;

  const TaskAgentDialog({super.key, this.initialTask, this.agent, this.now});

  @override
  State<TaskAgentDialog> createState() => _TaskAgentDialogState();
}

class _TaskAgentDialogState extends State<TaskAgentDialog> {
  static const List<int> _blockOptions = [25, 30, 45, 60, 90];

  final _instructionController = TextEditingController();
  String? _selectedTaskId;
  late DateTime _anchor;
  int _blockMinutes = 45;
  bool _loading = false;
  bool _applying = false;
  String? _error;
  TaskPlanSchedule? _schedule;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedTaskId = widget.initialTask?.isCompleted == true
        ? null
        : widget.initialTask?.id;
    _anchor = _roundUpToFive(_now.add(const Duration(minutes: 1)));
  }

  @override
  void dispose() {
    _instructionController.dispose();
    super.dispose();
  }

  static DateTime _roundUpToFive(DateTime value) {
    final base = DateTime(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
    );
    final remainder = base.minute % 5;
    var rounded = base.subtract(Duration(minutes: remainder));
    if (value.isAfter(rounded)) {
      rounded = rounded.add(const Duration(minutes: 5));
    }
    return rounded;
  }

  TaskModel? _resolveTask(List<TaskModel> incomplete) {
    if (_selectedTaskId != null) {
      for (final task in incomplete) {
        if (task.id == _selectedTaskId) return task;
      }
    }
    return incomplete.isEmpty ? null : incomplete.first;
  }

  Future<void> _pickAnchor() async {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: _anchor.isBefore(today) ? today : _anchor,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_anchor),
    );
    if (time == null || !mounted) return;
    setState(() {
      _anchor = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _schedule = null;
      _error = null;
    });
  }

  Future<void> _generate() async {
    if (_loading) return;
    final i18n = APPi18n.of(context)!;
    final provider = context.read<TodoProvider>();
    final incomplete = provider.todos.where((t) => !t.isCompleted).toList();
    final task = _resolveTask(incomplete);
    if (task == null) {
      setState(() => _error = i18n.aiNoTasksToPlan);
      return;
    }
    _selectedTaskId = task.id;
    if (widget.agent == null && !context.read<AISettingsProvider>().hasApiKey) {
      setState(() => _error = i18n.aiNoApiKey);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _schedule = null;
    });
    try {
      final agent =
          widget.agent ?? TaskPlanningAgent(AIConfig.createProvider());
      final schedule = await agent.planAndSchedule(
        title: task.title,
        description: task.description,
        instruction: _instructionController.text,
        maxBlockMinutes: _blockMinutes,
        anchor: _anchor,
        existingTasks: provider.todos.where((t) => t.id != task.id).toList(),
        now: _now,
      );
      if (!mounted) return;
      setState(() => _schedule = schedule);
    } on AgentPlanningException catch (e) {
      if (!mounted) return;
      setState(() => _error = i18n.aiError(e.message));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = i18n.aiError(e.toString()));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    final schedule = _schedule;
    if (schedule == null || _applying) return;
    final i18n = APPi18n.of(context)!;
    final provider = context.read<TodoProvider>();
    final incomplete = provider.todos.where((t) => !t.isCompleted).toList();
    final task = _resolveTask(incomplete);
    if (task == null) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final idsByBlock = <int, String>{};
      for (final block in schedule.blocks) {
        final id = await provider.addTodo(
          block.displayTitle,
          description: block.description.isEmpty ? null : block.description,
          estimatedDuration: block.estimatedMinutes,
          importance: TodoImportance.values[block.importance.clamp(0, 2)],
          plannedStartTime: block.startTime,
          parentId: task.id,
        );
        idsByBlock[block.index] = id;
      }
      for (final block in schedule.blocks) {
        for (final dependencyIndex in block.dependsOn) {
          final saved = await provider.addDependency(
            idsByBlock[block.index]!,
            idsByBlock[dependencyIndex]!,
          );
          if (!saved) {
            throw const AgentPlanningException(
              'dependency_save_failed',
              '保存任务依赖失败',
            );
          }
        }
      }
      if (!mounted) return;
      Navigator.pop(context, idsByBlock.values.toList());
    } on AgentPlanningException catch (e) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = i18n.aiError(e.message);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = i18n.aiError(e.toString());
      });
    }
  }

  String _formatDateTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
  }

  String _formatTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(value.hour)}:${two(value.minute)}';
  }

  InputDecoration _glassFieldDecoration(ColorScheme scheme) {
    return InputDecoration(
      border: InputBorder.none,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );
  }

  Widget _glassDropdownBox({
    required Widget child,
    bool isDark = false,
    ColorScheme? scheme,
  }) {
    final s = scheme ?? Theme.of(context).colorScheme;
    return GlassContainer(
      blur: 0,
      color: isDark ? Colors.black : Colors.white,
      opacity: isDark ? 0.2 : 0.4,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      border: Border.all(color: s.outlineVariant.withAlpha(110)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final provider = context.watch<TodoProvider>();
    final hasApiKey = context.watch<AISettingsProvider>().hasApiKey;
    final incomplete = provider.todos.where((t) => !t.isCompleted).toList();
    final selectedTask = _resolveTask(incomplete);
    final schedule = _schedule;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dropdownColor = isDark ? const Color(0xFF2C2C2C) : Colors.white;

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 700,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: GlassContainer(
            padding: EdgeInsets.zero,
            blur: 24,
            color: isDark ? const Color(0xFF1B242E) : Colors.white,
            opacity: isDark ? 0.74 : 0.86,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark ? Colors.white.withAlpha(42) : Colors.white,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          i18n.aiDialogTitle,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        icon: Icons.close_rounded,
                        onPressed: _loading || _applying
                            ? null
                            : () => Navigator.pop(context),
                        semanticLabel: i18n.cancel,
                        size: 32,
                        iconSize: 16,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (incomplete.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                i18n.aiNoTasksToPlan,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          else ...[
                            Text(
                              i18n.aiTaskLabel,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(height: 6),
                            _glassDropdownBox(
                              isDark: isDark,
                              scheme: scheme,
                              child: GlassDropdownFormField<String>(
                                key: const ValueKey('agent-task-dropdown'),
                                value: selectedTask?.id,
                                items: [
                                  for (final task in incomplete)
                                    DropdownMenuItem<String>(
                                      value: task.id,
                                      child: Text(
                                        task.parentId == null
                                            ? task.title
                                            : '↳ ${task.title}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                hint: selectedTask != null
                                    ? Text(selectedTask.title)
                                    : null,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: scheme.onSurface,
                                ),
                                onChanged: _loading || _applying
                                    ? null
                                    : (value) => setState(() {
                                        _selectedTaskId = value;
                                        _schedule = null;
                                        _error = null;
                                      }),
                                decoration: _glassFieldDecoration(scheme),
                                dropdownColor: dropdownColor,
                              ),
                            ),
                            if (selectedTask?.description != null &&
                                selectedTask!.description!
                                    .trim()
                                    .isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                selectedTask.description!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final anchorField = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      i18n.aiStartTimeLabel,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    const SizedBox(height: 6),
                                    GlassButton(
                                      key: const ValueKey(
                                        'agent-anchor-button',
                                      ),
                                      onPressed: _loading || _applying
                                          ? null
                                          : _pickAnchor,
                                      icon: Icons.event_rounded,
                                      label: _formatDateTime(_anchor),
                                      height: 42,
                                    ),
                                  ],
                                );
                                final blockField = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      i18n.aiBlockSizeLabel,
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    const SizedBox(height: 6),
                                    _glassDropdownBox(
                                      isDark: isDark,
                                      scheme: scheme,
                                      child: GlassDropdownFormField<int>(
                                        key: const ValueKey(
                                          'agent-block-dropdown',
                                        ),
                                        value: _blockMinutes,
                                        items: [
                                          for (final value in _blockOptions)
                                            DropdownMenuItem<int>(
                                              value: value,
                                              child: Text('$value ${i18n.min}'),
                                            ),
                                        ],
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: scheme.onSurface,
                                        ),
                                        onChanged: _loading || _applying
                                            ? null
                                            : (value) {
                                                if (value == null) return;
                                                setState(() {
                                                  _blockMinutes = value;
                                                  _schedule = null;
                                                  _error = null;
                                                });
                                              },
                                        decoration: _glassFieldDecoration(
                                          scheme,
                                        ),
                                        dropdownColor: dropdownColor,
                                      ),
                                    ),
                                  ],
                                );
                                if (constraints.maxWidth < 480) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      anchorField,
                                      SizedBox(height: 12),
                                      blockField,
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: anchorField),
                                    const SizedBox(width: 12),
                                    Expanded(child: blockField),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _instructionController,
                              enabled: !_loading && !_applying,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: i18n.aiInstructionLabel,
                                hintText: i18n.aiInstructionHint,
                                filled: true,
                                fillColor: isDark
                                    ? Colors.white.withAlpha(12)
                                    : Colors.black.withAlpha(10),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: scheme.outlineVariant.withAlpha(110),
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: scheme.primary),
                                ),
                              ),
                            ),
                            if (widget.agent == null && !hasApiKey) ...[
                              const SizedBox(height: 10),
                              Text(
                                i18n.aiNoApiKey,
                                style: TextStyle(
                                  color: scheme.error,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: scheme.errorContainer.withAlpha(150),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: scheme.onErrorContainer,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                          if (_loading) ...[
                            const SizedBox(height: 18),
                            const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Center(
                              child: Text(
                                i18n.aiLoading,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                          if (schedule != null) ...[
                            const SizedBox(height: 18),
                            GlassContainer(
                              blur: 0,
                              color: scheme.primary,
                              opacity: isDark ? 0.16 : 0.12,
                              borderRadius: BorderRadius.circular(12),
                              padding: const EdgeInsets.all(12),
                              border: Border.all(
                                color: scheme.primary.withAlpha(70),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    i18n.aiSummary,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    schedule.summary,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${i18n.aiPreviewTitle} (${schedule.blocks.length})',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            ..._sortedPreviewBlocks(schedule).map(
                              (block) => _PreviewBlockTile(
                                block: block,
                                startLabel: _formatTime(block.startTime),
                                endLabel: _formatTime(block.endTime),
                                dependencyLabel: block.dependsOn.isEmpty
                                    ? null
                                    : '${i18n.prerequisites}: ${block.dependsOn.map((i) => '#${i + 1}').join(', ')}',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      GlassButton(
                        label: i18n.cancel,
                        onPressed: _loading || _applying
                            ? null
                            : () => Navigator.pop(context),
                      ),
                      GlassButton(
                        key: const ValueKey('agent-generate-button'),
                        onPressed: _loading || _applying || incomplete.isEmpty
                            ? null
                            : _generate,
                        icon: Icons.auto_awesome_rounded,
                        iconWidget: _loading
                            ? SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: scheme.primary,
                                ),
                              )
                            : null,
                        label: schedule == null
                            ? i18n.aiGenerate
                            : i18n.aiRegenerate,
                      ),
                      if (schedule != null)
                        GlassButton(
                          key: const ValueKey('agent-apply-button'),
                          onPressed: _loading || _applying ? null : _apply,
                          icon: Icons.check_rounded,
                          iconWidget: _applying
                              ? SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: scheme.primary,
                                  ),
                                )
                              : null,
                          primary: true,
                          label: i18n.aiApply,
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

  List<ScheduledTaskBlock> _sortedPreviewBlocks(TaskPlanSchedule schedule) {
    final blocks = [...schedule.blocks];
    blocks.sort((a, b) {
      final byStart = a.startTime.compareTo(b.startTime);
      return byStart != 0 ? byStart : a.index.compareTo(b.index);
    });
    return blocks;
  }
}

class _PreviewBlockTile extends StatelessWidget {
  final ScheduledTaskBlock block;
  final String startLabel;
  final String endLabel;
  final String? dependencyLabel;

  const _PreviewBlockTile({
    required this.block,
    required this.startLabel,
    required this.endLabel,
    this.dependencyLabel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final i18n = APPi18n.of(context)!;
    return GlassContainer(
      blur: 0,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      opacity: Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.42,
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: scheme.outlineVariant.withAlpha(110)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$startLabel–$endLabel',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '#${block.index + 1} ${block.title}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (block.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    block.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      '${block.estimatedMinutes} ${i18n.min}',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (block.blockCount > 1)
                      Text(
                        '${i18n.blockLabel} ${block.blockNumber}/${block.blockCount}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (dependencyLabel != null)
                      Text(
                        dependencyLabel!,
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
