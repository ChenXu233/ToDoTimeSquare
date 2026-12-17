import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/i18n.dart';
import '../../../models/dtos/statistics_dto.dart';
import '../../../providers/statistics_provider.dart';
import 'stats_glass_panel.dart';

/// 任务专注排行：紧凑横向条形列表，默认显示前 5 名，可展开全部。
class TaskRankingList extends StatefulWidget {
  final bool isDark;
  final APPi18n i18n;
  final bool isDesktop;

  const TaskRankingList({
    super.key,
    required this.isDark,
    required this.i18n,
    this.isDesktop = false,
  });

  @override
  State<TaskRankingList> createState() => _TaskRankingListState();
}

class _TaskRankingListState extends State<TaskRankingList> {
  static const int _collapsedCount = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final stats = context.watch<StatisticsProvider>();
    final items = stats.taskFocusList;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final visibleItems = _expanded
        ? items
        : items.take(_collapsedCount).toList();
    final maxMinutes = items.isEmpty
        ? 0
        : items.fold<int>(
            0,
            (max, item) => item.totalMinutes > max ? item.totalMinutes : max,
          );

    return StatsGlassPanel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary.withAlpha(28),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.leaderboard_rounded,
                  size: 19,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.i18n.taskFocusRanking,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (items.isNotEmpty)
                Text(
                  widget.i18n.topRanking(items.length),
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            _buildEmpty(context)
          else ...[
            for (var i = 0; i < visibleItems.length; i++) ...[
              if (i > 0)
                Divider(height: 1, color: scheme.outlineVariant.withAlpha(70)),
              _RankingRow(
                index: i,
                item: visibleItems[i],
                maxMinutes: maxMinutes,
                i18n: widget.i18n,
              ),
            ],
            if (items.length > _collapsedCount)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _expanded ? widget.i18n.showLess : widget.i18n.showMore,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          Icon(
            Icons.bar_chart_rounded,
            size: 40,
            color: scheme.onSurfaceVariant.withAlpha(120),
          ),
          const SizedBox(height: 10),
          Text(
            widget.i18n.noFocusDataYet,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.index,
    required this.item,
    required this.maxMinutes,
    required this.i18n,
  });

  final int index;
  final TaskFocusStatsDTO item;
  final int maxMinutes;
  final APPi18n i18n;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isTop = index == 0;
    final fraction = maxMinutes <= 0
        ? 0.0
        : (item.totalMinutes / maxMinutes).clamp(0.0, 1.0).toDouble();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '${index + 1}'.padLeft(2, '0'),
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: isTop
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withAlpha(160),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.taskTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${item.totalMinutes}',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isTop ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      i18n.minutes,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 6,
                          backgroundColor: scheme.primary.withAlpha(22),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            scheme.primary.withAlpha(isTop ? 255 : 150),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      i18n.focusSessions(item.sessions),
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
