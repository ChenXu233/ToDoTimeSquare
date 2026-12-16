import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_tag_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/todo_provider.dart';

void main() {
  group('TodoProvider 持久化', () {
    late AppDatabase db;
    late TodoRepository repository;
    late TaskTagRepository tagRepository;
    late TodoProvider provider;

    Future<TodoProvider> openProvider() async {
      final p = TodoProvider(
        repository: repository,
        tagRepository: tagRepository,
      );
      await p.initialized;
      return p;
    }

    List<String> titles(TodoProvider p) =>
        p.todos.map((t) => t.title).toList();

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repository = TodoRepository(db);
      tagRepository = TaskTagRepository(db);
      provider = await openProvider();
    });

    tearDown(() async {
      provider.dispose();
      await db.close();
    });

    test('new tasks are awaited/persisted and newest stays on top after reload', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');

      expect(provider.todos.map((t) => t.id), [b, a]);
      expect(await repository.getTaskById(b), isNotNull);

      final reloaded = await openProvider();
      expect(titles(reloaded), ['B', 'A']);
      expect(reloaded.todos.map((t) => t.id), [b, a]);
      reloaded.dispose();
    });

    test('manual move order survives provider reload', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      final c = await provider.addTodo('C');
      expect(titles(provider), ['C', 'B', 'A']);

      await provider.moveTodoTo(a, c, above: true);
      expect(titles(provider), ['A', 'C', 'B']);

      await provider.moveTodoTo(b, a, above: true);
      expect(titles(provider), ['B', 'A', 'C']);

      final reloaded = await openProvider();
      expect(titles(reloaded), ['B', 'A', 'C']);
      reloaded.dispose();
    });

    test('completed tasks sort to bottom and order of remaining tasks persists', () async {
      final a = await provider.addTodo('A');
      await provider.addTodo('B');
      final c = await provider.addTodo('C');
      await provider.moveTodoTo(a, c, above: true);
      expect(titles(provider), ['A', 'C', 'B']);

      await provider.toggleTodo(c);
      expect(titles(provider), ['A', 'B', 'C']);
      final reloaded = await openProvider();
      expect(titles(reloaded), ['A', 'B', 'C']);
      reloaded.dispose();
    });

    test('subtasks keep their own persisted order and detach clears parentId', () async {
      final parent = await provider.addTodo('Parent');
      final s1 = await provider.addTodo('S1', parentId: parent);
      final s2 = await provider.addTodo('S2', parentId: parent);
      expect(
        provider.getSubTasks(parent).map((t) => t.title),
        ['S2', 'S1'],
      );

      final reloaded = await openProvider();
      expect(
        reloaded.getSubTasks(parent).map((t) => t.title),
        ['S2', 'S1'],
      );
      reloaded.dispose();

      await provider.detachFromParent(s2);
      expect(provider.getSubTasks(parent).map((t) => t.title), ['S1']);
      final detached = provider.todos.firstWhere((t) => t.id == s2);
      expect(detached.parentId, isNull);
      expect((await repository.getTaskById(s2))!.parentId, isNull);
      expect(
        provider.todos.where((t) => t.parentId == null).map((t) => t.title),
        ['S2', 'Parent'],
      );
      expect(s1, isNot(s2));
    });

    test('updateTodo can clear nullable fields and parent in database', () async {
      final parent = await provider.addTodo('Parent');
      final child = await provider.addTodo(
        'Child',
        description: 'desc',
        plannedStartTime: DateTime(2026, 1, 1, 9),
        parentId: parent,
      );
      final original = provider.todos.firstWhere((t) => t.id == child);
      await provider.updateTodo(original.copyWith(
        title: 'Child edited',
        clearDescription: true,
        clearPlannedStartTime: true,
        clearParentId: true,
      ));

      final saved = await repository.getTaskById(child);
      expect(saved!.title, 'Child edited');
      expect(saved.description, isNull);
      expect(saved.plannedStartTime, isNull);
      expect(saved.parentId, isNull);
      final edited = provider.todos.firstWhere((t) => t.id == child);
      expect(edited.parentId, isNull);
    });

    test('convertToSubtask refuses cycles', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B', parentId: a);
      final c = await provider.addTodo('C', parentId: b);

      await provider.convertToSubtask(a, c);
      expect(provider.todos.firstWhere((t) => t.id == a).parentId, isNull);

      await provider.convertToSubtask(a, b);
      expect(provider.todos.firstWhere((t) => t.id == a).parentId, isNull);
    });

    test('adding a subtask works even when tag repository is lazily created from same db', () async {
      final p = TodoProvider(repository: repository);
      await p.initialized;
      final parent = await p.addTodo('Parent');
      final child = await p.addTodo('Child', parentId: parent);
      expect(p.getSubTasks(parent).map((t) => t.id), [child]);
      p.dispose();
    });
  });
}
