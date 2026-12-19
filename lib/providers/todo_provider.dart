import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../models/database/database_initializer.dart';
import '../models/repositories/todo_repository.dart';
import '../models/repositories/task_tag_repository.dart';
import '../models/repositories/task_dependency_repository.dart';
import '../models/entities/task_tag_model.dart';

class TodoProvider extends ChangeNotifier {
  List<TaskModel> _todos = [];
  late final TodoRepository _repository;
  TaskTagRepository? _tagRepository;
  late final TaskDependencyRepository _dependencyRepository;
  late final Future<void> _initialization;
  bool _isDisposed = false;

  /// todoId -> 前置任务 ID 集合（DAG 边）。
  Map<String, Set<String>> _dependencies = {};

  List<TaskModel> get todos => _todos;

  Map<String, Set<String>> get dependencies => _dependencies;

  /// 可注入仓库，方便测试与后续统一依赖管理；不传时沿用全局数据库。
  TodoProvider({
    TodoRepository? repository,
    TaskTagRepository? tagRepository,
    TaskDependencyRepository? dependencyRepository,
  }) : _tagRepository = tagRepository {
    _repository =
        repository ?? TodoRepository(DatabaseInitializer().database);
    _dependencyRepository =
        dependencyRepository ??
        TaskDependencyRepository(_repository.attachedDatabase);
    _initialization = _loadTodos();
  }

  /// 首次加载完成（测试与启动流程可等待）。
  Future<void> get initialized => _initialization;

  TaskTagRepository get tagRepository {
    _tagRepository ??= TaskTagRepository(
      _repository.attachedDatabase,
    );
    return _tagRepository!;
  }

  TaskDependencyRepository get dependencyRepository => _dependencyRepository;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _notifySafely() {
    if (!_isDisposed) notifyListeners();
  }

  void _sortTodos() {
    final incomplete = _todos.where((t) => !t.isCompleted).toList();
    final completed = _todos.where((t) => t.isCompleted).toList();

    // Sort completed: newest completed first
    completed.sort((a, b) {
      final aTime = a.completedAt ?? a.updatedAt;
      final bTime = b.completedAt ?? b.updatedAt;
      return bTime.compareTo(aTime);
    });

    // Incomplete: preserve order (manual sorting)
    // If just loaded, they are sorted by createdAt desc (from repository)

    _todos = [...incomplete, ...completed];
  }

  Future<void> _loadTodos() async {
    _todos = await _repository.getAllTasks();
    await _loadDependencies();
    _sortTodos();
    _notifySafely();
  }

  Future<void> _loadDependencies() async {
    final stored = await _dependencyRepository.getDependencyMap();
    final knownIds = _todos.map((t) => t.id).toSet();
    final cleaned = <String, Set<String>>{};
    for (final entry in stored.entries) {
      if (!knownIds.contains(entry.key)) continue;
      final valid = entry.value.where(knownIds.contains).toSet();
      if (valid.isNotEmpty) cleaned[entry.key] = valid;
    }
    _dependencies = cleaned;
  }

  /// 重新从数据库加载（同步完成后刷新内存缓存）。
  Future<void> reload() => _loadTodos();

  // ========== DAG 任务依赖 ==========

  /// 某任务的全部直接前置任务 ID。
  Set<String> dependenciesOf(String todoId) =>
      Set.unmodifiable(_dependencies[todoId] ?? const <String>{});

  /// 依赖某任务的全部后续任务 ID。
  Set<String> dependentsOf(String todoId) {
    return _dependencies.entries
        .where((entry) => entry.value.contains(todoId))
        .map((entry) => entry.key)
        .toSet();
  }

  /// 前置任务尚未全部完成时任务处于阻塞状态。
  bool isBlockedByDependencies(String todoId) {
    final deps = _dependencies[todoId];
    if (deps == null || deps.isEmpty) return false;
    for (final depId in deps) {
      for (final dep in _todos) {
        if (dep.id == depId) {
          if (!dep.isCompleted) return true;
          break;
        }
      }
    }
    return false;
  }

  bool _hasDependencyCycle(Map<String, Set<String>> graph) {
    // 0=未访问 1=访问中 2=已完成
    final state = <String, int>{};
    bool visit(String node) {
      final current = state[node] ?? 0;
      if (current == 1) return true;
      if (current == 2) return false;
      state[node] = 1;
      for (final next in graph[node] ?? const <String>{}) {
        if (visit(next)) return true;
      }
      state[node] = 2;
      return false;
    }

    for (final node in graph.keys) {
      if (visit(node)) return true;
    }
    return false;
  }

