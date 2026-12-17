import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/dtos/statistics_dto.dart';
import '../../../providers/statistics_provider.dart';
import 'stats_glass_panel.dart';

/// 专注趋势图：日期连续补零、真实日期绑定、支持 7/30 天切换与摘要数据。
class WeeklyChart extends StatelessWidget {
  final bool isDark;
  final APPi18n i18n;

  const WeeklyChart({super.key, required this.isDark, required this.i18n});

  @override
  Widget build(BuildContext context) {
    final stats = context.watch<StatisticsProvider>();
    final scheme = Theme.of(context).colorScheme;
    final trend = stats.weeklyTrend;
    // 数据按日期升序渲染，缺失日期已在 Repository 中补零。
    final data = (trend?.dailyData ?? stats.dailyStats).reversed.toList();
    final totalMinutes =
        trend?.weekTotalMinutes ??
        data.fold<int>(0, (sum, d) => sum + d.focusMinutes);
    final avgMinutes =
        trend?.avgDailyMinutes ??
        (data.isEmpty ? 0.0 : totalMinutes / data.length);
    final bestMinutes =
        trend?.bestDayMinutes ??
        data.fold<int>(
          0,
          (max, d) => d.focusMinutes > max ? d.focusMinutes : max,
        );

    return StatsGlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.insights_rounded, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    i18n.focusTrend,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (stats.isLoading) ...[
                    const SizedBox(width: 10),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              SegmentedButton<StatisticsRange>(
                key: const Key('stats-range-selector'),
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: WidgetStateProperty.all(
                    const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  textStyle: WidgetStateProperty.all(
                    Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                segments: [
                  ButtonSegment<StatisticsRange>(
                    value: StatisticsRange.week,
                    label: Text(i18n.last7Days),
                  ),
                  ButtonSegment<StatisticsRange>(
                    value: StatisticsRange.month,
                    label: Text(i18n.last30Days),
                  ),
                ],
                selected: {stats.range},
                onSelectionChanged: stats.isLoading
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) {
                          stats.setRange(selection.first);
                        }
                      },
              ),
            ],
          ),
          const SizedBox(height: 16),
          _RangeSummary(
            total: '$totalMinutes',
            average: _formatAverage(avgMinutes),
            best: '$bestMinutes',
            i18n: i18n,
          ),
          const SizedBox(height: 20),
          if (totalMinutes <= 0)
            _EmptyTrend(i18n: i18n)
          else
            _buildPlot(context, data),
        ],
      ),
    );
  }

  String _formatAverage(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1);
  }

  Widget _buildPlot(BuildContext context, List<DailyStatisticsDTO> data) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final days = data.length;
    final isCompactAxis = days > 10;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final maxMinutes = data.fold<int>(
      0,
      (max, d) => d.focusMinutes > max ? d.focusMinutes : max,
    );
    final reference = maxMinutes <= 0 ? 1 : maxMinutes;
    final chartHeight = MediaQuery.sizeOf(context).width >= 700 ? 188.0 : 170.0;
    const valueLabelSpace = 24.0;
    final maxBarHeight = chartHeight - valueLabelSpace;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: chartHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ChartGridPainter(
                    color: scheme.outlineVariant.withAlpha(isDark ? 60 : 80),
                    divisions: 4,
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(days, (index) {
                  final day = data[index];
                  final minutes = day.focusMinutes;
                  final isToday = index == days - 1;
                  final isPeak = minutes > 0 && minutes == maxMinutes;
                  final showValue = !isCompactAxis || isPeak;
                  final tooltip =
                      '${day.date.month}/${day.date.day} · $minutes ${i18n.minutes} · ${i18n.focusSessions(day.sessions)}';
                  final barHeight = minutes <= 0
                      ? 0.0
                      : math.max(3.0, maxBarHeight * minutes / reference);
                  final barColors = isToday
                      ? [scheme.primary, scheme.primary.withAlpha(170)]
                      : [
                          scheme.primary.withAlpha(isDark ? 180 : 150),
                          scheme.primary.withAlpha(isDark ? 70 : 60),
                        ];

                  return Expanded(
                    child: Tooltip(
                      message: tooltip,
                      child: Semantics(
                        label: tooltip,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompactAxis ? 1.5 : 6,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (showValue)
                                SizedBox(
                                  height: valueLabelSpace,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      minutes > 0 ? '$minutes' : '',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: isToday
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(height: valueLabelSpace),
                              AnimatedContainer(
                                key: ValueKey(
                                  'stat-bar-${day.date.year}-${day.date.month}-${day.date.day}',
                                ),
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                    bottom: Radius.circular(3),
                                  ),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: barColors,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: List.generate(days, (index) {
            final date = data[index].date;
            final showLabel =
                !isCompactAxis || index % 5 == 0 || index == days - 1;
            final label = isCompactAxis
                ? '${date.month}/${date.day}'
                : _weekdayLabel(date, locale);
            return Expanded(
              child: Text(
                showLabel ? label : '',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: textTheme.labelSmall?.copyWith(
                  color: index == days - 1
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                  fontWeight: index == days - 1
                      ? FontWeight.w700
                      : FontWeight.w500,
                  fontSize: isCompactAxis ? 10 : 12,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  String _weekdayLabel(DateTime date, String locale) {
    try {
      return DateFormat('E', locale).format(date);
    } catch (_) {
      return DateFormat('E', 'en').format(date);
    }
  }
}

class _RangeSummary extends StatelessWidget {
  const _RangeSummary({
    required this.total,
    required this.average,
    required this.best,
    required this.i18n,
  });

  final String total;
  final String average;
  final String best;
  final APPi18n i18n;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      (i18n.rangeTotal, total, i18n.minutes),
      (i18n.dailyAverage, average, i18n.minutes),
      (i18n.bestDay, best, i18n.minutes),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withAlpha(isDark ? 22 : 12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 30,
                color: scheme.outlineVariant.withAlpha(80),
              ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    items[i].$1,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: items[i].$2,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                          ),
                          TextSpan(
                            text: ' ${items[i].$3}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyTrend extends StatelessWidget {
  const _EmptyTrend({required this.i18n});

  final APPi18n i18n;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 180,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: 44,
              color: scheme.onSurfaceVariant.withAlpha(120),
            ),
            const SizedBox(height: 10),
            Text(
              i18n.noFocusDataYet,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: () => context.push('/pomodoro'),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(i18n.startFocusNow),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartGridPainter extends CustomPainter {
  const _ChartGridPainter({required this.color, required this.divisions});

  final Color color;
  final int divisions;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i <= divisions; i++) {
      final y = size.height * i / divisions;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartGridPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.divisions != divisions;
  }
}
