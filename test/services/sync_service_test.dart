import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/dtos/sync_settings.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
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
}
