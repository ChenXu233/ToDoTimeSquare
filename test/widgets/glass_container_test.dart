import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_time_square/widgets/glass/glass_container.dart';

void main() {
  testWidgets('GlassContainer skips BackdropFilter when blur is zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 160,
          height: 160,
          child: GlassContainer(
            blur: 0,
            child: SizedBox(key: ValueKey('glass-child')),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byKey(const ValueKey('glass-child')), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 160,
          height: 160,
          child: GlassContainer(
            child: SizedBox(key: ValueKey('glass-child')),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
