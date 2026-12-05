import 'dart:convert';

import 'package:onexray/service/connect/runtime.dart';
import 'package:onexray/service/connect/traffic.dart';
import 'package:onexray/service/shared/xray/metrics/routing_model.dart';

enum RoutingOutboundCategory { proxy, direct, netbird, block, dns, other }

class CompiledRoutingRuleInfo {
  final int index;
  final String ruleTag;
  final String targetTag;
  final bool isBalancer;
  final List<String> domains;
  final List<String> ips;
  final String port;
  final List<String> inboundTags;
  final List<String> protocols;
  final List<String> networks;
  final Map<String, String> attrs;
  final bool isInternalDns;

  const CompiledRoutingRuleInfo({
    required this.index,
    required this.ruleTag,
    required this.targetTag,
    this.isBalancer = false,
    this.domains = const [],
    this.ips = const [],
    this.port = '',
    this.inboundTags = const [],
    this.protocols = const [],
    this.networks = const [],
    this.attrs = const {},
    this.isInternalDns = false,
  });

  List<String> get matchChips {
    final chips = <String>[];
    if (attrs.containsKey('netbird')) {
      final mode = attrs['netbird'];
      chips.add(mode == 'exit' ? 'NetBird Exit' : 'NetBird Routes');
    }
    if (domains.isNotEmpty) {
      if (domains.length <= 2) {
        chips.addAll(domains);
      } else {
        chips.add('${domains.first} (+${domains.length - 1})');
      }
    }
    if (ips.isNotEmpty) {
      if (ips.length <= 2) {
        chips.addAll(ips);
      } else {
        chips.add('${ips.first} (+${ips.length - 1})');
      }
    }
    if (port.isNotEmpty) chips.add('port:$port');
    if (protocols.isNotEmpty) chips.add('proto:${protocols.join(',')}');
    if (networks.isNotEmpty) chips.add('net:${networks.join(',')}');
    if (inboundTags.isNotEmpty) chips.add('in:${inboundTags.join(',')}');
    if (chips.isEmpty) chips.add('*');
    return chips;
  }
}

class RoutingOutboundSummary {
  final String tag;
  final String displayName;
  final String protocol;
  final RoutingOutboundCategory category;
  final int uplink;
  final int downlink;
  final int uploadSpeed;
  final int downloadSpeed;
  final int activeConnections;
  final int totalConnections;
  final int lastActivityMs;

  const RoutingOutboundSummary({
    required this.tag,
    required this.displayName,
    this.protocol = '',
    required this.category,
    this.uplink = 0,
    this.downlink = 0,
    this.uploadSpeed = 0,
    this.downloadSpeed = 0,
    this.activeConnections = 0,
    this.totalConnections = 0,
    this.lastActivityMs = 0,
  });

  int get totalBytes => uplink + downlink;
  int get totalSpeed => uploadSpeed + downloadSpeed;
}

class RoutingCategorySummary {
  final RoutingOutboundCategory category;
  final int uplink;
  final int downlink;
  final int uploadSpeed;
  final int downloadSpeed;
  final int activeConnections;
  final int totalConnections;
  final double share;

  const RoutingCategorySummary({
    required this.category,
    this.uplink = 0,
    this.downlink = 0,
    this.uploadSpeed = 0,
    this.downloadSpeed = 0,
    this.activeConnections = 0,
    this.totalConnections = 0,
    this.share = 0,
  });

  int get totalBytes => uplink + downlink;
  int get totalSpeed => uploadSpeed + downloadSpeed;
}

class RoutingRuleTelemetry {
  final int index;
  final String ruleTag;
  final String outboundTag;
  final RoutingOutboundCategory category;
  final CompiledRoutingRuleInfo? compiled;
  final int hits;
  final int activeConnections;
  final int uplink;
  final int downlink;
  final int lastHitMs;
  final double hitShare;
  final bool isInternalDns;

  const RoutingRuleTelemetry({
    required this.index,
    required this.ruleTag,
    required this.outboundTag,
    required this.category,
    this.compiled,
    this.hits = 0,
    this.activeConnections = 0,
    this.uplink = 0,
    this.downlink = 0,
    this.lastHitMs = 0,
    this.hitShare = 0,
    this.isInternalDns = false,
  });

