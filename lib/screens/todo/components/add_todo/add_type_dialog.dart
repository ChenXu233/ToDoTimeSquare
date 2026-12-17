import 'package:material_ui/material_ui.dart';
import '../../../../../i18n/i18n.dart';
import '../../../../../screens/statistics/components/habit_form_dialog.dart';
import 'add_todo_modal.dart';
import '../../../../providers/habit_provider.dart';
import 'package:provider/provider.dart';

class AddTypeDialog extends StatelessWidget {
  const AddTypeDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) => const AddTypeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return SimpleDialog(
      title: Text(i18n.addTask),
      children: [
        SimpleDialogOption(
          onPressed: () {
            Navigator.pop(context);
            showGeneralDialog(
              context: context,
              barrierDismissible: true,
              barrierLabel: i18n.addTodoTitle,
              barrierColor: Colors.transparent,
              transitionDuration: const Duration(milliseconds: 300),
              pageBuilder: (context, animation, secondaryAnimation) {
                return const AddTodoModal();
              },
              transitionBuilder:
                  (context, animation, secondaryAnimation, child) {
                    return ScaleTransition(
                      scale: CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutBack,
                      ),
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
            );
          },
          child: Row(
            children: [
              Icon(Icons.task_alt, color: colorScheme.primary),
              const SizedBox(width: 16),
              Text(i18n.addTodo),
            ],
          ),
        ),
        SimpleDialogOption(
          onPressed: () {
            Navigator.pop(context);
            HabitFormDialog.show(
              context,
              i18n: APPi18n.of(context)!,
              onSave: (name, description, color) async {
                final habitProvider = context.read<HabitProvider>();
                await habitProvider.addHabit(
                  name: name,
                  description: description,
                  color: color,
                );
              },
            );
          },
          child: Row(
            children: [
              Icon(Icons.repeat, color: colorScheme.secondary),
              const SizedBox(width: 16),
              Text(i18n.addHabit),
            ],
          ),
        ),
      ],
    );
  }
}
