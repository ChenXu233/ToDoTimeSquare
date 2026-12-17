import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/screens/statistics/statistics.dart';
import 'stats_test_harness.dart';

void main() {
  final sizes = <String, Size>{
    'phone_390x844': const Size(390, 844),
    'tablet_800x900': const Size(800, 900),
    'desktop_1280x900': const Size(1280, 900),
  };

  for (final entry in sizes.entries) {
    testWidgets('statistics screen golden ${entry.key}', (tester) async {
      await pumpStatsScreen(tester, size: entry.value);
      await expectLater(
        find.byType(StatisticsScreen),
        matchesGoldenFile('goldens/stats_${entry.key}.png'),
      );
    });
  }
}
