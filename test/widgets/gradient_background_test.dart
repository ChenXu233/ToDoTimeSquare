import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_time_square/widgets/glass/gradient_background.dart';

void main() {
  testWidgets('GradientBackground expands to fill loose bounded constraints', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GradientBackground(child: SizedBox(width: 120, height: 80)),
        ),
      ),
    );

    // Scaffold 给 body 的是松约束；背景仍应铺满整个可用视口，
    // 而不是收缩到内容尺寸，否则内容较短时下方会露出 Scaffold 底色。
    expect(
      tester.getRect(find.byType(GradientBackground)),
      const Rect.fromLTWH(0, 0, 800, 600),
    );
  });
}
