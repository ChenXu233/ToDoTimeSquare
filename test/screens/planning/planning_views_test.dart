import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:todo_time_square/i18n/i18n.dart';
import 'package:todo_time_square/models/database/app_database.dart';
import 'package:todo_time_square/models/repositories/task_tag_repository.dart';
import 'package:todo_time_square/models/repositories/todo_repository.dart';
import 'package:todo_time_square/providers/todo_provider.dart';
import 'package:todo_time_square/screens/planning/components/dag_graph_view.dart';
import 'package:todo_time_square/screens/planning/components/gantt_view.dart';
import 'package:todo_time_square/screens/planning/plan_screen.dart';

TaskModel _task(
  String id,
  String title, {
  DateTime? plannedStartTime,
  int? estimatedDuration,
}) {
  return TaskModel(
    id: id,
    title: title,
    importance: 2,
    isCompleted: false,
    plannedStartTime: plannedStartTime,
    estimatedDuration: estimatedDuration,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: APPi18n.supportedLocales,
    localizationsDelegates: APPi18n.localizationsDelegates,
    theme: ThemeData(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('DagGraphView renders layered nodes, status labels and taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tasks = [
      _task('a', 'Alpha'),
      _task('b', 'Beta'),
      _task('c', 'Gamma'),
    ];
    TaskModel? tapped;
    await tester.pumpWidget(
      _wrap(
        DagGraphView(
          tasks: tasks,
          dependencies: const {
            'b': {'a'},
            'c': {'b'},
          },
          onTaskTap: (task) => tapped = task,
        ),
      ),
    );
    await tester.pump();

    final a = find.byKey(const ValueKey('dag-node-a'));
    final b = find.byKey(const ValueKey('dag-node-b'));
    final c = find.byKey(const ValueKey('dag-node-c'));
    expect(a, findsOneWidget);
    expect(b, findsOneWidget);
    expect(c, findsOneWidget);
    expect(tester.getTopLeft(b).dx, greaterThan(tester.getTopLeft(a).dx));
    expect(tester.getTopLeft(c).dx, greaterThan(tester.getTopLeft(b).dx));
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('可开始'), findsOneWidget);
    expect(find.text('等待前置任务'), findsNWidgets(2));

    await tester.tap(b);
    expect(tapped?.id, 'b');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'GanttView shows blocks, day navigation, unscheduled chips and taps',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final day = DateTime(2026, 1, 5);
      final scheduled = _task(
        'flow',
        'Deep work',
        plannedStartTime: DateTime(2026, 1, 5, 9),
        estimatedDuration: 45,
      );
      final unscheduled = _task('later', 'Later task');
      TaskModel? tapped;
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            height: 650,
            child: GanttView(
              tasks: [scheduled, unscheduled],
              dependencies: const {
                'flow': {'later'},
              },
              initialDate: day,
              onTaskTap: (task) => tapped = task,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('2026-01-05'), findsOneWidget);
      expect(find.byKey(const ValueKey('gantt-block-flow')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('gantt-unscheduled-later')),
        findsOneWidget,
      );
      expect(find.textContaining('未排期任务'), findsOneWidget);
      expect(find.text('Deep work'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('gantt-block-flow')));
      expect(tapped?.id, 'flow');
      await tester.tap(find.byKey(const ValueKey('gantt-unscheduled-later')));
      expect(tapped?.id, 'later');

      await tester.tap(find.byKey(const ValueKey('gantt-prev-day')));
      await tester.pump();
      expect(find.text('2026-01-04'), findsOneWidget);
      expect(find.byKey(const ValueKey('gantt-block-flow')), findsNothing);
      expect(find.text('这一天还没有排期任务'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('gantt-next-day')));
      await tester.pump();
      expect(find.byKey(const ValueKey('gantt-block-flow')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('PlanScreen switches views and edits dependencies via dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase(NativeDatabase.memory());
    final todoRepository = TodoRepository(db);
    final provider = TodoProvider(
      repository: todoRepository,
      tagRepository: TaskTagRepository(db),
    );
    addTearDown(() async {
      provider.dispose();
      await db.close();
    });
    await provider.initialized;
    final a = await provider.addTodo('设计');
    final b = await provider.addTodo('实现');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: APPi18n.supportedLocales,
          localizationsDelegates: APPi18n.localizationsDelegates,
          theme: ThemeData(useMaterial3: true),
          home: const PlanScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('任务规划'), findsOneWidget);
    expect(find.byKey(ValueKey('dag-node-$a')), findsOneWidget);
    expect(find.byKey(ValueKey('dag-node-$b')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('dag-node-$b')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('task-detail-dependencies')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('task-detail-dependencies')));
    await tester.pumpAndSettle();
    expect(find.text('管理依赖'), findsWidgets);
    await tester.tap(find.byKey(ValueKey('dependency-option-$a')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('dependency-save-button')));
    await tester.pumpAndSettle();
    expect(provider.dependenciesOf(b), {a});
    expect(find.text('依赖已保存'), findsOneWidget);

    // 点击遮罩空白处关闭详情弹窗后切换甘特图。
    await tester.tapAt(const Offset(6, 6));
    await tester.pumpAndSettle();

    await tester.tap(find.text('甘特图'));
    await tester.pumpAndSettle();
    expect(find.byType(GanttView), findsOneWidget);
    expect(find.byType(DagGraphView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'PlanScreen header fits a narrow phone viewport without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase(NativeDatabase.memory());
      final provider = TodoProvider(
        repository: TodoRepository(db),
        tagRepository: TaskTagRepository(db),
      );
      addTearDown(() async {
        provider.dispose();
        await db.close();
      });
      await provider.initialized;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: APPi18n.supportedLocales,
            localizationsDelegates: APPi18n.localizationsDelegates,
            theme: ThemeData(useMaterial3: true),
            home: const PlanScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DAG 图'), findsOneWidget);
      expect(find.text('甘特图'), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-agent-action')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
