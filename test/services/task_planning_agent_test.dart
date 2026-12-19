import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/services/ai_provider.dart';
import 'package:todo_time_square/services/task_planning_agent.dart';

class _FakeAIProvider implements AIProvider {
  String? response;
  String? lastPrompt;
  int completeCalls = 0;

  _FakeAIProvider({this.response});

  @override
  Future<String?> complete(String prompt) async {
    completeCalls++;
    lastPrompt = prompt;
    return response;
  }

  @override
  Stream<String> completeStream(String prompt) async* {
    final result = await complete(prompt);
    if (result != null) yield result;
  }
}

TaskModel _task(
  String id,
  String title, {
  DateTime? plannedStartTime,
  int? estimatedDuration,
  bool isCompleted = false,
}) {
  return TaskModel(
    id: id,
    title: title,
    importance: 2,
    isCompleted: isCompleted,
    plannedStartTime: plannedStartTime,
    estimatedDuration: estimatedDuration,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

String _planJson(List<Map<String, dynamic>> subtasks, {String summary = 'Plan'}) {
  return '{"summary":"$summary","subtasks":${_encodeList(subtasks)}}';
}

String _encodeList(List<Map<String, dynamic>> items) {
  final buffer = StringBuffer('[');
  for (var i = 0; i < items.length; i++) {
    if (i > 0) buffer.write(',');
    final item = items[i];
    buffer.write('{');
    var first = true;
    item.forEach((key, value) {
      if (!first) buffer.write(',');
      first = false;
      buffer.write('"$key":');
      if (value is String) {
        buffer.write('"${value.replaceAll('"', '\\"')}"');
      } else if (value is List) {
        buffer.write('[');
        for (var j = 0; j < value.length; j++) {
          if (j > 0) buffer.write(',');
          buffer.write('${value[j]}');
        }
        buffer.write(']');
      } else {
        buffer.write('$value');
      }
    });
    buffer.write('}');
  }
  buffer.write(']');
  return buffer.toString();
}

void main() {
  group('TaskPlanningAgent parsing and prompt', () {
    test('builds prompt with task details, block limit and existing schedule', () async {
      final fake = _FakeAIProvider(
        response: _planJson([
          {'title': 'Write spec', 'description': 'd', 'estimated_minutes': 20, 'importance': 2, 'depends_on': []},
        ]),
      );
      final agent = TaskPlanningAgent(fake);
      final existing = [
        _task('t1', 'Existing focus', plannedStartTime: DateTime(2026, 1, 5, 9), estimatedDuration: 30),
      ];
      await agent.generatePlan(
        title: 'Build feature',
        description: 'Ship it',
        instruction: 'research first',
        maxBlockMinutes: 45,
        existingTasks: existing,
        now: DateTime(2026, 1, 5, 8),
      );
      expect(fake.completeCalls, 1);
      expect(fake.lastPrompt, contains('Build feature'));
      expect(fake.lastPrompt, contains('Ship it'));
      expect(fake.lastPrompt, contains('research first'));
      expect(fake.lastPrompt, contains('45'));
      expect(fake.lastPrompt, contains('Existing focus'));
    });

    test('rejects empty title and empty AI response', () async {
      final fake = _FakeAIProvider();
      final agent = TaskPlanningAgent(fake);
      await expectLater(
        agent.generatePlan(title: '   ', maxBlockMinutes: 45),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'empty_title')),
      );
      await expectLater(
        agent.generatePlan(title: 'Task', maxBlockMinutes: 45),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'ai_unavailable')),
      );
    });

    test('parses fenced JSON and surrounding prose, clamps numeric values', () {
      final fake = _FakeAIProvider();
      final agent = TaskPlanningAgent(fake);
      const response = '''Here is the plan:
```json
{
  "summary": "My plan",
  "subtasks": [
    {"title": " First ", "description": " desc ", "estimated_minutes": 999, "importance": 9, "depends_on": []},
    {"title": "Second", "estimated_minutes": -5, "importance": -3, "depends_on": [0, "0"]}
  ]
}
```''';
      final draft = agent.parseResponse(response);
      expect(draft.summary, 'My plan');
      expect(draft.subtasks, hasLength(2));
      expect(draft.subtasks[0].title, 'First');
      expect(draft.subtasks[0].description, 'desc');
      expect(draft.subtasks[0].estimatedMinutes, 480);
      expect(draft.subtasks[0].importance, 2);
      expect(draft.subtasks[1].estimatedMinutes, 1);
      expect(draft.subtasks[1].importance, 0);
      expect(draft.subtasks[1].dependsOn, [0]);
    });

    test('supports JSON embedded in prose and default fields', () {
      final agent = TaskPlanningAgent(_FakeAIProvider());
      final draft = agent.parseResponse(
        'prefix {"subtasks":[{"title":"Only"}]} suffix',
      );
      expect(draft.summary, 'Only');
      expect(draft.subtasks.single.estimatedMinutes, 30);
      expect(draft.subtasks.single.importance, 1);
      expect(draft.subtasks.single.description, '');
    });

    test('reports invalid JSON and invalid structures', () {
      final agent = TaskPlanningAgent(_FakeAIProvider());
      for (final response in [
        'not json',
        '[]',
        '{"summary":"x"}',
        '{"subtasks":[]}',
        '{"subtasks":[{"title":"  "}]}',
        '{"subtasks":["x"]}',
      ]) {
        expect(
          () => agent.parseResponse(response),
          throwsA(isA<AgentPlanningException>()),
          reason: response,
        );
      }
      expect(
        () => agent.parseResponse('{"subtasks":[{"title":"A"}]}'),
        returnsNormally,
      );
    });

    test('rejects invalid dependency indices, self dependency and cycles', () {
      final agent = TaskPlanningAgent(_FakeAIProvider());
      expect(
        () => agent.parseResponse(
          _planJson([
            {'title': 'A', 'depends_on': [3]},
          ]),
        ),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'invalid_dependency')),
      );
      expect(
        () => agent.parseResponse(
          _planJson([
            {'title': 'A', 'depends_on': [0]},
          ]),
        ),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'self_dependency')),
      );
      expect(
        () => agent.parseResponse(
          _planJson([
            {'title': 'A', 'depends_on': [1]},
            {'title': 'B', 'depends_on': [0]},
          ]),
        ),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'dependency_cycle')),
      );
    });

    test('rejects too many subtasks', () {
      final agent = TaskPlanningAgent(_FakeAIProvider());
      final items = List.generate(31, (i) => {'title': 'T$i'});
      expect(
        () => agent.parseResponse(_planJson(items)),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'too_many_subtasks')),
      );
    });
  });

  group('TaskPlanningAgent scheduling', () {
    AgentPlanDraft draft(List<AgentSubtaskDraft> subtasks) =>
        AgentPlanDraft(summary: 'Plan', subtasks: subtasks);

    test('splits long subtasks into blocks and respects dependencies and buffers', () {
      final plan = draft([
        const AgentSubtaskDraft(title: 'Research', estimatedMinutes: 30),
        const AgentSubtaskDraft(title: 'Implement', estimatedMinutes: 90, dependsOn: [0], importance: 2),
        const AgentSubtaskDraft(title: 'Verify', estimatedMinutes: 30, dependsOn: [1]),
      ]);
      final schedule = TaskPlanningAgent.schedulePlan(
        plan,
        anchor: DateTime(2026, 1, 5, 9),
        maxBlockMinutes: 45,
        now: DateTime(2026, 1, 5, 8),
      );
      expect(schedule.blocks, hasLength(4));
      final research = schedule.blocks[0];
      final impl1 = schedule.blocks[1];
      final impl2 = schedule.blocks[2];
      final verify = schedule.blocks[3];
      expect(research.startTime, DateTime(2026, 1, 5, 9));
      expect(research.endTime, DateTime(2026, 1, 5, 9, 30));
      expect(impl1.title, 'Implement');
      expect(impl1.displayTitle, 'Implement · 1/2');
      expect(impl1.startTime, DateTime(2026, 1, 5, 9, 35));
      expect(impl1.endTime, DateTime(2026, 1, 5, 10, 20));
      expect(impl2.displayTitle, 'Implement · 2/2');
      expect(impl2.startTime, DateTime(2026, 1, 5, 10, 25));
      expect(impl2.endTime, DateTime(2026, 1, 5, 11, 10));
      expect(impl2.dependsOn, containsAll([impl1.index, research.index]));
      expect(verify.startTime, DateTime(2026, 1, 5, 11, 15));
      expect(verify.endTime, DateTime(2026, 1, 5, 11, 45));
      expect(verify.dependsOn, [impl2.index]);
      expect(schedule.blocks.map((b) => b.estimatedMinutes).toList(), [30, 45, 45, 30]);
      // No overlaps and buffer between every block.
      for (var i = 1; i < schedule.blocks.length; i++) {
        expect(
          schedule.blocks[i].startTime.isAfter(schedule.blocks[i - 1].endTime),
          isTrue,
        );
      }
    });

    test('splits 100 minutes into 45 + 45 + 10 chained blocks', () {
      final schedule = TaskPlanningAgent.schedulePlan(
        draft([const AgentSubtaskDraft(title: 'Long', estimatedMinutes: 100)]),
        anchor: DateTime(2026, 1, 5, 9),
        maxBlockMinutes: 45,
        bufferMinutes: 0,
        now: DateTime(2026, 1, 5, 8),
      );
      expect(schedule.blocks.map((b) => b.estimatedMinutes).toList(), [45, 45, 10]);
      expect(schedule.blocks[1].dependsOn, [schedule.blocks[0].index]);
      expect(schedule.blocks[2].dependsOn, [schedule.blocks[1].index]);
      expect(schedule.blocks[2].startTime, DateTime(2026, 1, 5, 10, 30));
    });

    test('skips occupied intervals and past anchors clamp to now', () {
      final schedule = TaskPlanningAgent.schedulePlan(
        draft([const AgentSubtaskDraft(title: 'Focus', estimatedMinutes: 30)]),
        anchor: DateTime(2026, 1, 5, 8),
        now: DateTime(2026, 1, 5, 9, 3),
        maxBlockMinutes: 45,
        busyIntervals: [
          TaskScheduleInterval(
            start: DateTime(2026, 1, 5, 9, 5),
            end: DateTime(2026, 1, 5, 10),
          ),
        ],
      );
      expect(schedule.anchor, DateTime(2026, 1, 5, 9, 5));
      expect(schedule.blocks.single.startTime, DateTime(2026, 1, 5, 10, 5));
      expect(schedule.blocks.single.endTime, DateTime(2026, 1, 5, 10, 35));
    });

    test('rolls over to the next day outside working window', () {
      final schedule = TaskPlanningAgent.schedulePlan(
        draft([
          const AgentSubtaskDraft(title: 'A', estimatedMinutes: 30),
          const AgentSubtaskDraft(title: 'B', estimatedMinutes: 30),
        ]),
        anchor: DateTime(2026, 1, 5, 21, 20),
        now: DateTime(2026, 1, 5, 8),
        maxBlockMinutes: 45,
        dayStartHour: 8,
        dayEndHour: 22,
      );
      expect(schedule.blocks[0].startTime, DateTime(2026, 1, 5, 21, 20));
      expect(schedule.blocks[0].endTime, DateTime(2026, 1, 5, 21, 50));
      // Second block would end past 22:00, so it moves to next day 08:00.
      expect(schedule.blocks[1].startTime, DateTime(2026, 1, 6, 8));
      expect(schedule.blocks[1].endTime, DateTime(2026, 1, 6, 8, 30));
    });

    test('schedules dependencies declared on a later subtask index', () {
      final schedule = TaskPlanningAgent.schedulePlan(
        draft([
          const AgentSubtaskDraft(title: 'Deploy', estimatedMinutes: 20, dependsOn: [1]),
          const AgentSubtaskDraft(title: 'Build', estimatedMinutes: 40),
        ]),
        anchor: DateTime(2026, 1, 5, 9),
        now: DateTime(2026, 1, 5, 8),
        maxBlockMinutes: 45,
      );
      final build = schedule.blocks.firstWhere((b) => b.title == 'Build');
      final deploy = schedule.blocks.firstWhere((b) => b.title == 'Deploy');
      expect(build.startTime, DateTime(2026, 1, 5, 9));
      expect(deploy.dependsOn, [build.index]);
      expect(deploy.startTime.isAfter(build.endTime), isTrue);
    });

    test('validates block size, work window and empty draft', () {
      final nonEmpty = draft([const AgentSubtaskDraft(title: 'A', estimatedMinutes: 10)]);
      expect(
        () => TaskPlanningAgent.schedulePlan(nonEmpty, anchor: DateTime(2026), maxBlockMinutes: 0),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'invalid_block_size')),
      );
      expect(
        () => TaskPlanningAgent.schedulePlan(nonEmpty, anchor: DateTime(2026), maxBlockMinutes: 30, dayStartHour: 22, dayEndHour: 8),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'invalid_work_window')),
      );
      expect(
        () => TaskPlanningAgent.schedulePlan(draft([]), anchor: DateTime(2026), maxBlockMinutes: 30),
        throwsA(isA<AgentPlanningException>().having((e) => e.code, 'code', 'invalid_plan')),
      );
    });

    test('planAndSchedule uses AI response and avoids existing scheduled tasks', () async {
      final fake = _FakeAIProvider(
        response: _planJson([
          {'title': 'Step 1', 'description': 'do it', 'estimated_minutes': 30, 'importance': 2, 'depends_on': []},
          {'title': 'Step 2', 'estimated_minutes': 20, 'importance': 1, 'depends_on': [0]},
        ], summary: 'Two steps'),
      );
      final agent = TaskPlanningAgent(fake);
      final busy = _task(
        'existing',
        'Existing',
        plannedStartTime: DateTime(2026, 1, 5, 9),
        estimatedDuration: 60,
      );
      final schedule = await agent.planAndSchedule(
        title: 'Main task',
        maxBlockMinutes: 45,
        anchor: DateTime(2026, 1, 5, 9),
        now: DateTime(2026, 1, 5, 8),
        existingTasks: [busy],
      );
      expect(schedule.summary, 'Two steps');
      expect(schedule.blocks, hasLength(2));
      expect(schedule.blocks[0].startTime, DateTime(2026, 1, 5, 10, 5));
      expect(schedule.blocks[1].startTime, DateTime(2026, 1, 5, 10, 40));
      expect(schedule.blocks[1].dependsOn, [schedule.blocks[0].index]);
    });
  });
}
