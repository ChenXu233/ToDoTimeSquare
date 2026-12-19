import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_dependency_repository.dart';
import 'package:todo_time_square/models/repositories/task_tag_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/todo_provider.dart';

void main() {
  group('TodoProvider DAG dependencies', () {
    late AppDatabase db;
    late TodoRepository repository;
    late TaskDependencyRepository dependencyRepository;
    late TodoProvider provider;

    Future<TodoProvider> openProvider() async {
      final p = TodoProvider(
        repository: repository,
        tagRepository: TaskTagRepository(db),
        dependencyRepository: dependencyRepository,
      );
      await p.initialized;
      return p;
    }

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repository = TodoRepository(db);
      dependencyRepository = TaskDependencyRepository(db);
      provider = await openProvider();
    });

    tearDown(() async {
      provider.dispose();
      await db.close();
    });

    test('adds, exposes and persists dependency edges', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      expect(await provider.addDependency(b, a), isTrue);

      expect(provider.dependenciesOf(b), {a});
      expect(provider.dependentsOf(a), {b});
      expect(provider.isBlockedByDependencies(b), isTrue);
      expect(provider.dependenciesOf(a), isEmpty);

      final reloaded = await openProvider();
      expect(reloaded.dependenciesOf(b), {a});
      reloaded.dispose();

      await provider.toggleTodo(a);
      expect(provider.isBlockedByDependencies(b), isFalse);

      expect(await provider.removeDependency(b, a), isTrue);
      expect(provider.dependenciesOf(b), isEmpty);
      expect(await provider.removeDependency(b, a), isFalse);
    });

    test('rejects self, missing, duplicate and cyclic dependencies', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      final c = await provider.addTodo('C');

      expect(await provider.addDependency(a, a), isFalse);
      expect(await provider.addDependency(a, 'missing'), isFalse);
      expect(await provider.addDependency('missing', a), isFalse);

      expect(await provider.addDependency(b, a), isTrue);
      expect(await provider.addDependency(b, a), isFalse);
      expect(await provider.addDependency(c, b), isTrue);
      // A -> C would close the cycle A <- B <- C <- A.
      expect(await provider.addDependency(a, c), isFalse);
      expect(provider.dependenciesOf(a), isEmpty);
      expect((await dependencyRepository.getDependencyMap())[a], isNull);
    });

    test('setDependenciesFor replaces atomically and rejects cycles', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      final c = await provider.addTodo('C');
      expect(await provider.addDependency(c, a), isTrue);

      expect(await provider.setDependenciesFor(c, {b}), isTrue);
      expect(provider.dependenciesOf(c), {b});
      expect(await provider.setDependenciesFor(c, {c}), isFalse);
      expect(await provider.setDependenciesFor(c, {'missing'}), isFalse);

      expect(await provider.setDependenciesFor(a, {c}), isTrue);
      // B -> A -> C -> B closes a cycle.
      expect(await provider.setDependenciesFor(b, {a}), isFalse);
      expect(provider.dependenciesOf(c), {b});
      expect((await dependencyRepository.getDependenciesFor(c)), {b});

      expect(await provider.setDependenciesFor(c, {}), isTrue);
      expect(provider.dependenciesOf(c), isEmpty);
      expect(await provider.setDependenciesFor('missing', {a}), isFalse);
    });

    test('removing a task cleans dependency edges in memory and storage', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      final c = await provider.addTodo('C');
      await provider.addDependency(b, a);
      await provider.addDependency(c, b);

      await provider.removeTodo(b);
      expect(provider.dependenciesOf(c), isEmpty);
      expect(provider.dependentsOf(a), isEmpty);
      final stored = await dependencyRepository.getDependencyMap();
      expect(stored[a], isNull);
      expect(stored[b], isNull);
      expect(stored[c], isNull);
    });

    test('repository handles insert-ignore, replace and bulk delete', () async {
      final a = await provider.addTodo('A');
      final b = await provider.addTodo('B');
      final now = DateTime(2026, 1, 1, 10);
      await dependencyRepository.addDependency(b, a, now: now);
      await dependencyRepository.addDependency(b, a, now: now.add(const Duration(hours: 1)));
      final rows = await dependencyRepository.getAllDependencies();
      expect(rows, hasLength(1));
      expect(rows.single.createdAt, now);

      await dependencyRepository.deleteForTasks([a, b]);
      expect(await dependencyRepository.getAllDependencies(), isEmpty);
    });
  });
}
