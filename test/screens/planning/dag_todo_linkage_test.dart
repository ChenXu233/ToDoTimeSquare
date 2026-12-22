import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_tag_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/todo_provider.dart';
import 'package:todo_time_square/screens/planning/plan_screen.dart';
import 'package:todo_time_square/screens/todo/components/todo_item.dart';
import 'package:todo_time_square/widgets/glass/glass_button.dart';
import 'package:todo_time_square/widgets/glass/glass_container.dart';
import 'package:todo_time_square/widgets/glass/glass_popup_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(AppDatabase, TodoProvider, String, String)> setupDbWithDeps() async {
    final db = AppDatabase(NativeDatabase.memory());
    final provider = TodoProvider(
      repository: TodoRepository(db),
      tagRepository: TaskTagRepository(db),
    );
    await provider.initialized;
    final a = await provider.addTodo('需求分析');
    final b = await provider.addTodo('编码实现');
    final ok = await provider.addDependency(b, a);
    if (!ok) throw StateError('expected valid dependency');
    return (db, provider, a, b);
  }

  Widget host(TodoProvider provider, Widget home) {
    return ChangeNotifierProvider<TodoProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: APPi18n.supportedLocales,
        localizationsDelegates: APPi18n.localizationsDelegates,
        theme: ThemeData(useMaterial3: true),
        home: home,
      ),
    );
  }

  testWidgets('DAG 节点快捷完成持久化并立即解除下游 Todo 阻塞，页面无原生按钮', (tester) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (db, provider, a, b) = await setupDbWithDeps();
    addTearDown(() async {
      provider.dispose();
      await db.close();
    });

    expect(provider.isBlockedByDependencies(b), isTrue);
    await tester.pumpWidget(host(provider, const PlanScreen()));
    await tester.pumpAndSettle();

    // 节点复用玻璃容器，页面不再使用原生 FilledButton/ElevatedButton/OutlinedButton。
    final nodeA = find.byKey(ValueKey('dag-node-$a'));
    expect(nodeA, findsOneWidget);
    expect(
      find.descendant(of: nodeA, matching: find.byType(GlassContainer)),
      findsWidgets,
    );
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.text('等待前置任务'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('dag-toggle-$a')));
    await tester.pumpAndSettle();

    // 重新从数据库读取，确认完成状态真正落库而非仅内存显示。
    await provider.reload();
    expect(provider.todos.firstWhere((t) => t.id == a).isCompleted, isTrue);
    expect(provider.isBlockedByDependencies(b), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('等待前置任务'), findsNothing);
    expect(find.text('可开始'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DAG 右键打开玻璃菜单并进入玻璃依赖弹窗，搜索过滤节点', (tester) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (db, provider, a, b) = await setupDbWithDeps();
    addTearDown(() async {
      provider.dispose();
      await db.close();
    });

    await tester.pumpWidget(host(provider, const PlanScreen()));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey('dag-node-$b')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((w) => w is GlassPopupMenuItem<String>),
      findsWidgets,
    );

    await tester.tap(find.text('管理依赖'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('dependency-save-button')),
      findsOneWidget,
    );
    expect(find.byType(GlassButton), findsWidgets);

    await tester.tapAt(const Offset(6, 6));
    await tester.pumpAndSettle();
    // 若还叠着详情弹窗则再点一次遮罩。
    if (find.byKey(const ValueKey('task-detail-title')).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();
    }

    // 搜索过滤：输入不存在的词后节点隐藏，清空后恢复。
    await tester.enterText(
      find.byKey(const ValueKey('dag-search-field')),
      '不存在的任务',
    );
    await tester.pump();
    expect(find.byKey(ValueKey('dag-node-$a')), findsNothing);
    expect(find.byKey(ValueKey('dag-node-$b')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('dag-search-field')),
      '需求',
    );
    await tester.pump();
    expect(find.byKey(ValueKey('dag-node-$a')), findsOneWidget);
    expect(find.byKey(ValueKey('dag-node-$b')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TodoItem 展示 DAG 阻塞徽标并可点击打开依赖，initialFocusTaskId 定位节点', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (db, provider, a, b) = await setupDbWithDeps();
    addTearDown(() async {
      provider.dispose();
      await db.close();
    });

    final bTask = provider.todos.firstWhere((t) => t.id == b);
    var manageTapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: APPi18n.supportedLocales,
        localizationsDelegates: APPi18n.localizationsDelegates,
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: TodoItem(
              todo: bTask,
              onToggle: () {},
              onShowMenu: (_) {},
              onEdit: () {},
              onDelete: () {},
              isBlocked: provider.isBlockedByDependencies(b),
              dependencyCount: 1,
              onManageDependencies: () => manageTapped++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final badge = find.byKey(ValueKey('todo-blocked-$b'));
    expect(badge, findsOneWidget);
    await tester.tap(badge);
    expect(manageTapped, 1);

    // 模拟从 Todo 页带任务 ID 跳入 DAG：自动聚焦并弹出该任务的详情。
    await tester.pumpWidget(host(provider, PlanScreen(initialFocusTaskId: b)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-detail-title')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('task-detail-title'))).data,
      '编码实现',
    );
    expect(find.byKey(ValueKey('dag-node-$b')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
