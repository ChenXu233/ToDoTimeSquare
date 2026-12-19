import 'dart:convert';
import '../models/repositories/todo_repository.dart';
import 'ai_provider.dart';

/// 任务 Agent 规划/调度失败。
class AgentPlanningException implements Exception {
  final String code;
  final String message;

  const AgentPlanningException(this.code, this.message);

  @override
  String toString() => 'AgentPlanningException($code): $message';
}

/// AI 返回的一个子任务草稿。
class AgentSubtaskDraft {
  final String title;
  final String description;
  final int estimatedMinutes;
  final int importance;
  final List<int> dependsOn;

  const AgentSubtaskDraft({
    required this.title,
    this.description = '',
    required this.estimatedMinutes,
    this.importance = 1,
    this.dependsOn = const [],
  });
}

/// AI 返回的任务拆解草稿（尚未排期）。
class AgentPlanDraft {
  final String summary;
  final List<AgentSubtaskDraft> subtasks;

  const AgentPlanDraft({required this.summary, required this.subtasks});
}

/// 已被占用的时间段（来自现有排期）。
class TaskScheduleInterval {
  final DateTime start;
  final DateTime end;

  const TaskScheduleInterval({required this.start, required this.end});
}

/// 排期后的一个时间块（应用后对应一个子任务）。
class ScheduledTaskBlock {
  final int index;
  final int sourceIndex;
  final int blockNumber;
  final int blockCount;
  final String title;
  final String description;
  final int estimatedMinutes;
  final int importance;
  final DateTime startTime;
  final DateTime endTime;

  /// 依赖的块索引（在本次排期的 blocks 中，0-based）。
  final List<int> dependsOn;

  const ScheduledTaskBlock({
    required this.index,
    required this.sourceIndex,
    required this.blockNumber,
    required this.blockCount,
    required this.title,
    required this.description,
    required this.estimatedMinutes,
    required this.importance,
    required this.startTime,
    required this.endTime,
    required this.dependsOn,
  });

  /// 超长任务被拆成多块时用于保存/展示的标题。
  String get displayTitle =>
      blockCount > 1 ? '$title · $blockNumber/$blockCount' : title;
}

/// 完整排期方案。
class TaskPlanSchedule {
  final String summary;
  final List<ScheduledTaskBlock> blocks;
  final DateTime anchor;

  const TaskPlanSchedule({
    required this.summary,
    required this.blocks,
    required this.anchor,
  });
}

/// 把任务交给 AI 拆解为可执行子任务，并按时间块排期。
class TaskPlanningAgent {
  final AIProvider _provider;

  TaskPlanningAgent(this._provider);

  /// 调用 AI 并校验结果，然后生成排期。
  Future<TaskPlanSchedule> planAndSchedule({
    required String title,
    String? description,
    String? instruction,
    required int maxBlockMinutes,
    DateTime? anchor,
    List<TaskModel> existingTasks = const [],
    DateTime? now,
    int bufferMinutes = 5,
    int dayStartHour = 8,
    int dayEndHour = 22,
  }) async {
    final currentTime = now ?? DateTime.now();
    final draft = await generatePlan(
      title: title,
      description: description,
      instruction: instruction,
      maxBlockMinutes: maxBlockMinutes,
      existingTasks: existingTasks,
      now: currentTime,
    );
    final occupied = <TaskScheduleInterval>[];
    for (final task in existingTasks) {
      if (task.isCompleted) continue;
      final start = task.plannedStartTime;
      if (start == null) continue;
      final minutes = task.estimatedDuration ?? 30;
      if (minutes <= 0) continue;
      occupied.add(
        TaskScheduleInterval(
          start: start,
          end: start.add(Duration(minutes: minutes)),
        ),
      );
    }
    return schedulePlan(
      draft,
      anchor: anchor ?? currentTime,
      maxBlockMinutes: maxBlockMinutes,
      bufferMinutes: bufferMinutes,
      dayStartHour: dayStartHour,
      dayEndHour: dayEndHour,
      busyIntervals: occupied,
      now: currentTime,
    );
  }

  /// 请求 AI 返回严格 JSON 拆解方案并解析校验。
  Future<AgentPlanDraft> generatePlan({
    required String title,
    String? description,
    String? instruction,
    required int maxBlockMinutes,
    List<TaskModel> existingTasks = const [],
    DateTime? now,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const AgentPlanningException('empty_title', '任务标题不能为空');
    }
    if (maxBlockMinutes <= 0) {
      throw const AgentPlanningException('invalid_block_size', '时间块长度必须大于 0');
    }
    final prompt = _buildPrompt(
      title: trimmedTitle,
      description: description?.trim() ?? '',
      instruction: instruction?.trim() ?? '',
      maxBlockMinutes: maxBlockMinutes,
      existingTasks: existingTasks,
      now: now ?? DateTime.now(),
    );
    final response = await _provider.complete(prompt);
    if (response == null || response.trim().isEmpty) {
      throw const AgentPlanningException(
        'ai_unavailable',
        'AI 服务未返回有效内容，请检查 API Key、模型与网络设置',
      );
    }
    return parseResponse(response);
  }

