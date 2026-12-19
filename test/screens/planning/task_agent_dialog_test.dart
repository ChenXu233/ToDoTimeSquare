import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_tag_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/ai_settings_provider.dart';
import 'package:todo_time_square/providers/todo_provider.dart';
import 'package:todo_time_square/screens/planning/components/task_agent_dialog.dart';
import 'package:todo_time_square/services/ai_provider.dart';
import 'package:todo_time_square/services/task_planning_agent.dart';

class _FakeAIProvider implements AIProvider {
  _FakeAIProvider(this.response);
  final String? response;

  @override
  Future<String?> complete(String prompt) async => response;

  @override
  Stream<String> completeStream(String prompt) async* {
    if (response != null) yield response!;
  }
}

const _planResponse = '''{"summary":"两步完成","subtasks":[
  {"title":"调研","description":"收集资料","estimated_minutes":30,"importance":2,"depends_on":[]},
  {"title":"实现","description":"编码","estimated_minutes":45,"importance":1,"depends_on":[0]}
]}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TodoProvider todoProvider;
  late AISettingsProvider aiSettings;
  late String rootId;

  Future<void> pumpDialog(
    WidgetTester tester, {
    TaskPlanningAgent? agent,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TodoProvider>.value(value: todoProvider),
          ChangeNotifierProvider<AISettingsProvider>.value(value: aiSettings),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: APPi18n.supportedLocales,
          localizationsDelegates: APPi18n.localizationsDelegates,
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const ValueKey('open-agent'),
                  onPressed: () {
                    final root = todoProvider.todos.firstWhere(
                      (t) => t.id == rootId,
                    );
                    showDialog<List<String>>(
                      context: context,
                      builder: (_) => TaskAgentDialog(
                        initialTask: root,
                        agent: agent,
                        now: DateTime(2026, 1, 5, 8, 30),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('open-agent')));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    todoProvider = TodoProvider(
      repository: TodoRepository(db),
      tagRepository: TaskTagRepository(db),
    );
    await todoProvider.initialized;
    rootId = await todoProvider.addTodo('构建新功能', description: '为任务加入 AI 规划');
    aiSettings = AISettingsProvider();
    await aiSettings.initialized;
  });

  tearDown(() async {
    todoProvider.dispose();
    aiSettings.dispose();
    await db.close();
  });

  testWidgets('generates a plan preview and applies subtasks with dependencies', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final agent = TaskPlanningAgent(_FakeAIProvider(_planResponse));
    await pumpDialog(tester, agent: agent);

    expect(find.text('AI 拆解与时间块排期'), findsOneWidget);
    expect(find.byKey(const ValueKey('agent-generate-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('agent-apply-button')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('agent-generate-button')));
    await tester.pumpAndSettle();

    expect(find.text('两步完成'), findsOneWidget);
    expect(find.textContaining('拆解与排期预览'), findsOneWidget);
    expect(find.textContaining('调研'), findsWidgets);
    expect(find.textContaining('实现'), findsWidgets);
    expect(find.textContaining('前置任务: #1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('agent-apply-button')));
    await tester.pumpAndSettle();

    expect(find.text('AI 拆解与时间块排期'), findsNothing);
    final subtasks = todoProvider.getSubTasks(rootId);
    expect(subtasks, hasLength(2));
    final research = subtasks.firstWhere((t) => t.title == '调研');
    final implement = subtasks.firstWhere((t) => t.title == '实现');
    expect(research.parentId, rootId);
    expect(research.estimatedDuration, 30);
    expect(research.plannedStartTime, isNotNull);
    expect(implement.estimatedDuration, 45);
    expect(implement.plannedStartTime, isNotNull);
    expect(
      implement.plannedStartTime!.isAfter(research.plannedStartTime!),
      isTrue,
    );
    expect(todoProvider.dependenciesOf(implement.id), {research.id});
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a configuration error when no API key is configured', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpDialog(tester, agent: null);
    expect(find.text('请先在设置中配置 AI API Key'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('agent-generate-button')));
    await tester.pump();
    expect(find.textContaining('请先配置'), findsNothing);
    // The inline warning and error both mention configuring the key.
    expect(find.text('请先在设置中配置 AI API Key'), findsWidgets);
    expect(find.byKey(const ValueKey('agent-apply-button')), findsNothing);
    expect(todoProvider.getSubTasks(rootId), isEmpty);
  });
}
