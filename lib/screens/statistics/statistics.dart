import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../i18n/i18n.dart';
import '../../providers/statistics_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/glass/gradient_background.dart';
import 'components/habit_tracking_section.dart';
import 'components/overview_card.dart';
import 'components/task_completion_card.dart';
import 'components/task_ranking_list.dart';
import 'components/weekly_chart.dart';

/// 统计页：桌面与移动共用 GradientBackground 与同一套响应式栅格。
class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key});

  static const double _maxContentWidth = 1180;

  @override
  Widget build(BuildContext context) {
    final i18n = APPi18n.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(i18n.statistics),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          Consumer<StatisticsProvider>(
            builder: (context, stats, _) {
              return IconButton(
                tooltip: i18n.refresh,
                onPressed: stats.isLoading ? null : () => stats.loadAllData(),
                icon: stats.isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              );
            },
          ),
        ],
      ),
      body: GradientBackground(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final horizontalPadding = width >= 1000
                ? 32.0
                : width >= 600
                ? 24.0
                : 16.0;
            return Consumer<StatisticsProvider>(
              builder: (context, stats, _) {
                if (stats.isLoading && stats.overview == null) {
                  return _StatsSkeleton(horizontalPadding: horizontalPadding);
                }
                return RefreshIndicator(
                  onRefresh: stats.loadAllData,
                  color: scheme.primary,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      MediaQuery.paddingOf(context).top + kToolbarHeight + 16,
                      horizontalPadding,
                      32,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: _maxContentWidth,
                        ),
                        child: LayoutBuilder(
                          builder: (context, contentConstraints) {
                            final contentWidth = contentConstraints.maxWidth;
                            final isWide = contentWidth >= 900;
                            final gap = contentWidth >= 700 ? 20.0 : 16.0;
                            final taskSection = isWide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 360,
                                        child: TaskCompletionCard(
                                          isDark: isDark,
                                          i18n: i18n,
                                        ),
                                      ),
                                      SizedBox(width: gap),
                                      Expanded(
                                        child: TaskRankingList(
                                          isDark: isDark,
                                          i18n: i18n,
                                          isDesktop: true,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      TaskCompletionCard(
                                        isDark: isDark,
                                        i18n: i18n,
                                      ),
                                      SizedBox(height: gap),
                                      TaskRankingList(
                                        isDark: isDark,
                                        i18n: i18n,
                                      ),
                                    ],
                                  );

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (stats.error != null) ...[
                                  _ErrorBanner(
                                    message: i18n.errorUnknown,
                                    retryLabel: i18n.retry,
                                    onRetry: stats.loadAllData,
                                  ),
                                  SizedBox(height: gap),
                                ],
                                OverviewCard(isDark: isDark, i18n: i18n),
                                SizedBox(height: gap),
                                WeeklyChart(isDark: isDark, i18n: i18n),
                                SizedBox(height: gap),
                                taskSection,
                                SizedBox(height: gap),
                                HabitTrackingSection(
                                  isDark: isDark,
                                  i18n: i18n,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withAlpha(180),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onErrorContainer,
            ),
            child: Text(retryLabel),
          ),
        ],
      ),
    );
  }
}

class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton({required this.horizontalPadding});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = scheme.onSurface.withAlpha(isDark ? 22 : 12);

    Widget block(double height) => Container(
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(DesignTokens.radiusXLarge),
        border: Border.all(
          color: scheme.outlineVariant.withAlpha(isDark ? 55 : 70),
        ),
      ),
    );

    return SingleChildScrollView(
      key: const Key('stats-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        MediaQuery.paddingOf(context).top + kToolbarHeight + 16,
        horizontalPadding,
        32,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                block(188),
                const SizedBox(height: 20),
                block(330),
                const SizedBox(height: 20),
                block(220),
                const SizedBox(height: 20),
                block(190),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
