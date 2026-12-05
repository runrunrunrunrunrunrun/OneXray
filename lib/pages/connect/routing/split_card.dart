import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onexray/core/tools/traffic_format.dart';
import 'package:onexray/pages/connect/routing/monitor_l10n.dart';
import 'package:onexray/pages/theme/color.dart';
import 'package:onexray/pages/theme/font.dart';
import 'package:onexray/pages/theme/layout.dart';
import 'package:onexray/service/connect/coordinator.dart';
import 'package:onexray/service/connect/routing/monitor_model.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Color routingCategoryColor(
  AppPalette palette,
  RoutingOutboundCategory category,
) => switch (category) {
  RoutingOutboundCategory.proxy => palette.chart1,
  RoutingOutboundCategory.direct => palette.chart2,
  RoutingOutboundCategory.netbird => palette.chart5,
  RoutingOutboundCategory.block => palette.chart4,
  RoutingOutboundCategory.dns => palette.chart3,
  RoutingOutboundCategory.other => palette.mutedStrong,
};

class RoutingSplitBar extends StatelessWidget {
  const RoutingSplitBar({
    super.key,
    required this.categories,
    this.height = 10,
  });

  final List<RoutingCategorySummary> categories;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final activeSegments = categories
        .where((c) => c.share > 0.001)
        .toList(growable: false);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        color: palette.secondary,
        child: activeSegments.isEmpty
            ? const SizedBox.expand()
            : Row(
                children: [
                  for (var i = 0; i < activeSegments.length; i++) ...[
                    if (i > 0) Container(width: 1.5, color: palette.card),
                    Expanded(
                      flex: math.max(
                        1,
                        (activeSegments[i].share * 1000).round(),
                      ),
                      child: Container(
                        color: routingCategoryColor(
                          palette,
                          activeSegments[i].category,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class RoutingSplitCard extends StatelessWidget {
  const RoutingSplitCard({
    super.key,
    required this.view,
    this.onOpenMonitor,
    this.showTopRules = false,
    this.withTopMargin = true,
  });

  final ConnectionView view;
  final VoidCallback? onOpenMonitor;
  final bool showTopRules;
  final bool withTopMargin;

  @override
  Widget build(BuildContext context) {
    final runtime = view.runtime;
    final routing = view.traffic?.routing;
    if (view.phase != ConnectionPhase.connected ||
        runtime == null ||
        routing == null) {
      return const SizedBox.shrink();
    }

    final snapshot = RoutingMonitorSnapshot.build(
      runtime: runtime,
      traffic: view.traffic,
      outboundSpeeds: view.outboundSpeeds,
    );
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final topRules =
        snapshot.rules
            .where((r) => r.hits > 0 && !r.isInternalDns)
            .toList(growable: false)
          ..sort((a, b) => b.hits.compareTo(a.hits));

    final card = Card(
      key: const ValueKey('runtime-routing-split'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(ml.cardTitle, style: AppTypography.panelTitle),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: snapshot.activeCount > 0
                        ? palette.runningSurface
                        : palette.secondary,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: Text(
                    ml.activeCountBadge(snapshot.activeCount),
                    style: AppTypography.code.copyWith(
                      color: snapshot.activeCount > 0
                          ? palette.runningText
                          : palette.mutedStrong,
                    ),
                  ),
                ),
                if (onOpenMonitor != null) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    key: const ValueKey('open-routing-monitor'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onOpenMonitor,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(ml.openDashboard),
                        const SizedBox(width: 2),
                        const Icon(LucideIcons.chevronRight, size: 15),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            RoutingSplitBar(categories: snapshot.categories),
            const SizedBox(height: 12),
            if (snapshot.categories.isEmpty ||
                (snapshot.totalConnections == 0 &&
                    snapshot.totalUplink + snapshot.totalDownlink == 0))
              Text(
                ml.waitingTelemetry,
                style: AppTypography.supporting.copyWith(
                  color: palette.mutedForeground,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in snapshot.categories)
                    _CategoryMetricPill(item: cat),
                ],
              ),
            if (showTopRules && topRules.isNotEmpty) ...[
              const SizedBox(height: 14),
              Divider(height: 1, color: palette.border),
              const SizedBox(height: 12),
              Text(
                ml.topRulesTitle,
                style: AppTypography.code.copyWith(
                  color: palette.mutedForeground,
                ),
              ),
              const SizedBox(height: 8),
              for (final rule in topRules.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: routingCategoryColor(palette, rule.category),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ml.ruleDisplayName(rule.ruleTag),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.supporting.copyWith(
                            color: palette.foreground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ml.hitsLabel(rule.hits),
                        style: AppTypography.code.copyWith(
                          color: palette.mutedForeground,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatTraffic(rule.totalBytes, connection: true),
                        textDirection: TextDirection.ltr,
                        style: AppTypography.code.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );

    if (!withTopMargin) return card;
    return Padding(padding: const EdgeInsets.only(top: 16), child: card);
  }
}

class _CategoryMetricPill extends StatelessWidget {
  const _CategoryMetricPill({required this.item});

  final RoutingCategorySummary item;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final color = routingCategoryColor(palette, item.category);
    final percent = (item.share * 100).round();
    final metricText = item.category == RoutingOutboundCategory.block
        ? '${item.totalConnections}'
        : item.totalSpeed > 0
        ? '${formatTraffic(item.totalSpeed, connection: true)}/s'
        : formatTraffic(item.totalBytes, connection: true);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: palette.secondary,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            ml.categoryLabel(item.category),
            style: AppTypography.code.copyWith(
              color: palette.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '$percent%',
            style: AppTypography.code.copyWith(color: palette.mutedForeground),
          ),
          const SizedBox(width: 6),
          Text(
            metricText,
            textDirection: TextDirection.ltr,
            style: AppTypography.code.copyWith(color: palette.mutedStrong),
          ),
          if (item.activeConnections > 0) ...[
            const SizedBox(width: 5),
            Text(
              '(${item.activeConnections})',
              style: AppTypography.code.copyWith(color: palette.runningText),
            ),
          ],
        ],
      ),
    );
  }
}

class RoutingPipelinePreviewCard extends StatelessWidget {
  const RoutingPipelinePreviewCard({
    super.key,
    required this.modeTitle,
    this.onOpenMonitor,
  });

  final String modeTitle;
  final VoidCallback? onOpenMonitor;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    return Card(
      key: const ValueKey('routing-pipeline-preview'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.route, size: 17, color: palette.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(ml.previewTitle, style: AppTypography.rowTitle),
                ),
                if (onOpenMonitor != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onOpenMonitor,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(ml.openDashboard),
                        const SizedBox(width: 2),
                        const Icon(LucideIcons.chevronRight, size: 15),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _PipelineNode(label: ml.inboundNode),
                Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: palette.mutedForeground,
                ),
                _PipelineNode(label: modeTitle, highlighted: true),
                Icon(
                  LucideIcons.arrowRight,
                  size: 14,
                  color: palette.mutedForeground,
                ),
                _PipelineNode(label: ml.outboundNode),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ml.previewSubtitle(modeTitle),
              style: AppTypography.code.copyWith(
                color: palette.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PipelineNode extends StatelessWidget {
  const _PipelineNode({required this.label, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? palette.selectedSurface : palette.secondary,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: highlighted
              ? palette.primary.withValues(alpha: .35)
              : palette.border,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.code.copyWith(
          color: highlighted ? palette.primaryText : palette.foreground,
          fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );
  }
}
