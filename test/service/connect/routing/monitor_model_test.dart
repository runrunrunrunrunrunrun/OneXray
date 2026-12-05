import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/core/pigeon/model.dart';
import 'package:onexray/service/connect/compiler.dart';
import 'package:onexray/service/connect/routing/monitor_model.dart';
import 'package:onexray/service/connect/runtime.dart';
import 'package:onexray/service/connect/settings.dart';
import 'package:onexray/service/connect/traffic.dart';
import 'package:onexray/service/shared/xray/metrics/routing_model.dart';

void main() {
  test('RoutingMonitorSnapshot merges runtime rules and live metrics', () {
    final xrayJson = jsonEncode({
      'outbounds': [
        {'tag': 'proxy', 'protocol': 'vless'},
        {'tag': 'direct', 'protocol': 'freedom'},
        {'tag': 'block', 'protocol': 'blackhole'},
        {'tag': 'app-netbird', 'protocol': 'netbird'},
        {'tag': 'app-dns-out', 'protocol': 'dns'},
      ],
      'routing': {
        'domainStrategy': 'IPIfNonMatch',
        'rules': [
          {
            'ruleTag': 'app-tunnel-dns',
            'inboundTag': ['tunIn'],
            'port': '53',
            'outboundTag': 'app-dns-out',
          },
          {
            'ruleTag': 'app-smart-ads',
            'domain': ['geosite:CATEGORY-ADS-ALL'],
            'outboundTag': 'block',
          },
          {
            'ruleTag': 'app-netbird-routes',
            'attrs': {'netbird': 'routes'},
            'outboundTag': 'app-netbird',
          },
          {
            'ruleTag': 'app-smart-direct-domain',
            'domain': ['geosite:CN'],
            'outboundTag': 'direct',
          },
          {
            'ruleTag': 'app-proxy-catchall',
            'inboundTag': ['tunIn'],
            'balancerTag': 'proxy',
          },
        ],
      },
    });
    final configuration = ConnectionConfiguration();
    final runtime = ConnectionRuntime.create(
      configuration: configuration,
      compiled: CompiledConnection(
        xrayJson: xrayJson,
        entries: [
          ResolvedServer(
            id: 1,
            sourceId: 0,
            outbound: {
              'tag': 'proxy',
              'protocol': 'vless',
              'name': 'Tokyo Node',
            },
          ),
        ],
        finalExit: null,
        netbirdOverlay: ResolvedServer(
          id: 2,
          sourceId: 0,
          outbound: {
            'tag': 'app-netbird',
            'protocol': 'netbird',
            'name': 'Office Mesh',
          },
        ),
        nodeTags: const {},
      ),
      platform: ConnectionPlatform.linux,
      request: StartVpnRequest(
        configuration.policy.toTun(ConnectionPlatform.linux),
        null,
        null,
        xrayJson,
        captureMode: 'tun',
      ),
    );

    final traffic = ConnectionTraffic(
      uplink: 1000,
      downlink: 9000,
      sampledAtMs: 5000,
      routing: const XrayMetricsRoutingSnapshot(
        activeCount: 2,
        totalConnections: 10,
        outbounds: [
          XrayMetricsOutboundTraffic(
            tag: 'proxy',
            uplink: 600,
            downlink: 5400,
            activeConnections: 1,
            totalConnections: 5,
          ),
          XrayMetricsOutboundTraffic(
            tag: 'direct',
            uplink: 200,
            downlink: 1800,
            activeConnections: 0,
            totalConnections: 3,
          ),
          XrayMetricsOutboundTraffic(
            tag: 'app-netbird',
            uplink: 200,
            downlink: 1800,
            activeConnections: 1,
            totalConnections: 1,
          ),
          XrayMetricsOutboundTraffic(
            tag: 'block',
            activeConnections: 0,
            totalConnections: 1,
          ),
          XrayMetricsOutboundTraffic(
            tag: 'app-dns-out',
            uplink: 50,
            downlink: 100,
            activeConnections: 0,
            totalConnections: 4,
          ),
        ],
        rules: [
          XrayMetricsRuleHit(
            ruleTag: 'app-proxy-catchall',
            outboundTag: 'proxy',
            hits: 5,
            activeConnections: 1,
            uplink: 600,
            downlink: 5400,
          ),
          XrayMetricsRuleHit(
            ruleTag: 'app-smart-direct-domain',
            outboundTag: 'direct',
            hits: 3,
            uplink: 200,
            downlink: 1800,
          ),
          XrayMetricsRuleHit(
            ruleTag: 'app-netbird-routes',
            outboundTag: 'app-netbird',
            hits: 1,
            activeConnections: 1,
            uplink: 200,
            downlink: 1800,
          ),
        ],
        connections: [
          XrayMetricsTrackedConnection(
            id: 1,
            active: true,
            network: 'tcp',
            host: 'github.com',
            port: 443,
            ruleTag: 'app-proxy-catchall',
            outboundTag: 'proxy',
            uplink: 600,
            downlink: 5400,
          ),
          XrayMetricsTrackedConnection(
            id: 2,
            active: false,
            network: 'udp',
            host: 'dns.internal',
            port: 53,
            ruleTag: 'app-tunnel-dns',
            outboundTag: 'app-dns-out',
            uplink: 50,
            downlink: 100,
          ),
        ],
      ),
    );

    final snap = RoutingMonitorSnapshot.build(
      runtime: runtime,
      traffic: traffic,
      outboundSpeeds: const {
        'proxy': (uploadSpeed: 100, downloadSpeed: 900),
      },
    );

    expect(snap.domainStrategy, 'IPIfNonMatch');
    expect(snap.activeCount, 2);
    expect(snap.labelForOutbound('proxy'), 'Tokyo Node');
    expect(snap.labelForOutbound('app-netbird'), 'Office Mesh');
    expect(snap.categoryForOutbound('block'), RoutingOutboundCategory.block);
    expect(
      snap.categoryForOutbound('app-dns-out'),
      RoutingOutboundCategory.dns,
    );

    final proxyCat = snap.categories.firstWhere(
      (c) => c.category == RoutingOutboundCategory.proxy,
    );
    expect(proxyCat.share, closeTo(0.6, 0.001));
    expect(proxyCat.downloadSpeed, 900);

    // DNS category is excluded from split bar totals.
    expect(
      snap.categories.any((c) => c.category == RoutingOutboundCategory.dns),
      isFalse,
    );

    // Top hosts excludes internal DNS rules.
    expect(snap.topHosts.length, 1);
    expect(snap.topHosts.single.host, 'github.com');

    // Ordered rules preserve index & internal DNS marker.
    expect(snap.rules.first.isInternalDns, isTrue);
    final proxyRule = snap.rules.firstWhere(
      (r) => r.ruleTag == 'app-proxy-catchall',
    );
    expect(proxyRule.hits, 5);
    expect(proxyRule.index, 5);
  });
}
