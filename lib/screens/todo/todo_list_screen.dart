import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../i18n/i18n.dart';
import '../../widgets/glass/glass_button.dart';
import '../../widgets/glass/gradient_background.dart';
import 'components/todo_list_widget.dart';

class TodoListScreen extends StatelessWidget {
  const TodoListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(i18n.allTasks),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: i18n.dagFocusInGraph,
              child: GlassIconButton(
                key: const ValueKey('todo-list-open-dag'),
                icon: Icons.account_tree_outlined,
                semanticLabel: i18n.dagFocusInGraph,
                size: 38,
                iconSize: 20,
                onPressed: () => context.push('/plan'),
              ),
            ),
          ),
        ],
      ),
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: const Padding(
                padding: EdgeInsets.all(16.0),
                child: TodoListWidget(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
