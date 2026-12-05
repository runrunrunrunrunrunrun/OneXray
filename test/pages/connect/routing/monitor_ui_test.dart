import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onexray/core/db/database/database.dart';
import 'package:onexray/core/pigeon/model.dart';
import 'package:onexray/l10n/localizations/app_localizations.dart';
import 'package:onexray/pages/connect/routing/monitor_page.dart';
import 'package:onexray/pages/connect/routing/split_card.dart';
import 'package:onexray/pages/theme/theme.dart';
import 'package:onexray/service/connect/compiler.dart';
import 'package:onexray/service/connect/coordinator.dart';
import 'package:onexray/service/connect/runtime.dart';
import 'package:onexray/service/connect/settings.dart';
import 'package:onexray/service/connect/traffic.dart';
import 'package:onexray/service/settings/language/locale.dart';
import 'package:onexray/service/shared/xray/metrics/routing_model.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  Widget app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalePolicy.localizationsDelegates,
    builder: (context, child) => LayoutBuilder(
      builder: (context, constraints) => MediaQuery(
        data: MediaQuery.of(context).copyWith(size: constraints.biggest),
        child: ShadTheme(
          data: AppTheme.shad(Brightness.light),
          child: ShadToaster(child: child!),
        ),
      ),
    ),
    home: Scaffold(body: child),
  );

  testWidgets('RoutingSplitCard is hidden when disconnected', (tester) async {
    await tester.pumpWidget(
      app(const RoutingSplitCard(view: ConnectionView())),
    );
    expect(find.byKey(const ValueKey('runtime-routing-split')), findsNothing);
  });

  testWidgets('RoutingSplitCard shows split bar and categories when live', (
    tester,
  ) async {
    var tappedMonitor = false;
    final view = ConnectionView(
      phase: ConnectionPhase.connected,
      runtime: _runtime(),
      metricsAvailable: true,
      outboundSpeeds: const {
        'proxy': (uploadSpeed: 500, downloadSpeed: 2048),
      },
      traffic: ConnectionTraffic(
        uplink: 1000,
        downlink: 9000,
        sampledAtMs: 2000,
        routing: const XrayMetricsRoutingSnapshot(
          activeCount: 2,
          totalConnections: 5,
          outbounds: [
            XrayMetricsOutboundTraffic(
              tag: 'proxy',
              uplink: 800,
              downlink: 7200,
              activeConnections: 2,
              totalConnections: 3,
            ),
            XrayMetricsOutboundTraffic(
              tag: 'direct',
              uplink: 200,
              downlink: 1800,
              activeConnections: 0,
              totalConnections: 2,
            ),
          ],
          rules: [
            XrayMetricsRuleHit(
              ruleTag: 'app-proxy-catchall',
              outboundTag: 'proxy',
              hits: 3,
              uplink: 800,
              downlink: 7200,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      app(
        RoutingSplitCard(
          view: view,
          showTopRules: true,
          onOpenMonitor: () => tappedMonitor = true,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('runtime-routing-split')), findsOneWidget);
    expect(find.text('Proxy'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('Default Proxy Catch-all'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-routing-monitor')));
    expect(tappedMonitor, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RoutingMonitorPage switches tabs and opens connection details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final coordinator = _MonitorTestCoordinator();
    addTearDown(() async {
      coordinator.dispose();
      await coordinator.db.close();
    });

    coordinator.state.value = ConnectionView(
      phase: ConnectionPhase.connected,
      runtime: _runtime(),
      metricsAvailable: true,
      outboundSpeeds: const {
        'proxy': (uploadSpeed: 1024, downloadSpeed: 4096),
      },
      traffic: ConnectionTraffic(
        uplink: 2048,
        downlink: 8192,
        sampledAtMs: 5000,
        routing: const XrayMetricsRoutingSnapshot(
          activeCount: 1,
          totalConnections: 2,
          outbounds: [
            XrayMetricsOutboundTraffic(
              tag: 'proxy',
              uplink: 1500,
              downlink: 6500,
              activeConnections: 1,
              totalConnections: 1,
            ),
            XrayMetricsOutboundTraffic(
              tag: 'direct',
              uplink: 548,
              downlink: 1692,
              activeConnections: 0,
              totalConnections: 1,
            ),
          ],
          rules: [
            XrayMetricsRuleHit(
              ruleTag: 'app-proxy-catchall',
              outboundTag: 'proxy',
              hits: 1,
              activeConnections: 1,
              uplink: 1500,
              downlink: 6500,
            ),
            XrayMetricsRuleHit(
              ruleTag: 'app-smart-direct-domain',
              outboundTag: 'direct',
              hits: 1,
              uplink: 548,
              downlink: 1692,
            ),
          ],
          connections: [
            XrayMetricsTrackedConnection(
              id: 1,
              active: true,
              network: 'tcp',
              host: 'api.github.com',
              destIp: '140.82.121.6',
              port: 443,
              inboundTag: 'tunIn',
              protocol: 'tls',
              ruleTag: 'app-proxy-catchall',
              outboundTag: 'proxy',
              uplink: 1500,
              downlink: 6500,
              startTimeMs: 4000,
            ),
            XrayMetricsTrackedConnection(
              id: 2,
              active: false,
              network: 'udp',
              host: 'example.cn',
              port: 443,
              inboundTag: 'tunIn',
              ruleTag: 'app-smart-direct-domain',
              outboundTag: 'direct',
              uplink: 548,
              downlink: 1692,
              startTimeMs: 1000,
              endTimeMs: 3000,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      app(RoutingMonitorPage(coordinator: coordinator)),
    );
    await tester.pumpAndSettle();

    expect(find.text('api.github.com:443'), findsOneWidget);
    expect(find.text('example.cn:443'), findsOneWidget);

    await tester.tap(find.text('api.github.com:443'));
    await tester.pumpAndSettle();
    expect(find.text('140.82.121.6'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('monitor-tab-rules')));
    await tester.pumpAndSettle();
    expect(find.text('Default Proxy Catch-all'), findsOneWidget);
    expect(find.text('Direct Domains'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('monitor-tab-overview')));
    await tester.pumpAndSettle();
    expect(find.text('Top Destinations'), findsOneWidget);
    expect(find.text('api.github.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _MonitorTestCoordinator extends ConnectionCoordinator {
  _MonitorTestCoordinator()
    : super(database: AppDatabase.forTesting(NativeDatabase.memory()));

  @override
  void setTrafficVisible(Object page, bool visible) {}
}

ConnectionRuntime _runtime() {
  final xrayJson = jsonEncode({
    'outbounds': [
      {'tag': 'proxy', 'protocol': 'vless'},
      {'tag': 'direct', 'protocol': 'freedom'},
    ],
    'routing': {
      'domainStrategy': 'IPIfNonMatch',
      'rules': [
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
  return ConnectionRuntime.create(
    configuration: configuration,
    compiled: CompiledConnection(
      xrayJson: xrayJson,
      entries: [
        ResolvedServer(
          id: 1,
          sourceId: 0,
          outbound: {'tag': 'proxy', 'protocol': 'vless', 'name': 'JP Node'},
        ),
      ],
      finalExit: null,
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
}
