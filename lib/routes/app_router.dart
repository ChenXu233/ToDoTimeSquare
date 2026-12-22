import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../screens/home.dart' as home_screen;
import '../screens/pomodoro/pomodoro_screen.dart';
import '../models/models.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/tag_management_screen.dart';
import '../screens/todo/todo_list_screen.dart';
import '../screens/statistics/statistics.dart';
import '../screens/planning/plan_screen.dart';

// 创建路由配置
final GoRouter appRouter = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (BuildContext context, GoRouterState state) {
        return const home_screen.HomeScreen();
      },
      routes: [
        GoRoute(
          path: 'pomodoro',
          builder: (BuildContext context, GoRouterState state) {
            final extra = state.extra;
            final TaskModel? task = extra is TaskModel ? extra : null;
            return PomodoroScreen(initialTask: task);
          },
        ),
        GoRoute(
          path: 'settings',
          builder: (BuildContext context, GoRouterState state) {
            return const SettingsScreen();
          },
          routes: [
            GoRoute(
              path: 'tags',
              builder: (BuildContext context, GoRouterState state) {
                return const TagManagementScreen();
              },
            ),
          ],
        ),
        GoRoute(
          path: 'todo',
          builder: (BuildContext context, GoRouterState state) {
            return const TodoListScreen();
          },
        ),
        GoRoute(
          path: 'statistics',
          builder: (BuildContext context, GoRouterState state) {
            return const StatisticsScreen();
          },
        ),
        GoRoute(
          path: 'plan',
          builder: (BuildContext context, GoRouterState state) {
            final extra = state.extra;
            if (extra is PlanningViewMode) {
              return PlanScreen(initialMode: extra);
            }
            if (extra is String && extra.isNotEmpty) {
              return PlanScreen(
                initialMode: PlanningViewMode.dag,
                initialFocusTaskId: extra,
              );
            }
            return const PlanScreen();
          },
        ),
      ],
    ),
  ],
);