  int get totalBytes => uplink + downlink;
}

class RoutingHostAggregate {
  final String host;
  final int uplink;
  final int downlink;
  final int connectionCount;
  final int activeCount;
  final String lastOutboundTag;
  final RoutingOutboundCategory category;
  final String lastRuleTag;

  const RoutingHostAggregate({
    required this.host,
    this.uplink = 0,
    this.downlink = 0,
    this.connectionCount = 0,
    this.activeCount = 0,
    this.lastOutboundTag = '',
    this.category = RoutingOutboundCategory.other,
    this.lastRuleTag = '',
  });

  int get totalBytes => uplink + downlink;
}

class RoutingMonitorSnapshot {
  final String domainStrategy;
  final int activeCount;
  final int totalConnections;
  final int totalUplink;
  final int totalDownlink;
  final int totalUploadSpeed;
  final int totalDownloadSpeed;
  final List<RoutingCategorySummary> categories;
  final List<RoutingOutboundSummary> outbounds;
  final List<RoutingRuleTelemetry> rules;
  final List<XrayMetricsTrackedConnection> connections;
  final List<RoutingHostAggregate> topHosts;
  final Map<String, RoutingOutboundCategory> categoryByOutbound;
  final Map<String, String> labelByOutbound;

  const RoutingMonitorSnapshot({
    this.domainStrategy = '',
    this.activeCount = 0,
    this.totalConnections = 0,
    this.totalUplink = 0,
    this.totalDownlink = 0,
    this.totalUploadSpeed = 0,
    this.totalDownloadSpeed = 0,
    this.categories = const [],
    this.outbounds = const [],
    this.rules = const [],
    this.connections = const [],
    this.topHosts = const [],
    this.categoryByOutbound = const {},
    this.labelByOutbound = const {},
  });

  RoutingOutboundCategory categoryForOutbound(String tag) {
    return categoryByOutbound[tag] ?? inferCategory(tag);
  }

  String labelForOutbound(String tag) {
    if (tag.isEmpty) return '-';
    return labelByOutbound[tag] ?? tag;
  }

  static _ParsedRuntimeRoutingConfig? _cachedConfig;

  static _ParsedRuntimeRoutingConfig _configFor(ConnectionRuntime? runtime) {
    if (runtime == null) return const _ParsedRuntimeRoutingConfig();
    final cached = _cachedConfig;
    if (cached != null && cached.identity == runtime.identity) {
      return cached;
    }
    final parsed = _parseRuntimeConfig(runtime);
    _cachedConfig = parsed;
    return parsed;
  }

