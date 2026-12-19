import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/planning/task_planning_layout.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';

TaskModel _task(
  String id, {
  DateTime? plannedStartTime,
  int? estimatedDuration,
  bool isCompleted = false,
}) {
  return TaskModel(
    id: id,
    title: id,
    importance: 2,
    isCompleted: isCompleted,
    plannedStartTime: plannedStartTime,
    estimatedDuration: estimatedDuration,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('DAG layout', () {
    test('assigns columns using longest prerequisite chain', () {
      final tasks = [_task('a'), _task('b'), _task('c'), _task('d')];
      final result = TaskPlanningLayout.computeDag(tasks, {
        'b': {'a'},
        'c': {'a'},
        'd': {'b', 'c'},
      });
      expect(result.layerByTaskId, {'a': 0, 'b': 1, 'c': 1, 'd': 2});
      expect(result.tasksByLayer[0], ['a']);
      expect(result.tasksByLayer[1], ['b', 'c']);
      expect(result.tasksByLayer[2], ['d']);
      expect(result.columnCount, 3);
      expect(result.maxRows, 2);
    });

    test('ignores unknown and self edges and handles empty input', () {
      final tasks = [_task('a'), _task('b')];
      final result = TaskPlanningLayout.computeDag(tasks, {
        'a': {'a', 'missing'},
        'b': {'missing'},
        'ghost': {'a'},
      });
      expect(result.layerByTaskId, {'a': 0, 'b': 0});
      expect(result.maxRows, 2);
      expect(TaskPlanningLayout.computeDag([], {}).columnCount, 0);
    });

    test('handles cyclic dirty data without dropping tasks', () {
      final tasks = [_task('a'), _task('b')];
      final result = TaskPlanningLayout.computeDag(tasks, {
        'a': {'b'},
        'b': {'a'},
      });
      expect(result.layerByTaskId.keys, containsAll(['a', 'b']));
      expect(result.columnCount, greaterThan(0));
    });
  });

  group('Gantt data', () {
    final day = DateTime(2026, 1, 5);
    test('splits scheduled tasks for the day and incomplete unscheduled tasks', () {
      final tasks = [
        _task('morning', plannedStartTime: DateTime(2026, 1, 5, 9), estimatedDuration: 30),
        _task('evening', plannedStartTime: DateTime(2026, 1, 5, 18), estimatedDuration: 45),
        _task('nextday', plannedStartTime: DateTime(2026, 1, 6, 9), estimatedDuration: 30),
        _task('unscheduled'),
        _task('done-unscheduled', isCompleted: true),
        _task('done-scheduled', plannedStartTime: DateTime(2026, 1, 5, 10), isCompleted: true),
      ];
      final data = TaskPlanningLayout.ganttDataForDay(tasks, day);
      expect(data.scheduled.map((t) => t.id), ['morning', 'done-scheduled', 'evening']);
      expect(data.unscheduled.map((t) => t.id), ['unscheduled']);
    });

    test('computes fractions and clamps cross-midnight blocks', () {
      final task = _task(
        'task',
        plannedStartTime: DateTime(2026, 1, 5, 12),
        estimatedDuration: 360,
      );
      final geometry = TaskPlanningLayout.ganttGeometryFor(task, day)!;
      expect(geometry.leftFraction, closeTo(0.5, 1e-9));
      expect(geometry.widthFraction, closeTo(6 / 24, 1e-9));
      expect(geometry.durationMinutes, 360);

      final lateTask = _task(
        'late',
        plannedStartTime: DateTime(2026, 1, 5, 23, 30),
        estimatedDuration: 120,
      );
      final lateGeometry = TaskPlanningLayout.ganttGeometryFor(lateTask, day)!;
      expect(lateGeometry.durationMinutes, 30);
      expect(lateGeometry.end, DateTime(2026, 1, 6));

      final missingDuration = _task(
        'default',
        plannedStartTime: DateTime(2026, 1, 5, 9),
      );
      expect(
        TaskPlanningLayout.ganttGeometryFor(missingDuration, day)!.durationMinutes,
        30,
      );
      expect(
        TaskPlanningLayout.ganttGeometryFor(_task('none'), day),
        isNull,
      );
    });
  });
}
