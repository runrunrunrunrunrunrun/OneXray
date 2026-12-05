import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onexray/core/tools/traffic_format.dart';
import 'package:onexray/pages/connect/dialogs.dart';
import 'package:onexray/pages/connect/routing/monitor_l10n.dart';
import 'package:onexray/pages/connect/routing/speed_chart.dart';
import 'package:onexray/pages/connect/routing/split_card.dart';
import 'package:onexray/pages/main/page_visibility.dart';
import 'package:onexray/pages/shared/alert.dart';
import 'package:onexray/pages/shared/widgets/adaptive_dialog.dart';
import 'package:onexray/pages/shared/widgets/page_app_bar.dart';
import 'package:onexray/pages/shared/widgets/responsive_content.dart';
import 'package:onexray/pages/theme/color.dart';
import 'package:onexray/pages/theme/font.dart';
import 'package:onexray/pages/theme/layout.dart';
import 'package:onexray/service/connect/coordinator.dart';
import 'package:onexray/service/connect/routing/monitor_model.dart';
import 'package:onexray/service/shared/xray/metrics/routing_model.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum _MonitorTab { connections, rules, overview }

enum _ConnStateFilter { active, closed, all }

enum _ConnSortOrder { latest, traffic, duration }

class RoutingMonitorPage extends StatefulWidget {
  const RoutingMonitorPage({super.key, this.coordinator});

  final ConnectionCoordinator? coordinator;

  @override
  State<RoutingMonitorPage> createState() => _RoutingMonitorPageState();
}

class _RoutingMonitorPageState extends State<RoutingMonitorPage> {
  static const int _maxHistorySamples = 30;
  final Object _visibilityToken = Object();
  final TextEditingController _connSearchController = TextEditingController();
  final TextEditingController _ruleSearchController = TextEditingController();

  late final ConnectionCoordinator _coordinator =
      widget.coordinator ?? ConnectionCoordinator.instance;

  _MonitorTab _tab = _MonitorTab.connections;
  _ConnStateFilter _connFilter = _ConnStateFilter.all;
  _ConnSortOrder _connSort = _ConnSortOrder.latest;
  RoutingOutboundCategory? _selectedCategory;
  bool _showInternalDns = false;
  bool _onlyHitRules = false;
  bool _paused = false;
  bool _closingConnections = false;
  ConnectionView? _frozenView;

  final List<SpeedSamplePoint> _speedHistory = [];
  int _lastSampledAtMs = -1;
  Object? _lastRuntimeIdentity;

  @override
  void initState() {
    super.initState();
    _coordinator.state.addListener(_onStateChanged);
    _recordSample(_coordinator.state.value);
  }

  @override
  void dispose() {
    _coordinator.state.removeListener(_onStateChanged);
    _coordinator.setTrafficVisible(_visibilityToken, false);
    _connSearchController.dispose();
    _ruleSearchController.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    final view = _coordinator.state.value;
    _recordSample(view);
    if (!_paused) {
      setState(() {});
    }
  }

  void _recordSample(ConnectionView view) {
    final runtime = view.runtime;
    final traffic = view.traffic;
    if (view.phase != ConnectionPhase.connected || runtime == null) {
      if (_lastRuntimeIdentity != null) {
        _speedHistory.clear();
        _lastSampledAtMs = -1;
        _lastRuntimeIdentity = null;
      }
      return;
    }
    if (_lastRuntimeIdentity != runtime.identity) {
      _speedHistory.clear();
      _lastSampledAtMs = -1;
      _lastRuntimeIdentity = runtime.identity;
    }
    if (traffic == null || traffic.sampledAtMs == _lastSampledAtMs) return;
    _lastSampledAtMs = traffic.sampledAtMs;

    final snap = RoutingMonitorSnapshot.build(
      runtime: runtime,
      traffic: traffic,
      outboundSpeeds: view.outboundSpeeds,
    );
    var proxySpeed = 0;
    var directSpeed = 0;
    var netbirdSpeed = 0;
    for (final cat in snap.categories) {
      switch (cat.category) {
        case RoutingOutboundCategory.proxy:
          proxySpeed += cat.totalSpeed;
        case RoutingOutboundCategory.direct:
          directSpeed += cat.totalSpeed;
        case RoutingOutboundCategory.netbird:
          netbirdSpeed += cat.totalSpeed;
        default:
          break;
      }
    }
    _speedHistory.add(
      SpeedSamplePoint(
        proxySpeed: proxySpeed,
        directSpeed: directSpeed,
        netbirdSpeed: netbirdSpeed,
      ),
    );
    if (_speedHistory.length > _maxHistorySamples) {
      _speedHistory.removeRange(0, _speedHistory.length - _maxHistorySamples);
    }
  }