  Map<String, Set<String>> _copyDependencyGraph() {
    return _dependencies.map((key, value) => MapEntry(key, {...value}));
  }

  /// 添加一条 todoId 依赖 dependsOnTodoId 的边；非法（自依赖/不存在/重复/成环）返回 false。
  Future<bool> addDependency(String todoId, String dependsOnTodoId) async {
    if (todoId == dependsOnTodoId) return false;
    final ids = _todos.map((t) => t.id).toSet();
    if (!ids.contains(todoId) || !ids.contains(dependsOnTodoId)) return false;
    if (_dependencies[todoId]?.contains(dependsOnTodoId) ?? false) return false;

    final candidate = _copyDependencyGraph();
    candidate.putIfAbsent(todoId, () => <String>{}).add(dependsOnTodoId);
    if (_hasDependencyCycle(candidate)) return false;

    await _dependencyRepository.addDependency(todoId, dependsOnTodoId);
    _dependencies = candidate;
    _notifySafely();
    return true;
  }

  /// 移除一条依赖边。
  Future<bool> removeDependency(String todoId, String dependsOnTodoId) async {
    if (!(_dependencies[todoId]?.contains(dependsOnTodoId) ?? false)) {
      return false;
    }
    await _dependencyRepository.removeDependency(todoId, dependsOnTodoId);
    final deps = _dependencies[todoId]!;
    deps.remove(dependsOnTodoId);
    if (deps.isEmpty) _dependencies.remove(todoId);
    _notifySafely();
    return true;
  }

  /// 覆盖某任务的前置任务集合；若包含自依赖、无效任务或形成环则整体拒绝并返回 false。
  Future<bool> setDependenciesFor(String todoId, Set<String> dependsOnIds) async {
    if (!_todos.any((t) => t.id == todoId)) return false;
    final ids = _todos.map((t) => t.id).toSet();
    if (dependsOnIds.contains(todoId) || !dependsOnIds.every(ids.contains)) {
      return false;
    }
    final candidate = _copyDependencyGraph();
    if (dependsOnIds.isEmpty) {
      candidate.remove(todoId);
    } else {
      candidate[todoId] = {...dependsOnIds};
    }
    if (_hasDependencyCycle(candidate)) return false;

    await _dependencyRepository.replaceDependencies(todoId, dependsOnIds);
    _dependencies = candidate;
    _notifySafely();
    return true;
  }

  /// 新任务放到同一父任务分组的最前面。
  int _nextSortOrderFor(String? parentId) {
    final siblings = _todos.where(
      (t) => t.parentId == parentId && !t.isCompleted,
    );
    if (siblings.isEmpty) return 0;
    var min = siblings.first.sortOrder;
    for (final sibling in siblings) {
      if (sibling.sortOrder < min) min = sibling.sortOrder;
    }
    return min - 1;
  }

  /// 把各父任务分组内未完成任务的 sortOrder 规整为 0..n-1 并批量入库。
  Future<void> _normalizeSortOrders({Set<String?>? onlyParents}) async {
    final now = DateTime.now();
    final updates = <TaskModel>[];
    final parentIds = onlyParents ??
        _todos.map((t) => t.parentId).toSet();
    for (final parentId in parentIds) {
      var order = 0;
      for (var i = 0; i < _todos.length; i++) {
        final task = _todos[i];
        if (task.parentId == parentId && !task.isCompleted) {
          if (task.sortOrder != order) {
            final updated = task.copyWith(
              sortOrder: order,
              updatedAt: now,
            );
            _todos[i] = updated;
            updates.add(updated);
          }
          order++;
        }
      }
    }
    if (updates.isNotEmpty) {
      await _repository.updateSortOrders(updates);
    }
  }

  Future<String> addTodo(
    String title, {
    String? description,
    int? estimatedDuration, // 分钟
    TodoImportance importance = TodoImportance.medium,
    DateTime? plannedStartTime,
    String? parentId,
  }) async {
    final now = DateTime.now();
    final newTodo = TaskModel(
      id: const Uuid().v4(),
      title: title,
      description: description,
      estimatedDuration: estimatedDuration,
      importance: importance.index + 1, // enum → int
      plannedStartTime: plannedStartTime,
      isCompleted: false,
      parentId: parentId,
      sortOrder: _nextSortOrderFor(parentId),
      createdAt: now,
      updatedAt: now,
      completedAt: null,
    );

    // Insert at top of incomplete tasks
    _todos.insert(0, newTodo);
    _sortTodos();
    _notifySafely();

    // 保存到数据库
    await _repository.createTask(newTodo);

    return newTodo.id;
  }