  static RoutingMonitorSnapshot build({
    ConnectionRuntime? runtime,
    ConnectionTraffic? traffic,
    Map<String, ({int uploadSpeed, int downloadSpeed})> outboundSpeeds =
        const {},
  }) {
    final config = _configFor(runtime);
    final raw = traffic?.routing ?? const XrayMetricsRoutingSnapshot();
    final statsByTag = {for (final item in raw.outbounds) item.tag: item};
    final allTags = <String>{...config.outboundOrder, ...statsByTag.keys};

    final categoryByOutbound = <String, RoutingOutboundCategory>{};
    final labelByOutbound = <String, String>{...config.outboundLabels};
    final outbounds = <RoutingOutboundSummary>[];

    for (final tag in allTags) {
      final protocol = config.outboundProtocols[tag] ?? '';
      final category = inferCategory(tag, protocol: protocol);
      categoryByOutbound[tag] = category;
      final stat = statsByTag[tag];
      final speed = outboundSpeeds[tag];
      outbounds.add(
        RoutingOutboundSummary(
          tag: tag,
          displayName: labelByOutbound[tag] ?? tag,
          protocol: protocol,
          category: category,
          uplink: stat?.uplink ?? 0,
          downlink: stat?.downlink ?? 0,
          uploadSpeed: speed?.uploadSpeed ?? 0,
          downloadSpeed: speed?.downloadSpeed ?? 0,
          activeConnections: stat?.activeConnections ?? 0,
          totalConnections: stat?.totalConnections ?? 0,
          lastActivityMs: stat?.lastActivityMs ?? 0,
        ),
      );
    }

    outbounds.sort((a, b) {
      final byActive = b.activeConnections.compareTo(a.activeConnections);
      if (byActive != 0) return byActive;
      final byBytes = b.totalBytes.compareTo(a.totalBytes);
      if (byBytes != 0) return byBytes;
      final byConn = b.totalConnections.compareTo(a.totalConnections);
      if (byConn != 0) return byConn;
      return a.tag.compareTo(b.tag);
    });

    final catAgg = <RoutingOutboundCategory, _CategoryAccumulator>{};
    var splitBytesTotal = 0;
    var splitConnTotal = 0;
    var totalUplink = 0;
    var totalDownlink = 0;
    var totalUploadSpeed = 0;
    var totalDownloadSpeed = 0;

    for (final ob in outbounds) {
      totalUplink += ob.uplink;
      totalDownlink += ob.downlink;
      totalUploadSpeed += ob.uploadSpeed;
      totalDownloadSpeed += ob.downloadSpeed;
      if (ob.category == RoutingOutboundCategory.dns) continue;
      final bucket = catAgg.putIfAbsent(ob.category, _CategoryAccumulator.new);
      bucket.uplink += ob.uplink;
      bucket.downlink += ob.downlink;
      bucket.uploadSpeed += ob.uploadSpeed;
      bucket.downloadSpeed += ob.downloadSpeed;
      bucket.activeConnections += ob.activeConnections;
      bucket.totalConnections += ob.totalConnections;
      splitBytesTotal += ob.totalBytes;
      splitConnTotal += ob.totalConnections;
    }

    const displayOrder = [
      RoutingOutboundCategory.proxy,
      RoutingOutboundCategory.netbird,
      RoutingOutboundCategory.direct,
      RoutingOutboundCategory.block,
      RoutingOutboundCategory.other,
    ];
    final categories = <RoutingCategorySummary>[];
    for (final cat in displayOrder) {
      final bucket = catAgg[cat];
      if (bucket == null) continue;
      if (bucket.totalConnections == 0 &&
          bucket.totalBytes == 0 &&
          cat == RoutingOutboundCategory.other) {
        continue;
      }
      final double share;
      if (splitBytesTotal > 0) {
        share = bucket.totalBytes / splitBytesTotal;
      } else if (splitConnTotal > 0) {
        share = bucket.totalConnections / splitConnTotal;
      } else {
        share = 0;
      }
      categories.add(
        RoutingCategorySummary(
          category: cat,
          uplink: bucket.uplink,
          downlink: bucket.downlink,
          uploadSpeed: bucket.uploadSpeed,
          downloadSpeed: bucket.downloadSpeed,
          activeConnections: bucket.activeConnections,
          totalConnections: bucket.totalConnections,
          share: share,
        ),
      );
    }

    // Aggregate rule hits by ruleTag, keeping ordered compiled rules first.
    final hitsByRuleTag = <String, _RuleHitAccumulator>{};
    var totalRuleHits = 0;
    for (final hit in raw.rules) {
      totalRuleHits += hit.hits;
      final acc = hitsByRuleTag.putIfAbsent(
        hit.ruleTag,
        () => _RuleHitAccumulator(outboundTag: hit.outboundTag),
      );
      acc.hits += hit.hits;
      acc.active += hit.activeConnections;
      acc.uplink += hit.uplink;
      acc.downlink += hit.downlink;
      if (hit.lastHitMs > acc.lastHitMs) {
        acc.lastHitMs = hit.lastHitMs;
        if (hit.outboundTag.isNotEmpty) acc.outboundTag = hit.outboundTag;
      }
    }

    final rules = <RoutingRuleTelemetry>[];
    final seenRuleTags = <String>{};
    for (final compiled in config.rules) {
      final acc = hitsByRuleTag[compiled.ruleTag];
      if (compiled.ruleTag.isNotEmpty) seenRuleTags.add(compiled.ruleTag);
      final outboundTag = acc != null && acc.outboundTag.isNotEmpty
          ? acc.outboundTag
          : compiled.targetTag;
      final hits = acc?.hits ?? 0;
      rules.add(
        RoutingRuleTelemetry(
          index: compiled.index,
          ruleTag: compiled.ruleTag,
          outboundTag: outboundTag,
          category:
              categoryByOutbound[outboundTag] ?? inferCategory(outboundTag),
          compiled: compiled,
          hits: hits,
          activeConnections: acc?.active ?? 0,
          uplink: acc?.uplink ?? 0,
          downlink: acc?.downlink ?? 0,
          lastHitMs: acc?.lastHitMs ?? 0,
          hitShare: totalRuleHits > 0 ? hits / totalRuleHits : 0,
          isInternalDns: compiled.isInternalDns,
        ),
      );
    }

    // Append dynamic/untagged fallback hits (e.g. "(default)", "(forced)").
    final dynamicHits = raw.rules
        .where((hit) => !seenRuleTags.contains(hit.ruleTag))
        .toList(growable: false);
    for (final hit in dynamicHits) {
      if (!seenRuleTags.add(hit.ruleTag)) continue;
      final acc = hitsByRuleTag[hit.ruleTag];
      if (acc == null) continue;
      final outboundTag = acc.outboundTag;
      rules.add(
        RoutingRuleTelemetry(
          index: 0,
          ruleTag: hit.ruleTag,
          outboundTag: outboundTag,
          category:
              categoryByOutbound[outboundTag] ?? inferCategory(outboundTag),
          hits: acc.hits,
          activeConnections: acc.active,
          uplink: acc.uplink,
          downlink: acc.downlink,
          lastHitMs: acc.lastHitMs,
          hitShare: totalRuleHits > 0 ? acc.hits / totalRuleHits : 0,
          isInternalDns: _isInternalDnsTag(hit.ruleTag, outboundTag),
        ),
      );
    }

    // Aggregate top hosts (excluding internal DNS rules).
    final hostAgg = <String, _HostAccumulator>{};
    for (final conn in raw.connections) {
      if (_isInternalDnsTag(conn.ruleTag, conn.outboundTag)) continue;
      final key = conn.host.isNotEmpty ? conn.host : conn.destIp;
      if (key.isEmpty) continue;
      final acc = hostAgg.putIfAbsent(
        key,
        () => _HostAccumulator(
          host: key,
          lastOutboundTag: conn.outboundTag,
          lastRuleTag: conn.ruleTag,
        ),
      );
      acc.uplink += conn.uplink;
      acc.downlink += conn.downlink;
      acc.count++;
      if (conn.active) acc.active++;
    }
    final topHosts =
        [
          for (final item in hostAgg.values)
            RoutingHostAggregate(
              host: item.host,
              uplink: item.uplink,
              downlink: item.downlink,
              connectionCount: item.count,
              activeCount: item.active,
              lastOutboundTag: item.lastOutboundTag,
              category:
                  categoryByOutbound[item.lastOutboundTag] ??
                  inferCategory(item.lastOutboundTag),
              lastRuleTag: item.lastRuleTag,
            ),
        ]..sort((a, b) {
          final byBytes = b.totalBytes.compareTo(a.totalBytes);
          if (byBytes != 0) return byBytes;
          final byCount = b.connectionCount.compareTo(a.connectionCount);
          if (byCount != 0) return byCount;
          return a.host.compareTo(b.host);
        });

    return RoutingMonitorSnapshot(
      domainStrategy: config.domainStrategy,
      activeCount: raw.activeCount,
      totalConnections: raw.totalConnections,
      totalUplink: totalUplink,
      totalDownlink: totalDownlink,
      totalUploadSpeed: totalUploadSpeed,
      totalDownloadSpeed: totalDownloadSpeed,
      categories: List.unmodifiable(categories),
      outbounds: List.unmodifiable(outbounds),
      rules: List.unmodifiable(rules),
      connections: raw.connections,
      topHosts: List.unmodifiable(topHosts.take(12)),
      categoryByOutbound: Map.unmodifiable(categoryByOutbound),
      labelByOutbound: Map.unmodifiable(labelByOutbound),
    );
  }

