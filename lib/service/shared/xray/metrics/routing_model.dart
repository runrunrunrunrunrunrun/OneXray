class XrayMetricsOutboundTraffic {
  final String tag;
  final int uplink;
  final int downlink;
  final int activeConnections;
  final int totalConnections;
  final int lastActivityMs;

  const XrayMetricsOutboundTraffic({
    this.tag = '',
    this.uplink = 0,
    this.downlink = 0,
    this.activeConnections = 0,
    this.totalConnections = 0,
    this.lastActivityMs = 0,
  });

  int get totalBytes => uplink + downlink;

  factory XrayMetricsOutboundTraffic.fromJson(Map<String, dynamic> json) {
    return XrayMetricsOutboundTraffic(
      tag: json['tag'] as String? ?? '',
      uplink: (json['uplink'] as num?)?.toInt() ?? 0,
      downlink: (json['downlink'] as num?)?.toInt() ?? 0,
      activeConnections: (json['activeConnections'] as num?)?.toInt() ?? 0,
      totalConnections: (json['totalConnections'] as num?)?.toInt() ?? 0,
      lastActivityMs: (json['lastActivityMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (tag.isNotEmpty) 'tag': tag,
    'uplink': uplink,
    'downlink': downlink,
    'activeConnections': activeConnections,
    'totalConnections': totalConnections,
    if (lastActivityMs > 0) 'lastActivityMs': lastActivityMs,
  };
}

class XrayMetricsRuleHit {
  final String ruleTag;
  final String outboundTag;
  final int hits;
  final int activeConnections;
  final int uplink;
  final int downlink;
  final int lastHitMs;

  const XrayMetricsRuleHit({
    this.ruleTag = '',
    this.outboundTag = '',
    this.hits = 0,
    this.activeConnections = 0,
    this.uplink = 0,
    this.downlink = 0,
    this.lastHitMs = 0,
  });

  int get totalBytes => uplink + downlink;

  factory XrayMetricsRuleHit.fromJson(Map<String, dynamic> json) {
    return XrayMetricsRuleHit(
      ruleTag: json['ruleTag'] as String? ?? '',
      outboundTag: json['outboundTag'] as String? ?? '',
      hits: (json['hits'] as num?)?.toInt() ?? 0,
      activeConnections: (json['activeConnections'] as num?)?.toInt() ?? 0,
      uplink: (json['uplink'] as num?)?.toInt() ?? 0,
      downlink: (json['downlink'] as num?)?.toInt() ?? 0,
      lastHitMs: (json['lastHitMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (ruleTag.isNotEmpty) 'ruleTag': ruleTag,
    if (outboundTag.isNotEmpty) 'outboundTag': outboundTag,
    'hits': hits,
    'activeConnections': activeConnections,
    'uplink': uplink,
    'downlink': downlink,
    if (lastHitMs > 0) 'lastHitMs': lastHitMs,
  };
}

class XrayMetricsTrackedConnection {
  final int id;
  final bool active;
  final String network;
  final String host;
  final String destIp;
  final int port;
  final String source;
  final String inboundTag;
  final String protocol;
  final String ruleTag;
  final String outboundTag;
  final int uplink;
  final int downlink;
  final int startTimeMs;
  final int endTimeMs;

  const XrayMetricsTrackedConnection({
    this.id = 0,
    this.active = false,
    this.network = 'tcp',
    this.host = '',
    this.destIp = '',
    this.port = 0,
    this.source = '',
    this.inboundTag = '',
    this.protocol = '',
    this.ruleTag = '',
    this.outboundTag = '',
    this.uplink = 0,
    this.downlink = 0,
    this.startTimeMs = 0,
    this.endTimeMs = 0,
  });

  int get totalBytes => uplink + downlink;

  String get displayTarget {
    final target = host.isNotEmpty ? host : destIp;
    if (target.isEmpty) return port > 0 ? ':$port' : '-';
    if (port <= 0) return target;
    return target.contains(':') ? '[$target]:$port' : '$target:$port';
  }

  factory XrayMetricsTrackedConnection.fromJson(Map<String, dynamic> json) {
    return XrayMetricsTrackedConnection(
      id: (json['id'] as num?)?.toInt() ?? 0,
      active: json['active'] as bool? ?? false,
      network: json['network'] as String? ?? 'tcp',
      host: json['host'] as String? ?? '',
      destIp: json['destIp'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      source: json['source'] as String? ?? '',
      inboundTag: json['inboundTag'] as String? ?? '',
      protocol: json['protocol'] as String? ?? '',
      ruleTag: json['ruleTag'] as String? ?? '',
      outboundTag: json['outboundTag'] as String? ?? '',
      uplink: (json['uplink'] as num?)?.toInt() ?? 0,
      downlink: (json['downlink'] as num?)?.toInt() ?? 0,
      startTimeMs: (json['startTimeMs'] as num?)?.toInt() ?? 0,
      endTimeMs: (json['endTimeMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'active': active,
    if (network.isNotEmpty) 'network': network,
    if (host.isNotEmpty) 'host': host,
    if (destIp.isNotEmpty) 'destIp': destIp,
    'port': port,
    if (source.isNotEmpty) 'source': source,
    if (inboundTag.isNotEmpty) 'inboundTag': inboundTag,
    if (protocol.isNotEmpty) 'protocol': protocol,
    if (ruleTag.isNotEmpty) 'ruleTag': ruleTag,
    if (outboundTag.isNotEmpty) 'outboundTag': outboundTag,
    'uplink': uplink,
    'downlink': downlink,
    if (startTimeMs > 0) 'startTimeMs': startTimeMs,
    if (endTimeMs > 0) 'endTimeMs': endTimeMs,
  };
}

class XrayMetricsRoutingSnapshot {
  final int activeCount;
  final int totalConnections;
  final List<XrayMetricsOutboundTraffic> outbounds;
  final List<XrayMetricsRuleHit> rules;
  final List<XrayMetricsTrackedConnection> connections;

  const XrayMetricsRoutingSnapshot({
    this.activeCount = 0,
    this.totalConnections = 0,
    this.outbounds = const [],
    this.rules = const [],
    this.connections = const [],
  });

  factory XrayMetricsRoutingSnapshot.fromJson(Map<String, dynamic> json) {
    final rawOutbounds = json['outbounds'];
    final rawRules = json['rules'];
    final rawConnections = json['connections'];
    return XrayMetricsRoutingSnapshot(
      activeCount: (json['activeCount'] as num?)?.toInt() ?? 0,
      totalConnections: (json['totalConnections'] as num?)?.toInt() ?? 0,
      outbounds: rawOutbounds is List
          ? [
              for (final item in rawOutbounds)
                if (item is Map<String, dynamic>)
                  XrayMetricsOutboundTraffic.fromJson(item),
            ]
          : const [],
      rules: rawRules is List
          ? [
              for (final item in rawRules)
                if (item is Map<String, dynamic>)
                  XrayMetricsRuleHit.fromJson(item),
            ]
          : const [],
      connections: rawConnections is List
          ? [
              for (final item in rawConnections)
                if (item is Map<String, dynamic>)
                  XrayMetricsTrackedConnection.fromJson(item),
            ]
          : const [],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'activeCount': activeCount,
    'totalConnections': totalConnections,
    if (outbounds.isNotEmpty)
      'outbounds': [for (final item in outbounds) item.toJson()],
    if (rules.isNotEmpty) 'rules': [for (final item in rules) item.toJson()],
    if (connections.isNotEmpty)
      'connections': [for (final item in connections) item.toJson()],
  };
}