  List<TaskModel> getSubTasks(String parentId) {
    return _todos.where((todo) => todo.parentId == parentId).toList();
  }

  Future<void> _updateTodoStatus(TaskModel todo, bool isCompleted) async {
    final index = _todos.indexWhere((t) => t.id == todo.id);
    if (index == -1) return;

    final updated = todo.copyWith(
      isCompleted: isCompleted,
      updatedAt: DateTime.now(),
      completedAt: isCompleted ? DateTime.now() : null,
    );

    _todos[index] = updated;
    await _repository.updateTask(updated);
  }

  Future<void> toggleTodo(String id) async {
    final index = _todos.indexWhere((todo) => todo.id == id);
    if (index == -1) return;

    final todo = _todos[index];
    final isNowCompleted = !todo.isCompleted;

    // Update the task itself
    await _updateTodoStatus(todo, isNowCompleted);

    // Logic for Parent/Child
    if (todo.parentId == null) {
      // It's a root task.
      // If completed -> Complete all subtasks
      if (isNowCompleted) {
        final subTasks = getSubTasks(todo.id);
        for (var sub in subTasks) {
          if (!sub.isCompleted) {
            await _updateTodoStatus(sub, true);
          }
        }
      }
    } else {
      // It's a subtask.
      // If completed -> Check if all siblings are completed. If so, complete parent.
      if (isNowCompleted) {
        final siblings = getSubTasks(todo.parentId!);
        final allCompleted = siblings.every((t) => t.isCompleted);
        if (allCompleted) {
          final parentIndex = _todos.indexWhere((t) => t.id == todo.parentId);
          if (parentIndex != -1) {
            await _updateTodoStatus(_todos[parentIndex], true);
          }
        }
      } else {
        // If uncompleted -> Uncomplete parent if it was completed
        final parentIndex = _todos.indexWhere((t) => t.id == todo.parentId);
        if (parentIndex != -1 && _todos[parentIndex].isCompleted) {
          await _updateTodoStatus(_todos[parentIndex], false);
        }
      }
    }

    _sortTodos();
    await _normalizeSortOrders();
    _notifySafely();
  }

  Future<void> markTodoCompleted(String id) async {
    final index = _todos.indexWhere((todo) => todo.id == id);
    if (index == -1) return;
    if (_todos[index].isCompleted) {
      _sortTodos();
      _notifySafely();
      return;
    }
    await toggleTodo(id);
  }

  Future<void> removeTodo(String id) async {
    final idsToRemove = <String>{id};

    void addDescendants(String parentId) {
      final children = _todos.where((t) => t.parentId == parentId);
      for (var child in children) {
        idsToRemove.add(child.id);
        addDescendants(child.id);
      }
    }

    addDescendants(id);

    _todos.removeWhere((todo) => idsToRemove.contains(todo.id));
    _sortTodos();
    _notifySafely();

    for (final todoId in idsToRemove) {
      // 先删除标签关联
      await tagRepository.deleteTaskTagRelationsByTodoId(todoId);
      // 再删除任务
      await _repository.deleteTaskWithDescendants(todoId);
    }
    await _dependencyRepository.deleteForTasks(idsToRemove);
    for (final todoId in idsToRemove) {
      _dependencies.remove(todoId);
    }
    for (final deps in _dependencies.values) {
      deps.removeAll(idsToRemove);
    }
    _dependencies.removeWhere((_, deps) => deps.isEmpty);
    _notifySafely();
  }

  Future<void> updateTodo(TaskModel updatedTodo) async {
    final index = _todos.indexWhere((todo) => todo.id == updatedTodo.id);
    if (index != -1) {
      final oldTodo = _todos[index];
      final parentChanged = oldTodo.parentId != updatedTodo.parentId;
      updatedTodo = updatedTodo.copyWith(
        updatedAt: DateTime.now(),
        sortOrder: parentChanged
            ? _nextSortOrderFor(updatedTodo.parentId)
            : updatedTodo.sortOrder,
      );
      _todos[index] = updatedTodo;
      _sortTodos();
      if (parentChanged) {
        await _normalizeSortOrders(
          onlyParents: {oldTodo.parentId, updatedTodo.parentId},
        );
        updatedTodo =
            _todos.firstWhere((todo) => todo.id == updatedTodo.id);
      }
      _notifySafely();

      await _repository.updateTask(updatedTodo);
    }
  }

