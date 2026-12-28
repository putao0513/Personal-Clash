import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_clash/providers/usage.dart';

enum AppSummaryOrder { count, blocked, traffic }

class DomainCaptureSummary {
  final String host;
  final int connections;
  final int blockedConnections;
  final int decryptedConnections;
  final int httpRequests;
  final int rewrittenRequests;
  final int rejectedHttpRequests;
  final int trafficBytes;

  const DomainCaptureSummary({
    required this.host,
    this.connections = 0,
    this.blockedConnections = 0,
    this.decryptedConnections = 0,
    this.httpRequests = 0,
    this.rewrittenRequests = 0,
    this.rejectedHttpRequests = 0,
    this.trafficBytes = 0,
  });

  int get totalEvents => connections + httpRequests;

  int get totalBlocked =>
      blockedConnections + rewrittenRequests + rejectedHttpRequests;
}

class AppCaptureSummary {
  final String key;
  final String process;
  final String processPath;
  final int? uid;
  final int connections;
  final int blockedConnections;
  final int decryptedConnections;
  final int httpRequests;
  final int rewrittenRequests;
  final int rejectedHttpRequests;
  final int trafficBytes;
  final List<DomainCaptureSummary> domains;

  const AppCaptureSummary({
    required this.key,
    required this.process,
    required this.processPath,
    required this.uid,
    required this.connections,
    required this.blockedConnections,
    required this.decryptedConnections,
    required this.httpRequests,
    required this.rewrittenRequests,
    required this.rejectedHttpRequests,
    required this.trafficBytes,
    required this.domains,
  });

  int get totalEvents => connections + httpRequests;

  int get totalBlocked =>
      blockedConnections + rewrittenRequests + rejectedHttpRequests;

  String get iconId => processPath.isNotEmpty ? processPath : process;

  String fallbackLabel(AppLocalizations l) {
    if (process.isNotEmpty) {
      return process;
    }
    if (uid != null) {
      return l.processUid(uid!);
    }
    return l.unknown;
  }

  String filterValue(AppLocalizations l) {
    if (process.isNotEmpty) {
      return process;
    }
    if (uid != null) {
      return l.processUid(uid!);
    }
    return '';
  }
}

class _DomainAcc {
  final String host;
  int connections = 0;
  int blockedConnections = 0;
  int decryptedConnections = 0;
  int httpRequests = 0;
  int rewrittenRequests = 0;
  int rejectedHttpRequests = 0;
  int trafficBytes = 0;

  _DomainAcc(this.host);

  DomainCaptureSummary build() => DomainCaptureSummary(
    host: host,
    connections: connections,
    blockedConnections: blockedConnections,
    decryptedConnections: decryptedConnections,
    httpRequests: httpRequests,
    rewrittenRequests: rewrittenRequests,
    rejectedHttpRequests: rejectedHttpRequests,
    trafficBytes: trafficBytes,
  );
}

class _AppAcc {
  final String key;
  String process;
  String processPath;
  int? uid;
  final domains = <String, _DomainAcc>{};

  _AppAcc(this.key, this.process, this.processPath, this.uid);

  _DomainAcc domain(String host) =>
      domains[host] ??= _DomainAcc(host);
}

String _appKeyOf(String process, int? uid) {
  if (process.isNotEmpty) {
    return 'pkg:$process';
  }
  if (uid != null && uid > 0) {
    return 'uid:$uid';
  }
  return 'unknown';
}

String _normalizeHost(String raw) {
  final trimmed = raw.trim().toLowerCase();
  return trimmed.isEmpty ? 'unknown' : trimmed;
}

int _compareDomains(
  DomainCaptureSummary a,
  DomainCaptureSummary b,
  AppSummaryOrder order,
) {
  final primary = switch (order) {
    AppSummaryOrder.count => b.totalEvents.compareTo(a.totalEvents),
    AppSummaryOrder.blocked => b.totalBlocked.compareTo(a.totalBlocked),
    AppSummaryOrder.traffic => b.trafficBytes.compareTo(a.trafficBytes),
  };
  if (primary != 0) {
    return primary;
  }
  final secondary = b.totalEvents.compareTo(a.totalEvents);
  if (secondary != 0) {
    return secondary;
  }
  return a.host.compareTo(b.host);
}

int _compareApps(
  AppCaptureSummary a,
  AppCaptureSummary b,
  AppSummaryOrder order,
) {
  final primary = switch (order) {
    AppSummaryOrder.count => b.totalEvents.compareTo(a.totalEvents),
    AppSummaryOrder.blocked => b.totalBlocked.compareTo(a.totalBlocked),
    AppSummaryOrder.traffic => b.trafficBytes.compareTo(a.trafficBytes),
  };
  if (primary != 0) {
    return primary;
  }
  final secondary = b.trafficBytes.compareTo(a.trafficBytes);
  if (secondary != 0) {
    return secondary;
  }
  return a.key.compareTo(b.key);
}