  static RoutingOutboundCategory inferCategory(
    String tag, {
    String protocol = '',
  }) {
    final lowerTag = tag.toLowerCase();
    final lowerProto = protocol.toLowerCase();
    if (lowerTag == 'direct' || lowerProto == 'freedom') {
      return RoutingOutboundCategory.direct;
    }
    if (lowerTag == 'block' || lowerProto == 'blackhole') {
      return RoutingOutboundCategory.block;
    }
    if (lowerProto == 'dns' ||
        lowerTag == 'app-dns-out' ||
        lowerTag == 'dns-out') {
      return RoutingOutboundCategory.dns;
    }
    if (lowerProto == 'netbird' || lowerTag.contains('netbird')) {
      return RoutingOutboundCategory.netbird;
    }
    if (lowerTag == 'proxy' ||
        lowerTag.startsWith('app-entry-') ||
        lowerTag.startsWith('app-exit-') ||
        const {
          'vless',
          'vmess',
          'trojan',
          'shadowsocks',
          'wireguard',
          'socks',
          'http',
          'hysteria',
        }.contains(lowerProto)) {
      return RoutingOutboundCategory.proxy;
    }
    return RoutingOutboundCategory.other;
  }

  static bool isInternalDnsConnection(XrayMetricsTrackedConnection conn) {
    return _isInternalDnsTag(conn.ruleTag, conn.outboundTag);
  }

