import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/dtos/sync_settings.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/models/repositories/task_dependency_repository.dart';
import 'package:todo_time_square/services/auth_service.dart';
import 'package:todo_time_square/services/sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    AppDatabase.setInstanceForTesting(db);
  });

  tearDown(() async {
    await AppDatabase.closeDatabase();
  });

  http.Response jsonResponse(Map<String, dynamic> body, [int status = 200]) {
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  test('sync keeps server updated_at, sends sort_order, and does not echo server records', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp': now - 10000,
    });
    final repository = TodoRepository(db);
    await repository.createTask(TaskModel(
      id: 'local-1',
      title: 'Local',
      importance: 1,
      isCompleted: false,
      sortOrder: 7,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now - 3000),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(now - 3000),
    ));

    final syncBodies = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      if (request.method == 'POST' && request.url.path == '/sync') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        syncBodies.add(body);
        if (syncBodies.length == 1) {
          return jsonResponse({
            'success': true,
            'server_timestamp': now - 500,
            'client_applied': (body['records'] as List).length,
            'server_records': [
              {
                'id': 'todo_remote-1',
                'entity_type': 'todo',
                'entity_id': 'remote-1',
                'operation': 'update',
                'data': {
                  'id': 'remote-1',
                  'title': 'Remote',
                  'description': null,
                  'estimated_duration': null,
                  'importance': 1,
                  'planned_start_time': null,
                  'is_completed': 0,
                  'parent_id': null,
                  'sort_order': 5,
                  'created_at': now - 6000,
                  'updated_at': now - 5000,
                  'completed_at': null,
                },
                'timestamp': now - 5000,
                'version': 1,
              },
            ],
            'conflicts': [],
            'message': null,
          });
        }
        return jsonResponse({
          'success': true,
          'server_timestamp': now - 100,
          'client_applied': 0,
          'server_records': [],
          'conflicts': [],
          'message': null,
        });
      }
      return http.Response('not found', 404);
    });

    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    final firstResponse = await syncService.sync('token');
    expect(firstResponse.success, isTrue);

    // 上传了 sort_order
    final uploaded = (syncBodies.first['records'] as List)
        .cast<Map<String, dynamic>>();
    expect(uploaded, hasLength(1));
    expect(uploaded.single['entity_id'], 'local-1');
    expect((uploaded.single['data'] as Map)['sort_order'], 7);

    // 下载记录保留服务端 updated_at 与 sort_order
    final remote = await repository.getTaskById('remote-1');
    expect(remote, isNotNull);
    expect(remote!.title, 'Remote');
    expect(remote.sortOrder, 5);
    // Drift 默认以秒精度存储 DateTime
    expect(
      remote.updatedAt.millisecondsSinceEpoch,
      ((now - 5000) ~/ 1000) * 1000,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('last_sync_timestamp'), now - 500);

    // 第二次同步不应把刚下载的服务器记录再上传（无回声）
    await syncService.sync('token');
    expect(syncBodies, hasLength(2));
    expect(syncBodies[1]['records'], isEmpty);
  });

  test('merge of server records is atomic: invalid record rolls back earlier ones', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp': now - 10000,
    });

    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      if (request.method == 'POST' && request.url.path == '/sync') {
        return jsonResponse({
          'success': true,
          'server_timestamp': now - 500,
          'client_applied': 0,
          'server_records': [
            {
              'id': 'todo_ok-1',
              'entity_type': 'todo',
              'entity_id': 'ok-1',
              'operation': 'update',
              'data': {
                'id': 'ok-1',
                'title': 'Valid',
                'importance': 1,
                'is_completed': 0,
                'created_at': now - 6000,
                'updated_at': now - 5000,
              },
              'timestamp': now - 5000,
              'version': 1,
            },
            {
              'id': 'todo_bad-1',
              'entity_type': 'todo',
              'entity_id': 'bad-1',
              'operation': 'update',
              'data': {
                'id': 'bad-1',
                'title': 'Invalid updated_at',
                'updated_at': 'not-a-number',
              },
              'timestamp': now - 5000,
              'version': 1,
            },
          ],
          'conflicts': [],
          'message': null,
        });
      }
      return http.Response('not found', 404);
    });

    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await expectLater(syncService.sync('token'), throwsA(anything));

    final rows = await db.select(db.todos).get();
    expect(rows, isEmpty);
  });

  test('sync uploads and merges task dependency edges', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'last_sync_timestamp': now - 10000,
    });
    final repository = TodoRepository(db);
    for (final id in ['local-a', 'local-b']) {
      await repository.createTask(TaskModel(
        id: id,
        title: id,
        importance: 1,
        isCompleted: false,
        createdAt: DateTime.fromMillisecondsSinceEpoch(now - 7000),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(now - 7000),
      ));
    }
    final dependencyRepository = TaskDependencyRepository(db);
    await dependencyRepository.addDependency(
      'local-b',
      'local-a',
      now: DateTime.fromMillisecondsSinceEpoch(now - 3000),
    );

    final syncBodies = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      if (request.method == 'POST' && request.url.path == '/sync') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        syncBodies.add(body);
        if (syncBodies.length == 1) {
          return jsonResponse({
            'success': true,
            'server_timestamp': now - 500,
            'client_applied': 0,
            'server_records': [
              {
                'id': 'task_dependency_remote-a|remote-b',
                'entity_type': 'task_dependency',
                'entity_id': 'remote-a|remote-b',
                'operation': 'update',
                'data': {
                  'todo_id': 'remote-a',
                  'depends_on_todo_id': 'remote-b',
                  'created_at': now - 6000,
                  'updated_at': now - 5000,
                },
                'timestamp': now - 5000,
                'version': 1,
              },
            ],
            'conflicts': [],
            'message': null,
          });
        }
        return jsonResponse({
          'success': true,
          'server_timestamp': now - 100,
          'client_applied': 0,
          'server_records': [],
          'conflicts': [],
          'message': null,
        });
      }
      return http.Response('not found', 404);
    });

    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    final response = await syncService.sync('token');
    expect(response.success, isTrue);
    final uploaded = (syncBodies.first['records'] as List)
        .cast<Map<String, dynamic>>();
    final uploadedDependency = uploaded.firstWhere(
      (record) => record['entity_type'] == 'task_dependency',
    );
    expect(uploadedDependency['entity_id'], 'local-b|local-a');
    expect(
      (uploadedDependency['data'] as Map)['depends_on_todo_id'],
      'local-a',
    );

    final stored = await dependencyRepository.getAllDependencies();
    expect(
      stored.any(
        (d) => d.todoId == 'remote-a' && d.dependsOnTodoId == 'remote-b',
      ),
      isTrue,
    );
    expect(
      stored.any(
        (d) => d.todoId == 'local-b' && d.dependsOnTodoId == 'local-a',
      ),
      isTrue,
    );
  });

  test('updateBaseUrl 立即改变后续同步请求地址并忽略空地址', () async {
    final requestedUrls = <String>[];
    final client = MockClient((request) async {
      requestedUrls.add(request.url.toString());
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      if (request.method == 'POST' && request.url.path == '/sync') {
        return jsonResponse({
          'success': true,
          'server_timestamp': DateTime.now().millisecondsSinceEpoch,
          'client_applied': 0,
          'server_records': <dynamic>[],
          'conflicts': <dynamic>[],
          'message': null,
        });
      }
      return http.Response('not found', 404);
    });

    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://first.local:8000/'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await syncService.sync('token');
    expect(requestedUrls.where((u) => u.startsWith('http://first.local:8000/')), hasLength(2));

    syncService.updateBaseUrl('http://second.local:9000/');
    expect(syncService.baseUrl, 'http://second.local:9000');
    requestedUrls.clear();
    await syncService.sync('token');
    expect(requestedUrls, hasLength(2));
    expect(requestedUrls.every((u) => u.startsWith('http://second.local:9000/')), isTrue);

    syncService.updateBaseUrl('   ');
    expect(syncService.baseUrl, 'http://second.local:9000');
  });

  test('标签与习惯按修改时间增量上传，合并保留 updated_at 且不回声', () async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (nowMs ~/ 1000) * 1000;
    final lastSync = base - 10000;
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': lastSync});

    // 早已同步过的标签，之后被改名/改色：created_at 早于 lastSync，但 updated_at 晚于 lastSync。
    await db.into(db.taskTags).insert(TaskTagsCompanion(
      id: const drift.Value('tag-renamed'),
      name: const drift.Value('改名后的标签'),
      color: const drift.Value('#112233'),
      type: const drift.Value(1),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
      updatedAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 4000)),
    ));

    // 未修改过的老习惯不应被重复上传；老数据 updated_at 为 null 但刚创建的仍应上传。
    await db.into(db.habits).insert(HabitsCompanion(
      id: const drift.Value('habit-unchanged'),
      name: const drift.Value('老习惯'),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
    ));
    await db.into(db.habits).insert(HabitsCompanion(
      id: const drift.Value('habit-archived'),
      name: const drift.Value('归档习惯'),
      isActive: const drift.Value(false),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
      updatedAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 3000)),
      archivedAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 3000)),
    ));
    await db.into(db.habits).insert(HabitsCompanion(
      id: const drift.Value('habit-legacy-new'),
      name: const drift.Value('迁移后老结构新建习惯'),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 2000)),
    ));

    final uploadedBatches = <List<Map<String, dynamic>>>[];
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      if (request.method == 'POST' && request.url.path == '/sync') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        uploadedBatches.add((body['records'] as List).cast<Map<String, dynamic>>());
        return jsonResponse({
          'success': true,
          'server_timestamp': nowMs,
          'client_applied': (body['records'] as List).length,
          'server_records': uploadedBatches.length == 1
              ? [
                  {
                    'id': 'tag_tag-remote',
                    'entity_type': 'tag',
                    'entity_id': 'tag-remote',
                    'operation': 'update',
                    'data': {
                      'id': 'tag-remote',
                      'user_id': 'local',
                      'name': '服务端标签',
                      'color': '#445566',
                      'type': 0,
                      'is_preset': 0,
                      'usage_count': 2,
                      'created_at': base - 9000,
                      'updated_at': base - 6000,
                    },
                    'timestamp': base - 6000,
                    'version': 1,
                  },
                  {
                    'id': 'habit_habit-remote',
                    'entity_type': 'habit',
                    'entity_id': 'habit-remote',
                    'operation': 'update',
                    'data': {
                      'id': 'habit-remote',
                      'name': '服务端习惯',
                      'target_type': 0,
                      'target_value': 1,
                      'is_active': 1,
                      'created_at': base - 9000,
                      'updated_at': base - 6000,
                    },
                    'timestamp': base - 6000,
                    'version': 1,
                  },
                ]
              : <dynamic>[],
          'conflicts': <dynamic>[],
          'message': null,
        });
      }
      return http.Response('not found', 404);
    });

    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await syncService.sync('token');
    final first = uploadedBatches.first;
    final tagUpload = first.singleWhere((r) => r['entity_id'] == 'tag-renamed');
    expect(tagUpload['timestamp'], base - 4000);
    expect(first.where((r) => r['entity_id'] == 'habit-unchanged'), isEmpty);
    expect(first.singleWhere((r) => r['entity_id'] == 'habit-archived')['timestamp'], base - 3000);
    expect(first.singleWhere((r) => r['entity_id'] == 'habit-legacy-new')['timestamp'], base - 2000);

    final mergedTag = await (db.select(db.taskTags)..where((t) => t.id.equals('tag-remote'))).getSingle();
    expect(mergedTag.updatedAt.millisecondsSinceEpoch, base - 6000);
    final mergedHabit = await (db.select(db.habits)..where((t) => t.id.equals('habit-remote'))).getSingle();
    expect(mergedHabit.updatedAt?.millisecondsSinceEpoch, base - 6000);

    // 第二次同步不能把刚合并的标签/习惯回传（_mergeTag 曾写 now 导致回声）
    await syncService.sync('token');
    expect(uploadedBatches[1], isEmpty);
  });

  test('replaceDependencies/removeDependency 把删除作为 delete 上传且不重复不刷新保留边', () async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (nowMs ~/ 1000) * 1000;
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': base - 30000});

    final depRepo = TaskDependencyRepository(db);
    await depRepo.addDependency('b', 'a', now: DateTime.fromMillisecondsSinceEpoch(base - 15000));
    await depRepo.addDependency('b', 'c', now: DateTime.fromMillisecondsSinceEpoch(base - 15000));

    final uploads = <List<Map<String, dynamic>>>[];
    final serverTimes = [base - 10000, base - 10000, base - 2000, base - 2000, base];
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      uploads.add((body['records'] as List).cast<Map<String, dynamic>>());
      final idx = (uploads.length - 1).clamp(0, serverTimes.length - 1);
      return jsonResponse({
        'success': true,
        'server_timestamp': serverTimes[idx],
        'client_applied': (body['records'] as List).length,
        'server_records': <dynamic>[],
        'conflicts': <dynamic>[],
        'message': null,
      });
    });
    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    // 首次把存量边上传，推进 last_sync_timestamp 到 base-10000
    await syncService.sync('token');
    expect(uploads.first.where((r) => r['entity_type'] == 'task_dependency'), hasLength(2));
    await syncService.sync('token');
    expect(uploads[1], isEmpty);

    // 覆盖依赖：只删 b->a，保留 b->c
    await depRepo.replaceDependencies(
      'b',
      {'c'},
      now: DateTime.fromMillisecondsSinceEpoch(base - 5000),
    );
    await syncService.sync('token');
    final third = uploads[2];
    final deleted = third.singleWhere((r) => r['entity_type'] == 'task_dependency');
    expect(deleted['operation'], 'delete');
    expect(deleted['entity_id'], 'b|a');
    expect((deleted['data'] as Map)['todo_id'], 'b');
    expect((deleted['data'] as Map)['depends_on_todo_id'], 'a');
    expect(third.where((r) => r['entity_id'] == 'b|c'), isEmpty);

    // 紧接着再同步，墓碑不得重复上传
    await syncService.sync('token');
    expect(uploads[3], isEmpty);

    // 重新添加同一条边后清除旧墓碑，只上传新边
    await depRepo.addDependency('b', 'a', now: DateTime.fromMillisecondsSinceEpoch(base - 1000));
    await syncService.sync('token');
    final fifth = uploads[4];
    final readded = fifth.singleWhere((r) => r['entity_type'] == 'task_dependency');
    expect(readded['entity_id'], 'b|a');
    expect(readded['operation'], isNot('delete'));
  });

  test('removeDependency 对本地不存在的边不产生误删墓碑', () async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (nowMs ~/ 1000) * 1000;
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': base - 10000});
    final depRepo = TaskDependencyRepository(db);
    await depRepo.removeDependency('never', 'existed', now: DateTime.fromMillisecondsSinceEpoch(base - 1000));
    final tombstones = await db.select(db.syncMetadataTable).get();
    expect(tombstones, isEmpty);
  });

  test('deleteForTasks 级联删除的所有依赖边都会上传墓碑', () async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (nowMs ~/ 1000) * 1000;
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': base - 20000});

    final depRepo = TaskDependencyRepository(db);
    await depRepo.addDependency('a', 'b', now: DateTime.fromMillisecondsSinceEpoch(base - 15000));
    await depRepo.addDependency('b', 'c', now: DateTime.fromMillisecondsSinceEpoch(base - 15000));
    await depRepo.addDependency('c', 'd', now: DateTime.fromMillisecondsSinceEpoch(base - 15000));

    await depRepo.deleteForTasks(['b'], now: DateTime.fromMillisecondsSinceEpoch(base - 1000));

    List<Map<String, dynamic>>? uploaded;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      uploaded = (body['records'] as List).cast<Map<String, dynamic>>();
      return jsonResponse({
        'success': true,
        'server_timestamp': nowMs,
        'client_applied': uploaded!.length,
        'server_records': <dynamic>[],
        'conflicts': <dynamic>[],
        'message': null,
      });
    });
    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await syncService.sync('token');
    final records = uploaded!;
    final deletes = records.where((r) => r['operation'] == 'delete').map((r) => r['entity_id']).toSet();
    expect(deletes, {'a|b', 'b|c'});
    // c|d 未受影响：不作为 delete 删除（作为普通增量记录保留是正常的）
    expect(records.where((r) => r['entity_id'] == 'c|d' && r['operation'] == 'delete'), isEmpty);
  });

  test('服务端 delete 记录删除本地对应实体且不回传、不写入空字段覆盖', () async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (nowMs ~/ 1000) * 1000;
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': base - 10000});

    await db.into(db.taskTags).insert(TaskTagsCompanion(
      id: const drift.Value('tag-x'),
      name: const drift.Value('待删除标签'),
      color: const drift.Value('#123456'),
      type: const drift.Value(1),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
      updatedAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
    ));
    await db.into(db.habits).insert(HabitsCompanion(
      id: const drift.Value('habit-x'),
      name: const drift.Value('待删除习惯'),
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
    ));
    await db.into(db.taskDependencies).insert(TaskDependenciesCompanion.insert(
      todoId: 'keep-todo',
      dependsOnTodoId: 'gone-todo',
      createdAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
      updatedAt: drift.Value(DateTime.fromMillisecondsSinceEpoch(base - 60000)),
    ));

    final uploadedBatches = <List<Map<String, dynamic>>>[];
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      uploadedBatches.add((body['records'] as List).cast<Map<String, dynamic>>());
      return jsonResponse({
        'success': true,
        'server_timestamp': base + 500,
        'client_applied': 0,
        'server_records': [
          {
            'id': 'tag_tag-x',
            'entity_type': 'tag',
            'entity_id': 'tag-x',
            'operation': 'delete',
            'data': {},
            'timestamp': base - 1000,
            'version': 2,
          },
          {
            'id': 'habit_habit-x',
            'entity_type': 'habit',
            'entity_id': 'habit-x',
            'operation': 'delete',
            'data': {},
            'timestamp': base - 1000,
            'version': 2,
          },
          {
            'id': 'task_dependency_keep-todo|gone-todo',
            'entity_type': 'task_dependency',
            'entity_id': 'keep-todo|gone-todo',
            'operation': 'delete',
            'data': {},
            'timestamp': base - 1000,
            'version': 2,
          },
        ],
        'conflicts': <dynamic>[],
        'message': null,
      });
    });
    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await syncService.sync('token');
    expect(await (db.select(db.taskTags)..where((t) => t.id.equals('tag-x'))).get(), isEmpty);
    expect(await (db.select(db.habits)..where((t) => t.id.equals('habit-x'))).get(), isEmpty);
    expect(
      await (db.select(db.taskDependencies)..where((t) => t.todoId.equals('keep-todo'))).get(),
      isEmpty,
    );

    await syncService.sync('token');
    expect(uploadedBatches[1], isEmpty);
  });

  test('与上次水位同一秒的修改和删除墓碑仍会上传，不因秒精度截断漏传', () async {
    final secBase = ((DateTime.now().millisecondsSinceEpoch - 3600000) ~/ 1000) * 1000;
    final lastSyncMs = secBase + 100; // 同一秒的 .100 时刻完成过同步
    SharedPreferences.setMockInitialValues({'last_sync_timestamp': lastSyncMs});

    final depRepo = TaskDependencyRepository(db);
    await depRepo.addDependency('b', 'a', now: DateTime.fromMillisecondsSinceEpoch(secBase - 60000));
    // 同一秒的 .800 时刻删除该边（Drift 存为秒整数后与水位秒相同，> 会漏掉，>= 能覆盖）
    await depRepo.removeDependency('b', 'a', now: DateTime.fromMillisecondsSinceEpoch(secBase + 800));

    List<Map<String, dynamic>>? uploaded;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/users/me') {
        return jsonResponse({'id': 42});
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      uploaded = (body['records'] as List).cast<Map<String, dynamic>>();
      return jsonResponse({
        'success': true,
        'server_timestamp': secBase + 2000,
        'client_applied': uploaded!.length,
        'server_records': <dynamic>[],
        'conflicts': <dynamic>[],
        'message': null,
      });
    });
    final syncService = SyncService(
      authService: AuthService(client: client),
      syncSettings: const SyncSettings(baseUrl: 'http://test.local'),
      client: client,
    );
    addTearDown(syncService.dispose);

    await syncService.sync('token');
    final depUploads = uploaded!.where((r) => r['entity_type'] == 'task_dependency');
    expect(depUploads, hasLength(1));
    expect(depUploads.single['operation'], 'delete');
  });
}