List<AppCaptureSummary> summarizeAppsAndDomains({
  required ConnectionLog log,
  required List<MitmExchangeSummary> exchanges,
  Map<String, String> appLabels = const {},
  String query = '',
  AppSummaryOrder order = AppSummaryOrder.count,
}) {
  final apps = <String, _AppAcc>{};
  for (final info in log.list) {
    final process = info.metadata.process;
    final processPath = info.metadata.processPath;
    final uid = info.metadata.uid > 0 ? info.metadata.uid : null;
    final key = _appKeyOf(process, uid);
    final acc = apps[key] ??= _AppAcc(key, process, processPath, uid);
    if (acc.processPath.isEmpty && processPath.isNotEmpty) {
      acc.processPath = processPath;
    }
    final host = _normalizeHost(
      info.metadata.host.isNotEmpty ? info.metadata.host : info.title,
    );
    final d = acc.domain(host);
    d.connections++;
    final exit = info.chains.firstOrNull ?? '';
    if (exit == 'REJECT' || exit == 'REJECT-DROP') {
      d.blockedConnections++;
    }
    if (info.metadata.mitm) {
      d.decryptedConnections++;
    }
    d.trafficBytes += log.totalOf(info.id) ?? (info.upload + info.download);
  }
  for (final exchange in exchanges) {
    final process = exchange.app?.process ?? '';
    final processPath = exchange.app?.processPath ?? '';
    final uid = (exchange.app?.uid ?? 0) > 0 ? exchange.app!.uid : null;
    final key = _appKeyOf(process, uid);
    final acc = apps[key] ??= _AppAcc(key, process, processPath, uid);
    if (acc.processPath.isEmpty && processPath.isNotEmpty) {
      acc.processPath = processPath;
    }
    final fallbackHost = Uri.tryParse(exchange.url)?.host ?? '';
    final host = _normalizeHost(
      exchange.host.isNotEmpty ? exchange.host : fallbackHost,
    );
    final d = acc.domain(host);
    d.httpRequests++;
    if (exchange.rewritten || exchange.actionKinds.isNotEmpty) {
      d.rewrittenRequests++;
    }
    if (exchange.answer == 'reject') {
      d.rejectedHttpRequests++;
    }
  }
  final search = SearchQuery(query);
  final result = <AppCaptureSummary>[];
  for (final acc in apps.values) {
    final label = acc.process.isEmpty ? null : appLabels[acc.process];
    final appMatches =
        search.isEmpty ||
        search.matches([
          acc.process,
          acc.processPath,
          if (label != null) label,
          if (acc.uid != null) ...['${acc.uid}', 'UID ${acc.uid}'],
        ]);
    final domains = <DomainCaptureSummary>[];
    for (final d in acc.domains.values) {
      if (appMatches || search.matches([d.host])) {
        domains.add(d.build());
      }
    }
    if (domains.isEmpty) {
      continue;
    }
    domains.sort((a, b) => _compareDomains(a, b, order));
    var connections = 0;
    var blocked = 0;
    var decrypted = 0;
    var http = 0;
    var rewritten = 0;
    var rejectedHttp = 0;
    var traffic = 0;
    for (final d in domains) {
      connections += d.connections;
      blocked += d.blockedConnections;
      decrypted += d.decryptedConnections;
      http += d.httpRequests;
      rewritten += d.rewrittenRequests;
      rejectedHttp += d.rejectedHttpRequests;
      traffic += d.trafficBytes;
    }
    result.add(
      AppCaptureSummary(
        key: acc.key,
        process: acc.process,
        processPath: acc.processPath,
        uid: acc.uid,
        connections: connections,
        blockedConnections: blocked,
        decryptedConnections: decrypted,
        httpRequests: http,
        rewrittenRequests: rewritten,
        rejectedHttpRequests: rejectedHttp,
        trafficBytes: traffic,
        domains: List.unmodifiable(domains),
      ),
    );
  }
  result.sort((a, b) => _compareApps(a, b, order));
  return result;
}

class AppDomainSummaryView extends ConsumerStatefulWidget {
  final ConnectionLog log;
  final Listenable httpFeed;
  final List<MitmExchangeSummary> Function() readExchanges;
  final String query;
  final ScrollController scrollController;
  final ValueListenable<String?> selected;
  final ValueChanged<AppCaptureSummary> onSelect;

  const AppDomainSummaryView({
    super.key,
    required this.log,
    required this.httpFeed,
    required this.readExchanges,
    required this.query,
    required this.scrollController,
    required this.selected,
    required this.onSelect,
  });

  @override
  ConsumerState<AppDomainSummaryView> createState() =>
      _AppDomainSummaryViewState();
}