  // Move todo to a specific position relative to another todo
  Future<void> moveTodoTo(
    String sourceId,
    String targetId, {
    required bool above,
  }) async {
    final sourceIndex = _todos.indexWhere((t) => t.id == sourceId);
    final targetIndex = _todos.indexWhere((t) => t.id == targetId);

    if (sourceIndex == -1 || targetIndex == -1 || sourceId == targetId) {
      return;
    }

    final sourceTodo = _todos[sourceIndex];
    final targetTodo = _todos[targetIndex];
    final now = DateTime.now();
    final parentChanged = sourceTodo.parentId != targetTodo.parentId;
    final moved = parentChanged
        ? sourceTodo.copyWith(
            parentId: targetTodo.parentId,
            clearParentId: targetTodo.parentId == null,
            sortOrder: _nextSortOrderFor(targetTodo.parentId),
            updatedAt: now,
          )
        : sourceTodo.copyWith(updatedAt: now);

    _todos.removeAt(sourceIndex);
    final newTargetIndex = _todos.indexWhere((t) => t.id == targetId);
    _todos.insert(above ? newTargetIndex : newTargetIndex + 1, moved);

    if (parentChanged) {
      await _repository.updateTask(moved);
    }
    await _normalizeSortOrders(
      onlyParents: {sourceTodo.parentId, targetTodo.parentId},
    );
    _sortTodos();
    _notifySafely();
  }

  Future<void> convertToSubtask(String childId, String parentId) async {
    final childIndex = _todos.indexWhere((t) => t.id == childId);
    final parentIndex = _todos.indexWhere((t) => t.id == parentId);

    if (childIndex == -1 || parentIndex == -1) return;

    final child = _todos[childIndex];
    final parent = _todos[parentIndex];

    final newParentId = parent.parentId ?? parent.id;

    if (child.id == newParentId || child.parentId == newParentId) return;
    if (_wouldCreateCycle(child.id, newParentId)) return;

    final updatedChild = child.copyWith(
      parentId: newParentId,
      sortOrder: _nextSortOrderFor(newParentId),
      updatedAt: DateTime.now(),
    );

    // Update in memory
    _todos[childIndex] = updatedChild;

    await _repository.updateTask(updatedChild);
    await _normalizeSortOrders(
      onlyParents: {child.parentId, newParentId},
    );
    _sortTodos();
    _notifySafely();
  }

  bool _wouldCreateCycle(String childId, String newParentId) {
    final visited = <String>{};
    String? cursor = newParentId;
    while (cursor != null) {
      if (cursor == childId) return true;
      if (!visited.add(cursor)) return true;
      final index = _todos.indexWhere((t) => t.id == cursor);
      cursor = index == -1 ? null : _todos[index].parentId;
    }
    return false;
  }

  Future<void> detachFromParent(String childId) async {
    final childIndex = _todos.indexWhere((t) => t.id == childId);
    if (childIndex == -1) return;

    final child = _todos[childIndex];
    if (child.parentId == null) return;

    final newChild = child.copyWith(
      parentId: null,
      clearParentId: true,
      sortOrder: _nextSortOrderFor(null),
      updatedAt: DateTime.now(),
    );

    _todos[childIndex] = newChild;
    await _repository.updateTask(newChild);
    await _normalizeSortOrders(
      onlyParents: {child.parentId, null},
    );
    _sortTodos();
    _notifySafely();
  }

  // ========== 任务标签操作 ==========

  /// 获取任务的标签
  Future<List<TaskTagEntity>> getTagsForTask(String todoId) async {
    return await tagRepository.getTagsForTask(todoId);
  }

  /// 为任务添加标签
  Future<void> addTagToTask(String todoId, String tagId) async {
    await tagRepository.addTagToTask(todoId, tagId);
    _notifySafely();
  }

  /// 为任务移除标签
  Future<void> removeTagFromTask(String todoId, String tagId) async {
    await tagRepository.removeTagFromTask(todoId, tagId);
    _notifySafely();
  }

  /// 设置任务的标签（覆盖）
  Future<void> setTagsForTask(String todoId, List<String> tagIds) async {
    await tagRepository.setTagsForTask(todoId, tagIds);
    _notifySafely();
  }

  /// 删除任务的关联标签（任务删除时调用）
  Future<void> deleteRelationsForTask(String todoId) async {
    await tagRepository.deleteTaskTagRelationsByTodoId(todoId);
  }

  /// 删除任务的关联标签（批量）
  Future<void> deleteRelationsForTasks(List<String> todoIds) async {
    for (final todoId in todoIds) {
      await tagRepository.deleteTaskTagRelationsByTodoId(todoId);
    }
  }
}
