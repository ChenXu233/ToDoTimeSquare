import '../../models/repositories/todo_repository.dart';

/// DAG 分层布局结果：layer 0 为没有前置依赖的任务。
class DagLayoutResult {
  final Map<String, int> layerByTaskId;
  final Map<int, List<String>> tasksByLayer;
  final int maxRows;

  const DagLayoutResult({
    required this.layerByTaskId,
    required this.tasksByLayer,
    required this.maxRows,
  });

  int get columnCount => tasksByLayer.length;
}

/// 某天甘特图上的一个任务条目的几何位置（以当天 24 小时的比例表示）。
class GanttBlockGeometry {
  final DateTime start;
  final DateTime end;
  final double leftFraction;
  final double widthFraction;
  final int durationMinutes;

  const GanttBlockGeometry({
    required this.start,
    required this.end,
    required this.leftFraction,
    required this.widthFraction,
    required this.durationMinutes,
  });
}

/// 某一天的甘特图数据。
class GanttDayData {
  final DateTime date;
  final List<TaskModel> scheduled;
  final List<TaskModel> unscheduled;

  const GanttDayData({
    required this.date,
    required this.scheduled,
    required this.unscheduled,
  });
}

/// 任务规划（DAG / 甘特图）的纯计算辅助方法，便于单元测试。
class TaskPlanningLayout {
  static const int minutesPerDay = 24 * 60;

  /// 依据依赖边计算每个任务所在列；列号等于最长前置链长度。
  static DagLayoutResult computeDag(
    List<TaskModel> tasks,
    Map<String, Set<String>> dependencies,
  ) {
    final orderedIds = <String>[];
    final seen = <String>{};
    for (final task in tasks) {
      if (seen.add(task.id)) orderedIds.add(task.id);
    }
    final idSet = seen;
    final incoming = <String, Set<String>>{};
    final outgoing = <String, List<String>>{ for (final id in orderedIds) id: [] };
    final indegree = <String, int>{ for (final id in orderedIds) id: 0 };
    for (final id in orderedIds) {
      final deps = (dependencies[id] ?? const <String>{})
          .where((dep) => dep != id && idSet.contains(dep))
          .toSet();
      incoming[id] = deps;
      indegree[id] = deps.length;
      for (final dep in deps) {
        outgoing[dep]!.add(id);
      }
    }

    final queue = <String>[
      for (final id in orderedIds)
        if (indegree[id] == 0) id,
    ];
    final topo = <String>[];
    while (queue.isNotEmpty) {
      final node = queue.removeAt(0);
      topo.add(node);
      for (final next in outgoing[node]!) {
        indegree[next] = indegree[next]! - 1;
        if (indegree[next] == 0) queue.add(next);
      }
    }
    // 理论上 provider 阻止成环；遇到脏数据时也要保证每个任务都能显示。
    for (final id in orderedIds) {
      if (!topo.contains(id)) topo.add(id);
    }

    final layers = <String, int>{};
    for (final id in topo) {
      var layer = 0;
      for (final dep in incoming[id] ?? const <String>{}) {
        final depLayer = layers[dep];
        if (depLayer != null && depLayer + 1 > layer) layer = depLayer + 1;
      }
      layers[id] = layer;
    }
    final byLayer = <int, List<String>>{};
    var maxRows = 0;
    for (final id in topo) {
      final layer = layers[id]!;
      byLayer.putIfAbsent(layer, () => []).add(id);
      if (byLayer[layer]!.length > maxRows) maxRows = byLayer[layer]!.length;
    }
    return DagLayoutResult(
      layerByTaskId: layers,
      tasksByLayer: byLayer,
      maxRows: maxRows,
    );
  }

  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static int taskDurationMinutes(TaskModel task) {
    final value = task.estimatedDuration ?? 30;
    return value <= 0 ? 30 : value;
  }

  /// 选定日期的已排期任务与尚未设置开始时间的任务。
  static GanttDayData ganttDataForDay(
    List<TaskModel> tasks,
    DateTime date,
  ) {
    final day = dateOnly(date);
    final scheduled = <TaskModel>[];
    final unscheduled = <TaskModel>[];
    final parentIds = tasks
        .where((t) => t.parentId != null)
        .map((t) => t.parentId!)
        .toSet();
    for (final task in tasks) {
      final start = task.plannedStartTime;
      if (start == null) {
        // 已有子任务的父任务视为汇总容器，未排期列表只展示可直接执行的叶子任务。
        if (!task.isCompleted && !parentIds.contains(task.id)) {
          unscheduled.add(task);
        }
      } else if (isSameDay(start, day)) {
        scheduled.add(task);
      }
    }
    scheduled.sort((a, b) => a.plannedStartTime!.compareTo(b.plannedStartTime!));
    return GanttDayData(
      date: day,
      scheduled: scheduled,
      unscheduled: unscheduled,
    );
  }

  /// 计算任务条在当天时间轴中的比例位置；跨天/越界部分会裁剪到当天。
  static GanttBlockGeometry? ganttGeometryFor(TaskModel task, DateTime date) {
    final start = task.plannedStartTime;
    if (start == null) return null;
    final day = dateOnly(date);
    final dayEnd = day.add(const Duration(days: 1));
    final rawEnd = start.add(Duration(minutes: taskDurationMinutes(task)));
    final clampedStart = start.isBefore(day) ? day : start;
    final clampedEnd = rawEnd.isAfter(dayEnd) ? dayEnd : rawEnd;
    if (!clampedEnd.isAfter(clampedStart)) return null;
    final startMinutes =
        clampedStart.difference(day).inSeconds / 60.0;
    final duration = clampedEnd.difference(clampedStart).inSeconds / 60.0;
    return GanttBlockGeometry(
      start: clampedStart,
      end: clampedEnd,
      leftFraction: (startMinutes / minutesPerDay).clamp(0.0, 1.0),
      widthFraction: (duration / minutesPerDay).clamp(0.0, 1.0),
      durationMinutes: duration.round(),
    );
  }
}