class _AppDomainSummaryViewState extends ConsumerState<AppDomainSummaryView> {
  var _order = AppSummaryOrder.count;

  Widget _orderChip(
    BuildContext context,
    AppSummaryOrder order,
    String label, {
    required bool first,
    required bool last,
  }) {
    return ConnectedButton(
      selected: _order == order,
      first: first,
      last: last,
      outer: DashboardCorner.tab,
      inner: AppCorner.sm,
      background: DashboardColors.of(context).tone,
      semanticLabel: label,
      onTap: () {
        if (_order != order) {
          setState(() => _order = order);
        }
      },
      builder: (color) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          child: Text(
            label,
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: color),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.httpFeed, widget.selected]),
      builder: (context, _) {
        final exchanges = widget.readExchanges();
        final labels = <String, String>{};
        for (final info in widget.log.list) {
          final p = info.metadata.process;
          if (p.isNotEmpty && !labels.containsKey(p)) {
            final v = ref.watch(appLabelProvider(p)).value;
            if (v != null && v.isNotEmpty) labels[p] = v;
          }
        }
        for (final ex in exchanges) {
          final p = ex.app?.process ?? '';
          if (p.isNotEmpty && !labels.containsKey(p)) {
            final v = ref.watch(appLabelProvider(p)).value;
            if (v != null && v.isNotEmpty) labels[p] = v;
          }
        }
        final items = summarizeAppsAndDomains(
          log: widget.log,
          exchanges: exchanges,
          appLabels: labels,
          query: widget.query,
          order: _order,
        );
        final selectedKey = widget.selected.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.listInsets.margin,
                4,
                context.listInsets.margin,
                8,
              ),
              child: SizedBox(
                height: 32,
                child: ConnectedButtonGroup(
                  children: [
                    _orderChip(
                      context,
                      AppSummaryOrder.count,
                      l.captureByCount,
                      first: true,
                      last: false,
                    ),
                    _orderChip(
                      context,
                      AppSummaryOrder.blocked,
                      l.captureBlocked,
                      first: false,
                      last: false,
                    ),
                    _orderChip(
                      context,
                      AppSummaryOrder.traffic,
                      l.captureByTraffic,
                      first: false,
                      last: true,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: NullStatusSwitcher(
                isEmpty: items.isEmpty,
                isSearching: widget.query.trim().isNotEmpty,
                nullStatus: NullStatus(
                  label: l.noData,
                  illustration: NullStatusIllustration.requests,
                ),
                child: ListView.builder(
                  controller: widget.scrollController,
                  padding: context.listInsets.page(
                    bottom: 16 + context.bottomInset,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isSelected = item.key == selectedKey;
                    final title =
                        (item.process.isNotEmpty ? labels[item.process] : null) ??
                        item.fallbackLabel(l);
                    final row = _AppSummaryRow(
                      item: item,
                      title: title,
                      selected: isSelected,
                      onPressed: () => widget.onSelect(item),
                    );
                    return isSelected ? RecordSelectedRow(child: row) : row;
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AppSummaryLeading extends StatelessWidget implements ListLeadingSpace {
  final String iconId;
  final String fallbackInitial;
  static const double size = 40;

  const _AppSummaryLeading({
    required this.iconId,
    required this.fallbackInitial,
  });

  @override
  ListLeadingFit leadingFitIn(BuildContext context) =>
      ListLeadingFit.ink(appIconMarginOf(size));

  Widget _well(BuildContext context, Widget? icon) {
    if (icon != null) {
      return SizedBox.square(dimension: size, child: icon);
    }
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: InsetWell(
          size: appIconBodyOf(size),
          label: fallbackInitial,
          style: AppTextStyle.body.of(context, emphasized: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (iconId.isEmpty) {
      return _well(context, null);
    }
    return OwnPackageIcon(
      packageName: iconId,
      size: size,
      builder: _well,
    );
  }
}

class _AppSummaryRow extends StatelessWidget {
  final AppCaptureSummary item;
  final String title;
  final bool selected;
  final VoidCallback onPressed;

  const _AppSummaryRow({
    required this.item,
    required this.title,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final secondary = context.colorScheme.onSurfaceVariant;
    final initial = title.characters.firstOrNull?.toUpperCase() ?? '?';
    return DecorationListItem(
      isSelected: selected,
      leading: _AppSummaryLeading(iconId: item.iconId, fallbackInitial: initial),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.subheadline.of(context),
      ),
      subtitle: DefaultTextStyle.merge(
        style: AppTextStyle.caption1
            .of(context)
            .toTabular
            .copyWith(color: secondary),
        child: RecordLabelLine(
          underTitle: true,
          text: '${item.domains.length} ${l.domain}',
          labels: [
            if (item.totalBlocked > 0)
              RecordLabel(
                label: '${l.captureBlocked} ${item.totalBlocked}',
                tone: RecordTone.error,
              ),
            if (item.decryptedConnections > 0 || item.httpRequests > 0)
              RecordLabel(
                label: '${l.decryption} ${item.decryptedConnections}',
              ),
            if (item.rewrittenRequests > 0)
              RecordLabel(
                label: '${l.httpRewritten} ${item.rewrittenRequests}',
                tone: RecordTone.success,
              ),
          ],
        ),
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 2,
        children: [
          Text(
            item.trafficBytes.traffic.show,
            style: AppTextStyle.footnote
                .of(context, emphasized: true)
                .toTabular,
          ),
          Text(
            '${item.totalEvents}',
            style: AppTextStyle.caption2
                .of(context)
                .toTabular
                .copyWith(color: secondary),
          ),
        ],
      ),
      onPressed: onPressed,
    );
  }
}

class AppDomainDetailSheet extends StatelessWidget {
  final AppCaptureSummary summary;
  final String title;
  final bool showsHttp;
  final void Function(AppCaptureSummary app, String? host) onOpenConnections;
  final void Function(AppCaptureSummary app, String? host) onOpenHttp;

  const AppDomainDetailSheet({
    super.key,
    required this.summary,
    required this.title,
    required this.showsHttp,
    required this.onOpenConnections,
    required this.onOpenHttp,
  });

  @override
  Widget build(BuildContext context) {
    return DetailSheet(
      title: title,
      child: AppDomainDetailView(
        summary: summary,
        showsHttp: showsHttp,
        onOpenConnections: onOpenConnections,
        onOpenHttp: onOpenHttp,
      ),
    );
  }
}

class AppDomainDetailView extends StatelessWidget {
  final AppCaptureSummary summary;
  final bool showsHttp;
  final void Function(AppCaptureSummary app, String? host) onOpenConnections;
  final void Function(AppCaptureSummary app, String? host) onOpenHttp;

  const AppDomainDetailView({
    super.key,
    required this.summary,
    required this.showsHttp,
    required this.onOpenConnections,
    required this.onOpenHttp,
  });

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return SectionsView(
      bottom: context.listInsets.margin,
      children: [
        generateSection(
          title: l.captureOverview,
          items: [
            DetailRow.text(
              title: l.connections,
              value: '${summary.connections}',
            ),
            DetailRow.text(
              title: l.captureBlocked,
              value: '${summary.totalBlocked}',
            ),
            DetailRow.text(
              title: l.decryption,
              value: '${summary.decryptedConnections}',
            ),
            DetailRow.text(
              title: l.httpRequests,
              value: '${summary.httpRequests}',
            ),
            DetailRow.text(
              title: l.httpRewritten,
              value: '${summary.rewrittenRequests}',
            ),
            DetailRow.text(
              title: l.traffic,
              value: summary.trafficBytes.traffic.show,
            ),
          ],
        ),
        generateSection(
          title: l.domain,
          items: [
            for (final domain in summary.domains)
              ContextMenuRegion(
                menuItems: [
                  PopupMenuItem(
                    glyph: AppGlyphs.filter,
                    label: l.connections,
                    onPressed: () => onOpenConnections(summary, domain.host),
                  ),
                  if (showsHttp && domain.httpRequests > 0)
                    PopupMenuItem(
                      glyph: AppGlyphs.eye,
                      label: l.viewHttp,
                      onPressed: () => onOpenHttp(summary, domain.host),
                    ),
                  copyMenuItem(
                    l.copyHost,
                    domain.host,
                    section: const PopupMenuSection(),
                  ),
                ],
                child: DecorationListItem(
                  title: Text(
                    domain.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(context),
                  ),
                  subtitle: RecordLabelLine(
                    underTitle: true,
                    text: '${l.connections} ${domain.connections}',
                    labels: [
                      if (domain.totalBlocked > 0)
                        RecordLabel(
                          label: '${l.captureBlocked} ${domain.totalBlocked}',
                          tone: RecordTone.error,
                        ),
                      if (domain.decryptedConnections > 0)
                        RecordLabel(
                          label: '${l.decryption} ${domain.decryptedConnections}',
                        ),
                      if (domain.httpRequests > 0)
                        RecordLabel(label: 'HTTP ${domain.httpRequests}'),
                      if (domain.rewrittenRequests > 0)
                        RecordLabel(
                          label: '${l.httpRewritten} ${domain.rewrittenRequests}',
                          tone: RecordTone.success,
                        ),
                    ],
                  ),
                  trailing: Text(
                    domain.trafficBytes.traffic.show,
                    style: AppTextStyle.footnote.of(context).toTabular,
                  ),
                  onPressed: () => onOpenConnections(summary, domain.host),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