  static bool _isInternalDnsTag(String ruleTag, String outboundTag) {
    if (outboundTag == 'app-dns-out' || outboundTag == 'dns-out') return true;
    return ruleTag.startsWith('app-tunnel-dns') ||
        ruleTag.startsWith('app-tunnel-dot') ||
        ruleTag.startsWith('app-direct-dns') ||
        ruleTag == 'app-default' ||
        ruleTag.startsWith('app-netbird-dns') ||
        ruleTag.startsWith('app-netbird-dot') ||
        ruleTag.startsWith('app-dns') ||
        ruleTag.startsWith('app-managed-dialing-dns');
  }

  static _ParsedRuntimeRoutingConfig _parseRuntimeConfig(
    ConnectionRuntime runtime,
  ) {
    try {
      final decoded = jsonDecode(runtime.xrayJson);
      if (decoded is! Map<String, dynamic>) {
        return _ParsedRuntimeRoutingConfig(identity: runtime.identity);
      }
      final outboundProtocols = <String, String>{};
      final outboundLabels = <String, String>{};
      final outboundOrder = <String>[];

      // Build human-friendly names from runtime metadata.
      final hasFinalExit = runtime.finalExit != null;
      for (var i = 0; i < runtime.entries.length; i++) {
        final name = runtime.entries[i].name;
        final entryTag = 'app-entry-$i';
        outboundLabels[entryTag] = name;
        if (hasFinalExit) {
          outboundLabels['app-exit-$i'] = '$name -> ${runtime.finalExit!.name}';
        }
      }
      if (runtime.entries.length == 1 && !hasFinalExit) {
        outboundLabels['proxy'] = runtime.entries.first.name;
      } else if (hasFinalExit && runtime.entries.length == 1) {
        outboundLabels['proxy'] =
            '${runtime.entries.first.name} -> ${runtime.finalExit!.name}';
      }
      if (runtime.netbirdOverlay != null) {
        outboundLabels['app-netbird'] = runtime.netbirdOverlay!.name;
      }

      final rawOutbounds = decoded['outbounds'];
      if (rawOutbounds is List) {
        for (final item in rawOutbounds) {
          if (item is! Map<String, dynamic>) continue;
          final tag = item['tag'] as String? ?? '';
          if (tag.isEmpty) continue;
          final protocol = item['protocol'] as String? ?? '';
          outboundOrder.add(tag);
          if (protocol.isNotEmpty) {
            outboundProtocols[tag] = protocol;
          }
        }
      }

      final routing = decoded['routing'];
      var domainStrategy = '';
      final rules = <CompiledRoutingRuleInfo>[];
      if (routing is Map<String, dynamic>) {
        domainStrategy = routing['domainStrategy'] as String? ?? '';
        final rawRules = routing['rules'];
        if (rawRules is List) {
          for (var i = 0; i < rawRules.length; i++) {
            final item = rawRules[i];
            if (item is! Map<String, dynamic>) continue;
            final outboundTag = item['outboundTag'] as String? ?? '';
            final balancerTag = item['balancerTag'] as String? ?? '';
            final targetTag = outboundTag.isNotEmpty
                ? outboundTag
                : balancerTag;
            final ruleTag = item['ruleTag'] as String? ?? '';
            final domains = _stringList(item['domain']);
            final ips = _stringList(item['ip']);
            final port = item['port']?.toString() ?? '';
            final inboundTags = _stringList(item['inboundTag']);
            final protocols = _stringList(item['protocol']);
            final networks = _stringList(item['network']);
            final attrs = <String, String>{};
            final rawAttrs = item['attrs'];
            if (rawAttrs is Map) {
              for (final entry in rawAttrs.entries) {
                if (entry.key is String && entry.value != null) {
                  attrs[entry.key as String] = entry.value.toString();
                }
              }
            }
            final isInternalDns =
                _isInternalDnsTag(ruleTag, targetTag) ||
                _isDnsOnlyInboundList(inboundTags);
            rules.add(
              CompiledRoutingRuleInfo(
                index: i + 1,
                ruleTag: ruleTag.isNotEmpty ? ruleTag : 'rule-${i + 1}',
                targetTag: targetTag,
                isBalancer: outboundTag.isEmpty && balancerTag.isNotEmpty,
                domains: domains,
                ips: ips,
                port: port,
                inboundTags: inboundTags,
                protocols: protocols,
                networks: networks,
                attrs: attrs,
                isInternalDns: isInternalDns,
              ),
            );
          }
        }
      }

      return _ParsedRuntimeRoutingConfig(
        identity: runtime.identity,
        domainStrategy: domainStrategy,
        outboundProtocols: Map.unmodifiable(outboundProtocols),
        outboundLabels: Map.unmodifiable(outboundLabels),
        outboundOrder: List.unmodifiable(outboundOrder),
        rules: List.unmodifiable(rules),
      );
    } on FormatException {
      return _ParsedRuntimeRoutingConfig(identity: runtime.identity);
    }
  }

