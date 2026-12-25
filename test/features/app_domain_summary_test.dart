import 'package:fl_clash/features/connection/app_domain_summary.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TrackerInfo _tracker(
  int id, {
  String process = 'com.example.app',
  int uid = 0,
  String host = 'ads.example.com',
  List<String> chains = const ['Proxy'],
  bool mitm = false,
  int upload = 100,
  int download = 200,
}) => TrackerInfo(
  id: id,
  upload: upload,
  download: download,
  start: DateTime.utc(2026, 12, 25, 10, 0, id),
  metadata: Metadata(
    network: 'tcp',
    host: host,
    destinationIP: '1.1.1.1',
    destinationPort: '443',
    process: process,
    uid: uid,
    mitm: mitm,
  ),
  chains: chains,
  rule: 'DOMAIN',
  rulePayload: host,
);

MitmExchangeSummary _exchange(
  int id, {
  String process = 'com.example.app',
  int? uid,
  String host = 'ads.example.com',
  bool rewritten = false,
  List<String> actionKinds = const [],
  String answer = '',
}) => MitmExchangeSummary(
  id: id,
  start: DateTime.utc(2026, 12, 25, 10, 1, id),
  method: 'GET',
  url: 'https://$host/v1',
  host: host,
  path: '/v1',
  status: 200,
  rewritten: rewritten,
  actionKinds: actionKinds,
  answer: answer,
  app: MitmApp(process: process, uid: uid),
);

void main() {
  test('merges ConnectionLog and MitmExchangeSummary by app and domain', () {
    final log = ConnectionLog(100)
      ..addAll([
        _tracker(1, chains: const ['REJECT']),
        _tracker(2, host: 'api.example.com', mitm: true, download: 500),
        _tracker(3, process: '', uid: 10243, host: 'uid.example.com'),
      ]);
    final exchanges = [
      _exchange(
        10,
        host: 'api.example.com',
        rewritten: true,
        actionKinds: const ['body-rewrite'],
      ),
      _exchange(11, host: 'ads.example.com', answer: 'reject'),
    ];

    final apps = summarizeAppsAndDomains(
      log: log,
      exchanges: exchanges,
      appLabels: const {'com.example.app': '示例应用'},
      order: AppSummaryOrder.count,
    );

    expect(apps.length, 2);
    final mainApp = apps.first;
    expect(mainApp.process, 'com.example.app');
    expect(mainApp.connections, 2);
    expect(mainApp.blockedConnections, 1);
    expect(mainApp.decryptedConnections, 1);
    expect(mainApp.httpRequests, 2);
    expect(mainApp.rewrittenRequests, 1);
    expect(mainApp.rejectedHttpRequests, 1);
    expect(mainApp.trafficBytes, 800);
    expect(mainApp.domains.length, 2);

    final byLabel = summarizeAppsAndDomains(
      log: log,
      exchanges: exchanges,
      appLabels: const {'com.example.app': '示例应用'},
      query: '示例',
    );
    expect(byLabel.single.process, 'com.example.app');

    final byDomain = summarizeAppsAndDomains(
      log: log,
      exchanges: exchanges,
      query: 'uid.example.com',
    );
    expect(byDomain.single.uid, 10243);
  });

  test('orders by blocked count and traffic', () {
    final log = ConnectionLog(100)
      ..addAll([
        _tracker(1, process: 'com.heavy', upload: 10000, download: 20000),
        _tracker(2, process: 'com.ads', chains: const ['REJECT']),
        _tracker(3, process: 'com.ads', chains: const ['REJECT-DROP']),
      ]);

    final byBlocked = summarizeAppsAndDomains(
      log: log,
      exchanges: const [],
      order: AppSummaryOrder.blocked,
    );
    expect(byBlocked.first.process, 'com.ads');

    final byTraffic = summarizeAppsAndDomains(
      log: log,
      exchanges: const [],
      order: AppSummaryOrder.traffic,
    );
    expect(byTraffic.first.process, 'com.heavy');
  });
}
