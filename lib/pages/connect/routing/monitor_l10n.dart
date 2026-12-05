import 'package:material_ui/material_ui.dart';
import 'package:onexray/service/connect/routing/monitor_model.dart';

class RoutingMonitorL10n {
  final bool zh;

  const RoutingMonitorL10n._(this.zh);

  factory RoutingMonitorL10n.of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode.toLowerCase();
    return RoutingMonitorL10n._(code.startsWith('zh'));
  }

  String get cardTitle => zh ? '实时分流状态' : 'Live Traffic Split';
  String get dashboardTitle => zh ? '分流可视化监控' : 'Routing Monitor';
  String get openDashboard => zh ? '分流监控' : 'Monitor';
  String get openDetails => zh ? '详情' : 'Details';

  String get previewTitle => zh ? '分流路径预览' : 'Routing Pipeline';
  String previewSubtitle(String modeLabel) => zh
      ? '连接后将按「$modeLabel」实时统计每条连接与规则命中'
      : 'Live split metrics and connections appear here under $modeLabel';
  String get inboundNode => zh ? '入站流量' : 'Inbound';
  String get strategyNode => zh ? '规则匹配' : 'Rules';
  String get outboundNode => zh ? '多出口分流' : 'Outbounds';

  String activeCountBadge(int count) =>
      zh ? '$count 活跃连接' : '$count active';
  String totalCountBadge(int count) =>
      zh ? '累计 $count' : '$count total';

  String get waitingTelemetry => zh
      ? '等待首批连接通过以统计分流...'
      : 'Waiting for traffic to sample live routing...';
  String get topRulesTitle => zh ? '高频命中规则' : 'Top Matched Rules';

  String get catProxy => zh ? '代理' : 'Proxy';
  String get catDirect => zh ? '直连' : 'Direct';
  String get catNetBird => 'NetBird';
  String get catBlock => zh ? '拦截' : 'Blocked';
  String get catDns => 'DNS';
  String get catOther => zh ? '其他' : 'Other';

  String categoryLabel(RoutingOutboundCategory category) => switch (category) {
    RoutingOutboundCategory.proxy => catProxy,
    RoutingOutboundCategory.direct => catDirect,
    RoutingOutboundCategory.netbird => catNetBird,
    RoutingOutboundCategory.block => catBlock,
    RoutingOutboundCategory.dns => catDns,
    RoutingOutboundCategory.other => catOther,
  };

  String ruleDisplayName(String ruleTag) {
    if (ruleTag == 'app-smart-ads') return zh ? '广告拦截规则' : 'Ad Blocking';
    if (ruleTag == 'app-smart-github') return zh ? 'GitHub 代理' : 'GitHub Proxy';
    if (ruleTag == 'app-smart-google-play') {
      return zh ? 'Google Play 代理' : 'Google Play Proxy';
    }
    if (ruleTag == 'app-smart-direct-domain') {
      return zh ? '直连域名规则' : 'Direct Domains';
    }
    if (ruleTag == 'app-smart-direct-ip') {
      return zh ? '直连 IP 规则' : 'Direct IPs';
    }
    if (ruleTag == 'app-netbird-routes' ||
        ruleTag.startsWith('app-netbird-routes-')) {
      return zh ? 'NetBird 内网路由' : 'NetBird Routes';
    }
    if (ruleTag == 'app-netbird-exit') {
      return zh ? 'NetBird 出口节点' : 'NetBird Exit Node';
    }
    if (ruleTag == 'app-netbird-direct-fallback') {
      return zh ? 'NetBird 直连回退' : 'NetBird Direct Fallback';
    }
    if (ruleTag == 'app-proxy-catchall') {
      return zh ? '默认代理兜底' : 'Default Proxy Catch-all';
    }
    if (ruleTag.startsWith('app-apns-proxy')) {
      return zh ? 'Apple 推送代理' : 'Apple Push Proxy';
    }
    if (ruleTag == 'app-tunnel-dns') return zh ? '隧道 DNS' : 'Tunnel DNS';
    if (ruleTag == 'app-tunnel-dot' || ruleTag == 'app-netbird-dot-exit') {
      return 'DNS-over-TLS';
    }
    if (ruleTag == 'app-direct-dns') return zh ? '直连 DNS' : 'Direct DNS';
    if (ruleTag == 'app-default' || ruleTag == 'app-netbird-dns-exit') {
      return zh ? '代理 DNS' : 'Proxy DNS';
    }
    if (ruleTag == '(default)') return zh ? '默认出口（未命中规则）' : 'Default Outbound';
    if (ruleTag == '(forced)') return zh ? '平台强制路由' : 'Forced Route';
    if (ruleTag == '(rule)') return zh ? '未命名规则' : 'Unnamed Rule';
    return ruleTag;
  }

  String get tabConnections => zh ? '连接' : 'Connections';
  String get tabRules => zh ? '规则' : 'Rules';
  String get tabOverview => zh ? '概览' : 'Overview';

  String get speedHistoryTitle => zh ? '实时速率趋势 (30s)' : 'Speed Trend (30s)';
  String get searchConnectionsHint =>
      zh ? '搜索域名 / IP / 规则 / 出口...' : 'Search host, IP, rule, outbound...';
  String get searchRulesHint =>
      zh ? '搜索规则名称 / 匹配条件 / 出口...' : 'Search rule tag, matcher, outbound...';

  String get filterActive => zh ? '活跃' : 'Active';
  String get filterClosed => zh ? '已关闭' : 'Closed';
  String get filterAll => zh ? '全部' : 'All';
  String get allOutbounds => zh ? '全部出口' : 'All Outbounds';
  String get showDns => zh ? '显示 DNS' : 'Show DNS';
  String get onlyHitRules => zh ? '仅看已命中' : 'Matched Only';
  String get pauseUpdates => zh ? '暂停刷新' : 'Pause';
  String get resumeUpdates => zh ? '恢复刷新' : 'Resume';
  String get closeAll => zh ? '断开全部' : 'Close All';
  String closedToast(int count) =>
      zh ? '已断开 $count 条连接' : 'Closed $count connection(s)';
  String get closeConnection => zh ? '断开连接' : 'Close Connection';

  String get sortLatest => zh ? '最新' : 'Latest';
  String get sortTraffic => zh ? '流量' : 'Traffic';
  String get sortDuration => zh ? '时长' : 'Duration';

  String get emptyConnections =>
      zh ? '当前筛选条件下暂无连接记录' : 'No connections match the current filter';
  String get emptyRules =>
      zh ? '暂无可显示的路由规则' : 'No routing rules match the current filter';
  String get disconnectedHint => zh
      ? '当前未连接，连接 VPN 后将实时展示分流状态'
      : 'Disconnected. Connect to view live routing.';

  String get connDetailTitle => zh ? '连接详情' : 'Connection Details';
  String get fieldTarget => zh ? '目标地址' : 'Target';
  String get fieldDestIp => zh ? '目标 IP' : 'Dest IP';
  String get fieldSource => zh ? '来源地址' : 'Source';
  String get fieldInbound => zh ? '入站入口' : 'Inbound';
  String get fieldRule => zh ? '命中规则' : 'Matched Rule';
  String get fieldOutbound => zh ? '分流出口' : 'Outbound';
  String get fieldProtocol => zh ? '协议 / 传输' : 'Protocol';
  String get fieldTraffic => zh ? '上传 / 下载' : 'Up / Down';
  String get fieldDuration => zh ? '持续时长' : 'Duration';
  String get fieldStatus => zh ? '状态' : 'Status';
  String get statusActive => zh ? '传输中' : 'Active';
  String get statusClosed => zh ? '已结束' : 'Closed';
  String get copy => zh ? '复制' : 'Copy';
  String get copied => zh ? '已复制' : 'Copied';
  String get close => zh ? '关闭' : 'Close';

  String get pipelineSectionTitle => zh ? '分流链路概览' : 'Traffic Pipeline';
  String get outboundBreakdownTitle =>
      zh ? '出口分流统计' : 'Outbound Traffic Breakdown';
  String get topHostsTitle => zh ? '热门访问目标' : 'Top Destinations';
  String get noHostsYet => zh ? '暂无目标统计数据' : 'No destination data yet';
  String hitsLabel(int count) => zh ? '$count 次命中' : '$count hits';

  String formatDurationMs(int startMs, int endMs, int nowMs) {
    if (startMs <= 0) return '-';
    final end = endMs > 0 ? endMs : nowMs;
    final secs = ((end - startMs) / 1000).floor();
    if (secs < 0) return '0s';
    if (secs < 60) return '${secs}s';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    if (mins < 60) return '${mins}m ${rem}s';
    final hrs = mins ~/ 60;
    return '${hrs}h ${mins % 60}m';
  }
}