  void _togglePause(ConnectionView currentView) {
    setState(() {
      if (_paused) {
        _paused = false;
        _frozenView = null;
      } else {
        _paused = true;
        _frozenView = currentView;
      }
    });
  }

  Future<void> _closeConnections({int? id, bool all = false}) async {
    if (_closingConnections) return;
    setState(() => _closingConnections = true);
    try {
      final closed = await _coordinator.closeTrackedConnections(
        id: id,
        all: all,
      );
      if (mounted) {
        final ml = RoutingMonitorL10n.of(context);
        ContextAlert.showToast(context, ml.closedToast(closed));
      }
    } catch (_) {
      // Ignore transient metrics endpoint errors on close requests.
    } finally {
      if (mounted) setState(() => _closingConnections = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ml = RoutingMonitorL10n.of(context);
    final palette = ColorManager.palette(context);
    final mobile =
        MediaQuery.sizeOf(context).width <= AppLayout.mobileBreakpoint;
    final view = _paused && _frozenView != null
        ? _frozenView!
        : _coordinator.state.value;
    final connected =
        view.phase == ConnectionPhase.connected && view.runtime != null;
    final snapshot = RoutingMonitorSnapshot.build(
      runtime: view.runtime,
      traffic: view.traffic,
      outboundSpeeds: view.outboundSpeeds,
    );
    final hasNetBird = snapshot.categories.any(
      (c) => c.category == RoutingOutboundCategory.netbird,
    );

    return PageVisibility(
      onChanged: (visible) =>
          _coordinator.setTrafficVisible(_visibilityToken, visible),
      child: Scaffold(
        appBar: PageAppBar(
          title: Text(ml.dashboardTitle),
          headingAction: connected
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('monitor-pause-btn'),
                      tooltip: _paused ? ml.resumeUpdates : ml.pauseUpdates,
                      onPressed: () => _togglePause(view),
                      icon: Icon(
                        _paused ? LucideIcons.play : LucideIcons.pause,
                        size: 18,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('monitor-close-all-btn'),
                      tooltip: ml.closeAll,
                      onPressed:
                          _closingConnections || snapshot.activeCount == 0
                          ? null
                          : () => _closeConnections(all: true),
                      icon: const Icon(LucideIcons.circleX, size: 18),
                    ),
                  ],
                )
              : null,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              mobile ? 16 : 28,
              16,
              mobile ? 16 : 28,
              28,
            ),
            child: ResponsiveContent(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!connected)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ShadAlert(
                        icon: const Icon(LucideIcons.info, size: 18),
                        description: Text(ml.disconnectedHint),
                      ),
                    ),
                  _buildSummaryHeader(context, snapshot, hasNetBird),
                  const SizedBox(height: 16),
                  _buildTabBar(context),
                  const SizedBox(height: 14),
                  switch (_tab) {
                    _MonitorTab.connections => _buildConnectionsTab(
                      context,
                      snapshot,
                    ),
                    _MonitorTab.rules => _buildRulesTab(context, snapshot),
                    _MonitorTab.overview => _buildOverviewTab(
                      context,
                      snapshot,
                    ),
                  },
                  const SizedBox(height: 12),
                  if (snapshot.domainStrategy.isNotEmpty)
                    Text(
                      'domainStrategy: ${snapshot.domainStrategy}',
                      textAlign: TextAlign.end,
                      style: AppTypography.code.copyWith(
                        color: palette.mutedForeground,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(
    BuildContext context,
    RoutingMonitorSnapshot snapshot,
    bool hasNetBird,
  ) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    return Card(
      key: const ValueKey('monitor-summary-card'),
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
                _StatBadge(
                  label: ml.activeCountBadge(snapshot.activeCount),
                  color: snapshot.activeCount > 0
                      ? palette.runningText
                      : palette.mutedStrong,
                  bg: snapshot.activeCount > 0
                      ? palette.runningSurface
                      : palette.secondary,
                ),
                const SizedBox(width: 8),
                _StatBadge(
                  label: ml.totalCountBadge(snapshot.totalConnections),
                  color: palette.mutedStrong,
                  bg: palette.secondary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            RoutingSplitBar(categories: snapshot.categories, height: 12),
            const SizedBox(height: 12),
            if (snapshot.categories.isEmpty)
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
                    _CategoryTile(
                      item: cat,
                      selected: _selectedCategory == cat.category,
                      onTap: () {
                        setState(() {
                          _selectedCategory = _selectedCategory == cat.category
                              ? null
                              : cat.category;
                          _tab = _MonitorTab.connections;
                        });
                      },
                    ),
                ],
              ),
            const SizedBox(height: 14),
            RoutingSpeedChart(
              samples: _speedHistory,
              showNetBird: hasNetBird,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    Widget tabButton(_MonitorTab tab, IconData icon, String label) {
      final selected = _tab == tab;
      return Expanded(
        child: InkWell(
          key: ValueKey('monitor-tab-${tab.name}'),
          onTap: () => setState(() => _tab = tab),
          borderRadius: BorderRadius.circular(AppRadii.control),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? palette.card : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: selected ? Border.all(color: palette.border) : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? palette.primaryText : palette.mutedStrong,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.control.copyWith(
                      fontSize: 13,
                      color: selected
                          ? palette.primaryText
                          : palette.mutedStrong,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.secondary,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          tabButton(
            _MonitorTab.connections,
            LucideIcons.activity,
            ml.tabConnections,
          ),
          tabButton(_MonitorTab.rules, LucideIcons.listOrdered, ml.tabRules),
          tabButton(_MonitorTab.overview, LucideIcons.route, ml.tabOverview),
        ],
      ),
    );
  }

  Widget _buildConnectionsTab(
    BuildContext context,
    RoutingMonitorSnapshot snapshot,
  ) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final query = _connSearchController.text.trim().toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    final filtered = snapshot.connections.where((c) {
      if (!_showInternalDns &&
          RoutingMonitorSnapshot.isInternalDnsConnection(c)) {
        return false;
      }
      if (_connFilter == _ConnStateFilter.active && !c.active) return false;
      if (_connFilter == _ConnStateFilter.closed && c.active) return false;
      if (_selectedCategory != null &&
          snapshot.categoryForOutbound(c.outboundTag) != _selectedCategory) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = [
          c.host,
          c.destIp,
          '${c.port}',
          c.ruleTag,
          c.outboundTag,
          snapshot.labelForOutbound(c.outboundTag),
          c.protocol,
          c.network,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    switch (_connSort) {
      case _ConnSortOrder.latest:
        filtered.sort((a, b) {
          if (a.active != b.active) return a.active ? -1 : 1;
          return b.id.compareTo(a.id);
        });
      case _ConnSortOrder.traffic:
        filtered.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
      case _ConnSortOrder.duration:
        filtered.sort((a, b) {
          final da = (a.endTimeMs > 0 ? a.endTimeMs : nowMs) - a.startTimeMs;
          final db = (b.endTimeMs > 0 ? b.endTimeMs : nowMs) - b.startTimeMs;
          return db.compareTo(da);
        });
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShadInput(
              key: const ValueKey('monitor-conn-search'),
              controller: _connSearchController,
              placeholder: Text(ml.searchConnectionsHint),
              leading: const Padding(
                padding: EdgeInsetsDirectional.only(end: 6),
                child: Icon(LucideIcons.search, size: 16),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: ml.filterAll,
                  selected: _connFilter == _ConnStateFilter.all,
                  onTap: () =>
                      setState(() => _connFilter = _ConnStateFilter.all),
                ),
                _FilterChip(
                  label: ml.filterActive,
                  selected: _connFilter == _ConnStateFilter.active,
                  onTap: () =>
                      setState(() => _connFilter = _ConnStateFilter.active),
                ),
                _FilterChip(
                  label: ml.filterClosed,
                  selected: _connFilter == _ConnStateFilter.closed,
                  onTap: () =>
                      setState(() => _connFilter = _ConnStateFilter.closed),
                ),
                _FilterChip(
                  label: ml.showDns,
                  selected: _showInternalDns,
                  onTap: () =>
                      setState(() => _showInternalDns = !_showInternalDns),
                ),
                if (_selectedCategory != null)
                  _FilterChip(
                    label:
                        '${ml.categoryLabel(_selectedCategory!)} ×',
                    selected: true,
                    onTap: () => setState(() => _selectedCategory = null),
                  ),
                _FilterChip(
                  label: switch (_connSort) {
                    _ConnSortOrder.latest => ml.sortLatest,
                    _ConnSortOrder.traffic => ml.sortTraffic,
                    _ConnSortOrder.duration => ml.sortDuration,
                  },
                  selected: false,
                  icon: LucideIcons.arrowUpDown,
                  onTap: () {
                    setState(() {
                      _connSort = switch (_connSort) {
                        _ConnSortOrder.latest => _ConnSortOrder.traffic,
                        _ConnSortOrder.traffic => _ConnSortOrder.duration,
                        _ConnSortOrder.duration => _ConnSortOrder.latest,
                      };
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              _EmptyBox(message: ml.emptyConnections)
            else
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: palette.border),
                      _ConnectionRow(
                        conn: filtered[i],
                        category: snapshot.categoryForOutbound(
                          filtered[i].outboundTag,
                        ),
                        outboundLabel: snapshot.labelForOutbound(
                          filtered[i].outboundTag,
                        ),
                        nowMs: nowMs,
                        onTap: () => _showConnectionDetail(
                          context,
                          filtered[i],
                          snapshot,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRulesTab(
    BuildContext context,
    RoutingMonitorSnapshot snapshot,
  ) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final query = _ruleSearchController.text.trim().toLowerCase();

    final filtered = snapshot.rules.where((r) {
      if (!_showInternalDns && r.isInternalDns) return false;
      if (_onlyHitRules && r.hits == 0) return false;
      if (query.isNotEmpty) {
        final chips = r.compiled?.matchChips.join(' ') ?? '';
        final haystack = [
          r.ruleTag,
          ml.ruleDisplayName(r.ruleTag),
          r.outboundTag,
          snapshot.labelForOutbound(r.outboundTag),
          chips,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList(growable: false);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShadInput(
              key: const ValueKey('monitor-rule-search'),
              controller: _ruleSearchController,
              placeholder: Text(ml.searchRulesHint),
              leading: const Padding(
                padding: EdgeInsetsDirectional.only(end: 6),
                child: Icon(LucideIcons.search, size: 16),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: ml.onlyHitRules,
                  selected: _onlyHitRules,
                  onTap: () => setState(() => _onlyHitRules = !_onlyHitRules),
                ),
                _FilterChip(
                  label: ml.showDns,
                  selected: _showInternalDns,
                  onTap: () =>
                      setState(() => _showInternalDns = !_showInternalDns),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              _EmptyBox(message: ml.emptyRules)
            else
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: palette.border),
                      _RuleRow(
                        rule: filtered[i],
                        outboundLabel: snapshot.labelForOutbound(
                          filtered[i].outboundTag,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    RoutingMonitorSnapshot snapshot,
  ) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final visibleOutbounds = snapshot.outbounds
        .where(
          (o) =>
              _showInternalDns || o.category != RoutingOutboundCategory.dns,
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ml.outboundBreakdownTitle,
                  style: AppTypography.panelTitle,
                ),
                const SizedBox(height: 12),
                if (visibleOutbounds.isEmpty)
                  _EmptyBox(message: ml.waitingTelemetry)
                else
                  for (var i = 0; i < visibleOutbounds.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _OutboundBreakdownRow(
                      item: visibleOutbounds[i],
                      totalBytes:
                          snapshot.totalUplink + snapshot.totalDownlink,
                    ),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(ml.topHostsTitle, style: AppTypography.panelTitle),
                const SizedBox(height: 12),
                if (snapshot.topHosts.isEmpty)
                  _EmptyBox(message: ml.noHostsYet)
                else
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < snapshot.topHosts.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: palette.border),
                          _TopHostRow(
                            item: snapshot.topHosts[i],
                            outboundLabel: snapshot.labelForOutbound(
                              snapshot.topHosts[i].lastOutboundTag,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showConnectionDetail(
    BuildContext context,
    XrayMetricsTrackedConnection conn,
    RoutingMonitorSnapshot snapshot,
  ) {
    final ml = RoutingMonitorL10n.of(context);
    final palette = ColorManager.palette(context);
    final category = snapshot.categoryForOutbound(conn.outboundTag);
    final outboundLabel = snapshot.labelForOutbound(conn.outboundTag);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final up = formatTraffic(conn.uplink, connection: true);
    final down = formatTraffic(conn.downlink, connection: true);
    final protoParts = [
      conn.network.toUpperCase(),
      if (conn.protocol.isNotEmpty) conn.protocol,
    ];

    return showAppDialog<void>(
      context,
      (dialogContext) => AppDialog(
        title: conn.displayTarget,
        subtitle: ml.connDetailTitle,
        expandLastAction: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DetailRow(
              label: ml.fieldStatus,
              value: conn.active ? ml.statusActive : ml.statusClosed,
              valueColor: conn.active
                  ? palette.runningText
                  : palette.mutedStrong,
            ),
            _DetailRow(
              label: ml.fieldTarget,
              value: conn.displayTarget,
              monospace: true,
              copyable: true,
            ),
            if (conn.destIp.isNotEmpty)
              _DetailRow(
                label: ml.fieldDestIp,
                value: conn.destIp,
                monospace: true,
                copyable: true,
              ),
            if (conn.source.isNotEmpty)
              _DetailRow(
                label: ml.fieldSource,
                value: conn.source,
                monospace: true,
              ),
            if (conn.inboundTag.isNotEmpty)
              _DetailRow(
                label: ml.fieldInbound,
                value: conn.inboundTag,
                monospace: true,
              ),
            _DetailRow(
              label: ml.fieldProtocol,
              value: protoParts.join(' · '),
            ),
            _DetailRow(
              label: ml.fieldRule,
              value: '${ml.ruleDisplayName(conn.ruleTag)} (${conn.ruleTag})',
              copyable: true,
            ),
            _DetailRow(
              label: ml.fieldOutbound,
              value: outboundLabel == conn.outboundTag
                  ? conn.outboundTag
                  : '$outboundLabel (${conn.outboundTag})',
              valueColor: routingCategoryColor(palette, category),
            ),
            _DetailRow(label: ml.fieldTraffic, value: '↑ $up  ↓ $down'),
            _DetailRow(
              label: ml.fieldDuration,
              value: ml.formatDurationMs(
                conn.startTimeMs,
                conn.endTimeMs,
                nowMs,
              ),
            ),
          ],
        ),
        actions: [
          if (conn.active)
            ConnectDialogButton(
              label: ml.closeConnection,
              onPressed: () {
                Navigator.pop(dialogContext);
                unawaited(_closeConnections(id: conn.id));
              },
            ),
          ConnectDialogButton(
            label: ml.close,
            secondary: true,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Text(label, style: AppTypography.code.copyWith(color: color)),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final RoutingCategorySummary item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final color = routingCategoryColor(palette, item.category);
    final percent = (item.share * 100).round();
    final metric = item.totalSpeed > 0
        ? '${formatTraffic(item.totalSpeed, connection: true)}/s'
        : formatTraffic(item.totalBytes, connection: true);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? palette.selectedSurface : palette.secondary,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: selected ? color : palette.border),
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
              '${ml.categoryLabel(item.category)} $percent%',
              style: AppTypography.code.copyWith(
                color: palette.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              metric,
              textDirection: TextDirection.ltr,
              style: AppTypography.code.copyWith(color: palette.mutedStrong),
            ),
            if (item.activeConnections > 0) ...[
              const SizedBox(width: 4),
              Text(
                '· ${item.activeConnections}',
                style: AppTypography.code.copyWith(color: palette.runningText),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? palette.selectedSurface : palette.secondary,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(
            color: selected
                ? palette.primary.withValues(alpha: .35)
                : palette.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? palette.primaryText : palette.mutedStrong,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: AppTypography.code.copyWith(
                color: selected ? palette.primaryText : palette.foreground,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionRow extends StatelessWidget {
  const _ConnectionRow({
    required this.conn,
    required this.category,
    required this.outboundLabel,
    required this.nowMs,
    required this.onTap,
  });

  final XrayMetricsTrackedConnection conn;
  final RoutingOutboundCategory category;
  final String outboundLabel;
  final int nowMs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final catColor = routingCategoryColor(palette, category);
    final up = formatTraffic(conn.uplink, connection: true);
    final down = formatTraffic(conn.downlink, connection: true);
    final duration = ml.formatDurationMs(
      conn.startTimeMs,
      conn.endTimeMs,
      nowMs,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: conn.active
                        ? palette.runningText
                        : palette.mutedForeground.withValues(alpha: .45),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    conn.displayTarget,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: AppTypography.rowTitle.copyWith(
                      color: palette.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '↑$up ↓$down',
                  textDirection: TextDirection.ltr,
                  style: AppTypography.code.copyWith(
                    color: palette.mutedStrong,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _TinyTag(
                  label: conn.protocol.isNotEmpty
                      ? '${conn.network.toUpperCase()}·${conn.protocol}'
                      : conn.network.toUpperCase(),
                  color: palette.mutedStrong,
                  bg: palette.secondary,
                ),
                _TinyTag(
                  label: ml.ruleDisplayName(conn.ruleTag),
                  color: palette.foreground,
                  bg: palette.secondary,
                ),
                Icon(
                  LucideIcons.arrowRight,
                  size: 12,
                  color: palette.mutedForeground,
                ),
                _TinyTag(
                  label: outboundLabel,
                  color: catColor,
                  bg: catColor.withValues(alpha: .12),
                ),
                Text(
                  duration,
                  textDirection: TextDirection.ltr,
                  style: AppTypography.code.copyWith(
                    color: palette.mutedForeground,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.rule, required this.outboundLabel});

  final RoutingRuleTelemetry rule;
  final String outboundLabel;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final color = routingCategoryColor(palette, rule.category);
    final chips = rule.compiled?.matchChips ?? const <String>[];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (rule.index > 0) ...[
                Text(
                  '#${rule.index}',
                  style: AppTypography.code.copyWith(
                    color: palette.mutedForeground,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  ml.ruleDisplayName(rule.ruleTag),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.rowTitle.copyWith(
                    color: palette.foreground,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _TinyTag(
                label: outboundLabel,
                color: color,
                bg: color.withValues(alpha: .12),
              ),
            ],
          ),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final chip in chips.take(4))
                  _TinyTag(
                    label: chip,
                    color: palette.mutedStrong,
                    bg: palette.secondary,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                ml.hitsLabel(rule.hits),
                style: AppTypography.code.copyWith(
                  color: rule.hits > 0
                      ? palette.foreground
                      : palette.mutedForeground,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatTraffic(rule.totalBytes, connection: true),
                textDirection: TextDirection.ltr,
                style: AppTypography.code.copyWith(color: palette.mutedStrong),
              ),
              const Spacer(),
              if (rule.hits > 0)
                SizedBox(
                  width: 72,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: rule.hitShare.clamp(0.03, 1.0),
                      minHeight: 5,
                      backgroundColor: palette.secondary,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OutboundBreakdownRow extends StatelessWidget {
  const _OutboundBreakdownRow({required this.item, required this.totalBytes});

  final RoutingOutboundSummary item;
  final int totalBytes;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    final color = routingCategoryColor(palette, item.category);
    final ratio = totalBytes > 0
        ? (item.totalBytes / totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final up = formatTraffic(item.uplink, connection: true);
    final down = formatTraffic(item.downlink, connection: true);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.secondary.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.rowTitle,
                ),
              ),
              if (item.protocol.isNotEmpty) ...[
                const SizedBox(width: 6),
                _TinyTag(
                  label: item.protocol,
                  color: palette.mutedStrong,
                  bg: palette.card,
                ),
              ],
              const SizedBox(width: 6),
              _TinyTag(
                label: ml.activeCountBadge(item.activeConnections),
                color: item.activeConnections > 0
                    ? palette.runningText
                    : palette.mutedStrong,
                bg: item.activeConnections > 0
                    ? palette.runningSurface
                    : palette.card,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: palette.card,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '↑$up ↓$down',
                textDirection: TextDirection.ltr,
                style: AppTypography.code.copyWith(color: palette.mutedStrong),
              ),
              const Spacer(),
              if (item.totalSpeed > 0)
                Text(
                  '${formatTraffic(item.totalSpeed, connection: true)}/s',
                  textDirection: TextDirection.ltr,
                  style: AppTypography.code.copyWith(color: color),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopHostRow extends StatelessWidget {
  const _TopHostRow({required this.item, required this.outboundLabel});

  final RoutingHostAggregate item;
  final String outboundLabel;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final color = routingCategoryColor(palette, item.category);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.host,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: AppTypography.supporting.copyWith(
                color: palette.foreground,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _TinyTag(
            label: outboundLabel,
            color: color,
            bg: color.withValues(alpha: .12),
          ),
          const SizedBox(width: 8),
          Text(
            formatTraffic(item.totalBytes, connection: true),
            textDirection: TextDirection.ltr,
            style: AppTypography.code.copyWith(color: palette.mutedStrong),
          ),
        ],
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.small),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.code.copyWith(color: color, fontSize: 11),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: palette.secondary,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTypography.supporting.copyWith(
          color: palette.mutedForeground,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.monospace = false,
    this.copyable = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool monospace;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final ml = RoutingMonitorL10n.of(context);
    final palette = ColorManager.palette(context);
    final baseStyle = monospace ? AppTypography.code : AppTypography.supporting;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: AppTypography.supporting.copyWith(
                color: palette.mutedForeground,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              textDirection: TextDirection.ltr,
              style: baseStyle.copyWith(
                color: valueColor ?? palette.foreground,
              ),
            ),
          ),
          if (copyable)
            IconButton(
              tooltip: ml.copy,
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (context.mounted) {
                  ContextAlert.showToast(context, ml.copied);
                }
              },
              icon: Icon(
                LucideIcons.copy,
                size: 15,
                color: palette.mutedForeground,
              ),
            ),
        ],
      ),
    );
  }
}
