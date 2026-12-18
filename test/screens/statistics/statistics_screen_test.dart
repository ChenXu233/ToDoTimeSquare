import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_time_square/providers/statistics_provider.dart';
import 'package:todo_time_square/screens/statistics/components/habit_tracking_section.dart';
import 'package:todo_time_square/screens/statistics/components/overview_card.dart';
import 'package:todo_time_square/screens/statistics/components/task_completion_card.dart';
import 'package:todo_time_square/screens/statistics/components/task_ranking_list.dart';
import 'package:todo_time_square/screens/statistics/components/weekly_chart.dart';
import 'package:todo_time_square/widgets/glass/gradient_background.dart';
import 'stats_test_harness.dart';

Finder _trendBars() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('stat-bar-'),
);

void main() {
  final sizes = <String, Size>{
    'phone 390': const Size(390, 844),
    'tablet 800': const Size(800, 900),
    'desktop 1280': const Size(1280, 900),
  };

  for (final entry in sizes.entries) {
    testWidgets(
      'statistics screen renders all sections without overflow at ${entry.key}',
      (tester) async {
        final fixture = await pumpStatsScreen(tester, size: entry.value);

        expect(tester.takeException(), isNull);
        expect(find.byType(OverviewCard), findsOneWidget);
        expect(find.byType(WeeklyChart), findsOneWidget);
        expect(find.byType(TaskCompletionCard), findsOneWidget);
        expect(find.byType(TaskRankingList), findsOneWidget);
        expect(find.byType(HabitTrackingSection), findsOneWidget);
        expect(find.text('Task Focus Ranking'), findsOneWidget); // 不再重复标题
        expect(find.text('Focus Trend'), findsOneWidget);
        expect(find.text('Read'), findsOneWidget);
        expect(find.text('25'), findsWidgets);
        expect(_trendBars(), findsNWidgets(7));
        expect(fixture.stats.range, StatisticsRange.week);
      },
    );
  }

  testWidgets('gradient background fills a tall viewport with short content', (
    tester,
  ) async {
    await pumpStatsScreen(tester, size: const Size(1280, 1600));

    expect(
      tester.getRect(find.byType(GradientBackground)),
      const Rect.fromLTWH(0, 0, 1280, 1600),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('chart range toggle reloads zero-filled 7/30 day data', (
    tester,
  ) async {
    final fixture = await pumpStatsScreen(tester);

    expect(_trendBars(), findsNWidgets(7));
    final twoDaysAgo = DateTime.now().subtract(const Duration(days: 2));
    // 缺失日期也应有柱子（高度为 0），防止日期错位
    expect(
      find.byKey(
        ValueKey(
          'stat-bar-${twoDaysAgo.year}-${twoDaysAgo.month}-${twoDaysAgo.day}',
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(fixture.stats.range, StatisticsRange.month);
    expect(fixture.stats.weeklyTrend!.dailyData, hasLength(30));
    expect(_trendBars(), findsNWidgets(30));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranking collapses to five rows and expands all tasks', (
    tester,
  ) async {
    await pumpStatsScreen(tester);

    expect(find.text('Show all'), findsOneWidget);
    // 7 个有专注记录的任务，默认只展示 Top 5
    expect(find.text('Task 6'), findsNothing);
    expect(find.text('Task 5'), findsOneWidget);

    await tester.ensureVisible(find.text('Show all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Task 6'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty data shows guidance CTA and empty panels', (tester) async {
    await pumpStatsScreen(tester, withData: false);

    expect(find.text('0'), findsWidgets);
    expect(find.text('Start focusing'), findsOneWidget);
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.text('No habits yet'), findsOneWidget);
    expect(_trendBars(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checking in a habit updates the panel count and snackbar', (
    tester,
  ) async {
    final fixture = await pumpStatsScreen(tester);
    expect(fixture.habits.checkedInTodayCount, 1);
    expect(find.text('1/2 checked in'), findsOneWidget);

    await tester.ensureVisible(find.text('Check In'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check In'));
    await tester.pumpAndSettle();
    expect(fixture.habits.checkedInTodayCount, 2);
    expect(find.text('2/2 checked in'), findsOneWidget);
    expect(find.text('Great job! Keep it up!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zh locale renders localized labels and weekday bars', (
    tester,
  ) async {
    await pumpStatsScreen(tester, locale: 'zh', size: const Size(390, 844));

    expect(find.text('统计'), findsOneWidget);
    expect(find.text('专注趋势'), findsOneWidget);
    expect(find.text('任务专注排行'), findsOneWidget);
    expect(find.text('近 30 天'), findsOneWidget);
    expect(_trendBars(), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });
}