  static bool _isDnsOnlyInboundList(List<String> inbounds) {
    if (inbounds.isEmpty) return false;
    return inbounds.every(
      (tag) =>
          tag == 'app-dns-proxy' ||
          tag == 'app-dns-direct' ||
          tag == 'app-dns-forward' ||
          tag == 'app-managed-dialing-dns',
    );
  }

  static List<String> _stringList(Object? value) {
    if (value is List) {
      return value
          .map((e) => e?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    if (value is String && value.isNotEmpty) {
      return value
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }
}

class _ParsedRuntimeRoutingConfig {
  final Object? identity;
  final String domainStrategy;
  final Map<String, String> outboundProtocols;
  final Map<String, String> outboundLabels;
  final List<String> outboundOrder;
  final List<CompiledRoutingRuleInfo> rules;

  const _ParsedRuntimeRoutingConfig({
    this.identity,
    this.domainStrategy = '',
    this.outboundProtocols = const {},
    this.outboundLabels = const {},
    this.outboundOrder = const [],
    this.rules = const [],
  });
}

class _CategoryAccumulator {
  int uplink = 0;
  int downlink = 0;
  int uploadSpeed = 0;
  int downloadSpeed = 0;
  int activeConnections = 0;
  int totalConnections = 0;

  int get totalBytes => uplink + downlink;
}

class _RuleHitAccumulator {
  String outboundTag;
  int hits = 0;
  int active = 0;
  int uplink = 0;
  int downlink = 0;
  int lastHitMs = 0;

  _RuleHitAccumulator({required this.outboundTag});
}

class _HostAccumulator {
  final String host;
  final String lastOutboundTag;
  final String lastRuleTag;
  int uplink = 0;
  int downlink = 0;
  int count = 0;
  int active = 0;

  _HostAccumulator({
    required this.host,
    required this.lastOutboundTag,
    required this.lastRuleTag,
  });
}