  String _buildPrompt({
    required String title,
    required String description,
    required String instruction,
    required int maxBlockMinutes,
    required List<TaskModel> existingTasks,
    required DateTime now,
  }) {
    final scheduled = existingTasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.plannedStartTime != null &&
              (t.estimatedDuration ?? 0) > 0,
        )
        .take(25)
        .map((t) =>
            '- ${t.title} @ ${t.plannedStartTime!.toIso8601String()} for ${t.estimatedDuration} min')
        .join('\n');
    return '''You are a task-planning agent embedded in a productivity app.
Current local time: ${now.toIso8601String()}

Task to break down: $title
${description.isNotEmpty ? 'Task details: $description' : ''}
${instruction.isNotEmpty ? 'Additional user instructions: $instruction' : ''}
Break the task into 2-8 concrete, actionable subtasks that a single person can execute in focused time blocks. Each subtask must fit in at most $maxBlockMinutes minutes. Estimate realistic durations in minutes (minimum 5). Use depends_on to list 0-based indices of subtasks that must finish before that subtask can start; only add real dependencies and never create cycles. Do not reference existing tasks by ID.

${scheduled.isNotEmpty ? 'Existing scheduled blocks to avoid colliding with:\n$scheduled\n' : ''}
Return ONLY valid JSON (no markdown, no commentary) with this exact shape:
{
  "summary": "Short plan summary",
  "subtasks": [
    {
      "title": "Short actionable title",
      "description": "What to do in this block",
      "estimated_minutes": 30,
      "importance": 1,
      "depends_on": []
    }
  ]
}
importance is 0 (low), 1 (medium) or 2 (high).''';
  }

  /// 从容错角度解析 AI 返回（支持 ```json 代码块与前后说明文字）。
  AgentPlanDraft parseResponse(String response) {
    final trimmed = response.trim();
    String jsonText = trimmed;
    final fenced = RegExp(
      r'```(?:json)?\s*([\s\S]*?)```',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (fenced != null) {
      jsonText = fenced.group(1)!.trim();
    } else {
      final first = trimmed.indexOf('{');
      final last = trimmed.lastIndexOf('}');
      if (first != -1 && last > first) {
        jsonText = trimmed.substring(first, last + 1);
      }
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw const AgentPlanningException(
        'invalid_json',
        'AI 返回的内容不是有效 JSON，请重试',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AgentPlanningException('invalid_plan', 'AI 返回的计划格式不正确');
    }
    final rawSubtasks = decoded['subtasks'];
    if (rawSubtasks is! List || rawSubtasks.isEmpty) {
      throw const AgentPlanningException('invalid_plan', 'AI 没有返回任何子任务');
    }
    if (rawSubtasks.length > 30) {
      throw const AgentPlanningException('too_many_subtasks', 'AI 返回的子任务过多');
    }

    final drafts = <AgentSubtaskDraft>[];
    for (var i = 0; i < rawSubtasks.length; i++) {
      final item = rawSubtasks[i];
      if (item is! Map) {
        throw AgentPlanningException('invalid_plan', '第 ${i + 1} 个子任务格式不正确');
      }
      final rawTitle = item['title'];
      if (rawTitle is! String || rawTitle.trim().isEmpty) {
        throw AgentPlanningException('invalid_plan', '第 ${i + 1} 个子任务缺少标题');
      }
      final rawDescription = item['description'];
      final description = rawDescription is String ? rawDescription.trim() : '';
      final rawMinutes = item['estimated_minutes'];
      final minutes = rawMinutes is num
          ? rawMinutes.round().clamp(1, 480)
          : 30;
      final rawImportance = item['importance'];
      final importance = rawImportance is num
          ? rawImportance.round().clamp(0, 2)
          : 1;
      final rawDeps = item['depends_on'];
      final deps = <int>{};
      if (rawDeps is List) {
        for (final dep in rawDeps) {
          final depIndex = dep is num
              ? dep.toInt()
              : (dep is String ? int.tryParse(dep) : null);
          if (depIndex == null ||
              depIndex < 0 ||
              depIndex >= rawSubtasks.length) {
            throw AgentPlanningException(
              'invalid_dependency',
              '第 ${i + 1} 个子任务的依赖索引无效',
            );
          }
          if (depIndex == i) {
            throw AgentPlanningException(
              'self_dependency',
              '第 ${i + 1} 个子任务不能依赖自己',
            );
          }
          deps.add(depIndex);
        }
      }
      final titleValue = rawTitle.trim();
      drafts.add(
        AgentSubtaskDraft(
          title: titleValue.length > 500
              ? titleValue.substring(0, 500)
              : titleValue,
          description: description,
          estimatedMinutes: minutes,
          importance: importance,
          dependsOn: deps.toList()..sort(),
        ),
      );
    }

    if (_hasIndexCycle(drafts)) {
      throw const AgentPlanningException(
        'dependency_cycle',
        'AI 返回了循环依赖，请重新生成',
      );
    }
    final rawSummary = decoded['summary'];
    final summary = rawSummary is String && rawSummary.trim().isNotEmpty
        ? rawSummary.trim()
        : drafts.map((d) => d.title).join(' -> ');
    return AgentPlanDraft(summary: summary, subtasks: drafts);
  }

  static bool _hasIndexCycle(List<AgentSubtaskDraft> drafts) {
    final state = List<int>.filled(drafts.length, 0);
    bool visit(int index) {
      if (state[index] == 1) return true;
      if (state[index] == 2) return false;
      state[index] = 1;
      for (final dep in drafts[index].dependsOn) {
        if (visit(dep)) return true;
      }
      state[index] = 2;
      return false;
    }

    for (var i = 0; i < drafts.length; i++) {
      if (visit(i)) return true;
    }
    return false;
  }

  /// 将 AI 草稿拆成不超过 [maxBlockMinutes] 的时间块，并依据依赖与占用时间
  /// 自动寻找不重叠、位于每日工作窗口内的开始时间。
  static TaskPlanSchedule schedulePlan(
    AgentPlanDraft draft, {
    required DateTime anchor,
    required int maxBlockMinutes,
    List<TaskScheduleInterval> busyIntervals = const [],
    DateTime? now,
    int bufferMinutes = 5,
    int dayStartHour = 8,
    int dayEndHour = 22,
  }) {
    if (maxBlockMinutes <= 0) {
      throw const AgentPlanningException('invalid_block_size', '时间块长度必须大于 0');
    }
    if (dayStartHour < 0 ||
        dayStartHour > 23 ||
        dayEndHour < 1 ||
        dayEndHour > 24 ||
        dayStartHour >= dayEndHour) {
      throw const AgentPlanningException('invalid_work_window', '工作时段设置无效');
    }
    if (draft.subtasks.isEmpty) {
      throw const AgentPlanningException('invalid_plan', '没有可排期的子任务');
    }
    final effectiveNow = now ?? DateTime.now();
    final baseAnchor = anchor.isBefore(effectiveNow) ? effectiveNow : anchor;
    final effectiveAnchor = _ceilToMinutes(baseAnchor, 5);

    final chunkCounts = draft.subtasks
        .map((s) => (s.estimatedMinutes / maxBlockMinutes).ceil().clamp(1, 480))
        .toList();
    final lastBlockOfSource = <int>[];
    var totalBlocks = 0;
    for (var i = 0; i < draft.subtasks.length; i++) {
      totalBlocks += chunkCounts[i];
      lastBlockOfSource.add(totalBlocks - 1);
    }

    final nodes = <_ExpandedBlock>[];
    for (var i = 0; i < draft.subtasks.length; i++) {
      final subtask = draft.subtasks[i];
      final count = chunkCounts[i];
      var remaining = subtask.estimatedMinutes;
      var previousInChain = -1;
      for (var k = 0; k < count; k++) {
        final minutes = remaining >= maxBlockMinutes
            ? maxBlockMinutes
            : remaining;
        remaining -= minutes;
        final nodeIndex = nodes.length;
        final deps = <int>{};
        for (final originalDep in subtask.dependsOn) {
          if (originalDep < 0 || originalDep >= draft.subtasks.length) {
            throw const AgentPlanningException(
              'invalid_dependency',
              '子任务依赖索引无效',
            );
          }
          deps.add(lastBlockOfSource[originalDep]);
        }
        if (previousInChain != -1) deps.add(previousInChain);
        nodes.add(
          _ExpandedBlock(
            index: nodeIndex,
            sourceIndex: i,
            blockNumber: k + 1,
            blockCount: count,
            title: subtask.title,
            description: subtask.description,
            minutes: minutes,
            importance: subtask.importance,
            dependsOn: deps.toList()..sort(),
          ),
        );
        previousInChain = nodeIndex;
      }
    }

    // Kahn 拓扑排序，保证被依赖的块先排期。
    final indegree = List<int>.filled(nodes.length, 0);
    final dependents = List.generate(nodes.length, (_) => <int>[]);
    for (final node in nodes) {
      for (final dep in node.dependsOn) {
        indegree[node.index]++;
        dependents[dep].add(node.index);
      }
    }
    final ready = <int>[];
    for (var i = 0; i < nodes.length; i++) {
      if (indegree[i] == 0) ready.add(i);
    }
    final occupied = [...busyIntervals];
    final ordered = <_ExpandedBlock>[];
    var processed = 0;
    while (ready.isNotEmpty) {
      ready.sort();
      final node = nodes[ready.removeAt(0)];
      var earliest = effectiveAnchor;
      for (final dep in node.dependsOn) {
        final depNode = nodes[dep];
        if (depNode.end == null) {
          throw const AgentPlanningException('dependency_cycle', '子任务依赖形成循环');
        }
        final afterDep = depNode.end!.add(Duration(minutes: bufferMinutes));
        if (afterDep.isAfter(earliest)) earliest = afterDep;
      }
      final slot = _findSlot(
        earliest: earliest,
        minutes: node.minutes,
        dayStartHour: dayStartHour,
        dayEndHour: dayEndHour,
        occupied: occupied,
        bufferMinutes: bufferMinutes,
      );
      if (slot == null) {
        throw const AgentPlanningException(
          'schedule_overflow',
          '无法在合理时间内找到可用时间块，请缩短任务或调整开始时间',
        );
      }
      node.start = slot;
      node.end = slot.add(Duration(minutes: node.minutes));
      occupied.add(TaskScheduleInterval(start: node.start!, end: node.end!));
      ordered.add(node);
      processed++;
      for (final next in dependents[node.index]) {
        indegree[next]--;
        if (indegree[next] == 0) ready.add(next);
      }
    }
    if (processed != nodes.length) {
      throw const AgentPlanningException('dependency_cycle', '子任务依赖形成循环');
    }

    final blocks = ordered
        .map(
          (node) => ScheduledTaskBlock(
            index: node.index,
            sourceIndex: node.sourceIndex,
            blockNumber: node.blockNumber,
            blockCount: node.blockCount,
            title: node.title,
            description: node.description,
            estimatedMinutes: node.minutes,
            importance: node.importance,
            startTime: node.start!,
            endTime: node.end!,
            dependsOn: List.unmodifiable(node.dependsOn),
          ),
        )
        .toList();
    return TaskPlanSchedule(
      summary: draft.summary,
      blocks: blocks,
      anchor: effectiveAnchor,
    );
  }

  static DateTime _ceilToMinutes(DateTime value, int step) {
    final reminder = value.minute % step;
    var base = DateTime(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute - reminder,
    );
    if (value.isAfter(base)) {
      base = base.add(Duration(minutes: step));
    }
    return base;
  }

  static DateTime? _findSlot({
    required DateTime earliest,
    required int minutes,
    required int dayStartHour,
    required int dayEndHour,
    required List<TaskScheduleInterval> occupied,
    required int bufferMinutes,
  }) {
    final startDate = DateTime(earliest.year, earliest.month, earliest.day);
    for (var dayOffset = 0; dayOffset < 60; dayOffset++) {
      final dayStart = DateTime(
        startDate.year,
        startDate.month,
        startDate.day + dayOffset,
        dayStartHour,
      );
      final dayEnd = DateTime(
        startDate.year,
        startDate.month,
        startDate.day + dayOffset,
        dayEndHour,
      );
      var cursor = earliest.isAfter(dayStart) ? earliest : dayStart;
      if (!cursor.isBefore(dayEnd)) continue;

      var changed = true;
      while (changed) {
        changed = false;
        for (final interval in occupied) {
          if (!interval.end.isAfter(cursor)) continue;
          final blockEnd = cursor.add(Duration(minutes: minutes));
          if (!interval.start.isBefore(blockEnd)) continue;
          cursor = interval.end.add(Duration(minutes: bufferMinutes));
          changed = true;
        }
      }
      final end = cursor.add(Duration(minutes: minutes));
      if (end.isAfter(dayEnd)) continue;
      return DateTime(cursor.year, cursor.month, cursor.day, cursor.hour, cursor.minute);
    }
    return null;
  }
}

class _ExpandedBlock {
  final int index;
  final int sourceIndex;
  final int blockNumber;
  final int blockCount;
  final String title;
  final String description;
  final int minutes;
  final int importance;
  final List<int> dependsOn;
  DateTime? start;
  DateTime? end;

  _ExpandedBlock({
    required this.index,
    required this.sourceIndex,
    required this.blockNumber,
    required this.blockCount,
    required this.title,
    required this.description,
    required this.minutes,
    required this.importance,
    required this.dependsOn,
  });
}
