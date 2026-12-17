import 'package:material_ui/material_ui.dart';
import '../../../../i18n/i18n.dart';
import '../../../../models/entities/habit_model.dart';
import '../../../../widgets/glass/glass_container.dart';

/// 习惯表单对话框
class HabitFormDialog extends StatefulWidget {
  final APPi18n i18n;
  final void Function(String name, String? description, String? color) onSave;
  final HabitEntity? habit; // 如果传入则编辑模式

  const HabitFormDialog({
    super.key,
    required this.i18n,
    required this.onSave,
    this.habit,
  });

  static Future<void> show(
    BuildContext context, {
    required APPi18n i18n,
    required void Function(String name, String? description, String? color)
    onSave,
    HabitEntity? habit,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: habit != null ? i18n.editHabit : i18n.addHabit,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) {
        return HabitFormDialog(i18n: i18n, onSave: onSave, habit: habit);
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
    );
  }

  @override
  State<HabitFormDialog> createState() => _HabitFormDialogState();
}

class _HabitFormDialogState extends State<HabitFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _selectedColor = '#4CAF50';

  // 预设颜色
  final List<String> _colorOptions = [
    '#4CAF50', // Green
    '#2196F3', // Blue
    '#9C27B0', // Purple
    '#FF9800', // Orange
    '#E91E63', // Pink
    '#00BCD4', // Cyan
    '#F44336', // Red
    '#795548', // Brown
  ];

  @override
  void initState() {
    super.initState();
    if (widget.habit != null) {
      _nameController.text = widget.habit!.name;
      _descriptionController.text = widget.habit!.description ?? '';
      _selectedColor = widget.habit!.color ?? '#4CAF50';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.habit != null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = colorScheme.onSurface;

    final glassColor = Color.alphaBlend(
      colorScheme.primary.withAlpha(((0.08) * 255).round()),
      isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Material(
          color: Colors.transparent,
          child: GlassContainer(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            color: glassColor,
            opacity: 0.1,
            blur: 20,
            border: Border.all(
              color: colorScheme.outlineVariant.withAlpha(
                ((0.3) * 255).round(),
              ),
              width: 1,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 标题栏
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEditing
                            ? widget.i18n.editHabit
                            : widget.i18n.addHabit,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: textColor,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          Icons.close,
                          color: textColor.withAlpha(((0.5) * 255).round()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 习惯名称
                  TextFormField(
                    controller: _nameController,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: widget.i18n.habitName,
                      hintText: widget.i18n.habitNamePlaceholder,
                      labelStyle: TextStyle(
                        color: textColor.withAlpha(((0.7) * 255).round()),
                      ),
                      hintStyle: TextStyle(
                        color: textColor.withAlpha(((0.4) * 255).round()),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: textColor.withAlpha(((0.1) * 255).round()),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: colorScheme.primary),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: textColor.withAlpha(((0.05) * 255).round()),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return widget.i18n.pleaseEnterTitle;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // 描述（可选）
                  TextFormField(
                    controller: _descriptionController,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: widget.i18n.habitDescription,
                      labelStyle: TextStyle(
                        color: textColor.withAlpha(((0.7) * 255).round()),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: textColor.withAlpha(((0.1) * 255).round()),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: colorScheme.primary),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: textColor.withAlpha(((0.05) * 255).round()),
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 24),

                  // 颜色选择
                  Text(
                    widget.i18n.habitColor,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _colorOptions.map((color) {
                      final isSelected = _selectedColor == color;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedColor = color;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Color(
                              int.parse(color.replaceAll('#', '0xFF')),
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected
                                  ? textColor
                                  : Colors.transparent,
                              width: 3,
                            ),
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                  color: Colors.black.withAlpha(50),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                            ],
                          ),
                          child: isSelected
                              ? Icon(
                                  Icons.check,
                                  color:
                                      ThemeData.estimateBrightnessForColor(
                                            Color(
                                              int.parse(
                                                color.replaceAll('#', '0xFF'),
                                              ),
                                            ),
                                          ) ==
                                          Brightness.dark
                                      ? Colors.white
                                      : Colors.black,
                                  size: 20,
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 32),

                  // 底部操作按钮
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: textColor.withAlpha(
                            ((0.7) * 255).round(),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(widget.i18n.cancel),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          widget.i18n.save,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      widget.onSave(
        _nameController.text.trim(),
        _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        _selectedColor,
      );
      Navigator.of(context).pop();
    }
  }
}
