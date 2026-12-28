import 'dart:collection';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/usage.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection_filters.dart';
import 'mitm_exchange_menu.dart';
import 'mitm_texts.dart';
import 'record_feed.dart';

typedef MitmQuery =
    Future<MitmQueryPage> Function({
      int? before,
      int? since,
      required int limit,
    });

/// The most Concord's `mitm.query` gives in one page.
const mitmQueryPageLimit = 64;

extension MitmExchangeSummaryExt on MitmExchangeSummary {
  /// Answered 4xx or 5xx, or not answered at all.
  bool get isFailed => switch (statusClass) {
    '4xx' || '5xx' || 'failed' => true,
    '' => status >= 400 || (!pending && status == 0),
    _ => false,
  };

  List<String> get searchFields => [
    method,
    host,
    path,
    if (status > 0) '$status',
    error,
    app?.process ?? '',
    app?.processPath ?? '',
    if (app?.uid case final uid?) ...[
      '$uid',
      currentAppLocalizations.processUid(uid),
    ],
  ];
}

/// Every connection's requests the Core keeps, followed a pass at a time: the
/// first pass pages through all of them, each later one through what changed
/// since the pass before.
class HttpRequestFeed extends RecordFeed<MitmExchangeSummary> {
  final Map<String, String> _appLabels;

  factory HttpRequestFeed() {
    final labels = <String, String>{};
    return HttpRequestFeed._(labels);
  }

  HttpRequestFeed._(this._appLabels)
    : super((exchange) {
        final process = exchange.app?.process ?? '';
        final label = process.isEmpty ? null : _appLabels[process];
        return [
          ...exchange.searchFields,
          if (label != null && label.isNotEmpty) label,
        ];
      });

  void updateAppLabels(Map<String, String> labels) {
    var changed = false;
    for (final entry in labels.entries) {
      if (entry.value.isNotEmpty && _appLabels[entry.key] != entry.value) {
        _appLabels[entry.key] = entry.value;
        changed = true;
      }
    }
    if (changed) {
      invalidateSearch();
    }
  }

  final _byId = SplayTreeMap<int, MitmExchangeSummary>();
  int? _version;
  bool? _capturing;

  var _session = 0;
  int? _readingIn;
  var _stale = false;
  var _runs = 0;

  /// The newest id shown as [holdsNew] started.
  int? _heldUpTo;

  /// Grows each time the Core is found restarted, which starts its ids over.
  int get runs => _runs;

  /// Null until a complete pass, including a pass with no records.
  bool? get capturing => _capturing;

  Future<void> read(MitmQuery query) async {
    final session = _session;
    if (_readingIn == session) {
      return;
    }
    _readingIn = session;
    try {
      await _pass(query, session);
    } finally {
      if (_readingIn == session) {
        _readingIn = null;
      }
    }
  }

  /// For a Core that has gone, whose ids the next one counts again.
  void reset() {
    _session++;
    _forget();
    _stale = false;
    _show();
  }

  Future<void> _pass(MitmQuery query, int session) async {
    final since = _version;
    int? version;
    int? before;
    var oldest = 0;
    late bool capturing;
    do {
      final page = await query(
        before: before,
        since: since,
        limit: mitmQueryPageLimit,
      );
      if (session != _session) {
        return;
      }
      if (version == null && since != null && page.version < since) {
        _forget();
        return _pass(query, session);
      }
      version ??= page.version;
      oldest = page.oldest;
      capturing = page.capturing;
      for (final exchange in page.exchanges) {
        if (_byId[exchange.id] != exchange) {
          _byId[exchange.id] = exchange;
          _stale = _stale || _shows(exchange.id);
        }
      }
      for (final id in page.unmatched) {
        _stale = (_byId.remove(id) != null && _shows(id)) || _stale;
      }
      before = page.next;
    } while (before != null);
    while (_byId.isNotEmpty && _byId.firstKey()! < oldest) {
      _stale = _stale || _shows(_byId.firstKey()!);
      _byId.remove(_byId.firstKey());
    }
    _version = version;
    final changed = _capturing != capturing;
    _capturing = capturing;
    if (_stale) {
      _stale = false;
      _show();
    } else if (changed) {
      notifyListeners();
    }
  }

  bool _shows(int id) {
    final upTo = _heldUpTo;
    return upTo == null || id <= upTo;
  }

  void _show() {
    final upTo = _heldUpTo;
    items = List.unmodifiable(
      upTo == null
          ? _byId.values
          : _byId.values.takeWhile((exchange) => exchange.id <= upTo),
    );
  }

  @override
  void hold() => _heldUpTo = items.isEmpty ? -1 : items.last.id;

  @override
  void release() {
    _heldUpTo = null;
    if (items.length != _byId.length) {
      _show();
    }
  }

  void _forget() {
    _byId.clear();
    _version = null;
    _capturing = null;
    _stale = true;
    _runs++;
    if (_heldUpTo != null) {
      _heldUpTo = -1;
    }
  }

  @override
  void dispose() {
    _session++;
    super.dispose();
  }
}

enum HttpRequestStatus { all, failed, rewritten }

extension HttpRequestStatusExt on HttpRequestStatus {
  bool holds(MitmExchangeSummary exchange) => switch (this) {
    HttpRequestStatus.all => true,
    HttpRequestStatus.failed => exchange.isFailed,
    HttpRequestStatus.rewritten => exchange.rewritten,
  };

  String get label => switch (this) {
    HttpRequestStatus.all => currentAppLocalizations.connectionsAll,
    HttpRequestStatus.failed => currentAppLocalizations.connectionsFailed,
    HttpRequestStatus.rewritten => currentAppLocalizations.httpRewritten,
  };

  String emptyLabel(AppLocalizations appLocalizations) => switch (this) {
    HttpRequestStatus.all => appLocalizations.nullTip(
      appLocalizations.httpRequests,
    ),
    HttpRequestStatus.failed => appLocalizations.noFailedHttpRequests,
    HttpRequestStatus.rewritten => appLocalizations.noRewrittenHttpRequests,
  };
}

typedef HttpFilterController =
    ConditionFilterController<MitmExchangeSummary, HttpRequestStatus>;

HttpFilterController httpFilters() => ConditionFilterController(
  facets: const <RecordFacet<MitmExchangeSummary>>[],
  statuses: HttpRequestStatus.values,
  fields: HttpField.values,
  labelOf: (status) => status.label,
  statusHolds: (status, item) => status.holds(item),
  showsText: (count) => currentAppLocalizations.httpConditionShows(count),
  valuesInText: (field) => currentAppLocalizations.httpConditionValuesIn(field),
  conditionTip: () => currentAppLocalizations.httpConditionTip,
  suggestedValuesOf: (field, item) => switch (field) {
    HttpField.app => [
      if (item.app?.process case final process? when process.isNotEmpty)
        process
      else if (item.app?.uid case final uid?)
        currentAppLocalizations.processUid(uid),
    ],
    _ => field.valuesOf(item),
  },
);

/// Every connection's requests in [feed] under the minute they started in,
/// following the newest.
class HttpRequestList extends ConsumerWidget {
  final HttpRequestFeed feed;
  final HttpFilterController filters;
  final ScrollController scrollController;
  final ValueListenable<int?> selected;
  final ValueChanged<MitmExchangeSummary> onSelect;
  final String? emptyDescription;

  const HttpRequestList({
    super.key,
    required this.feed,
    required this.filters,
    required this.scrollController,
    required this.selected,
    required this.onSelect,
    this.emptyDescription,
  });

  void _onlyApp(String value) => filters.onlyCondition(
    RecordCondition(HttpField.app, value, match: ConditionMatch.equals),
  );

  void _onlyHost(String host) => filters.onlyCondition(
    RecordCondition(HttpField.host, host, match: ConditionMatch.equals),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final modules = watchLocalMitmModules(ref);
    return ListenableBuilder(
      listenable: Listenable.merge([feed, filters]),
      builder: (context, _) {
        final exchanges = filters.apply(feed.shown);
        return RecordFeedView<MitmExchangeSummary>(
          rows: GroupedMinuteRows(
            recordMinuteGroups(
              exchanges,
              (exchange) => exchange.start,
              DateTime.now(),
            ),
            (exchange) => ValueKey(exchange.id),
          ),
          isEmpty: exchanges.isEmpty,
          isSearching: feed.isSearching || filters.narrowsPastStatus,
          nullStatus: NullStatus(
            label: filters.status.emptyLabel(appLocalizations),
            description: emptyDescription,
            illustration: NullStatusIllustration.requests,
          ),
          controller: scrollController,
          hintAt: (fraction) =>
              recordAtFraction(exchanges, fraction).start.showFull,
          following: feed.following,
          onStopFollowing: () => feed.following = false,
          onFollow: () => feed.following = true,
          onHover: (hovered) => feed.hovered = hovered,
          itemBuilder: (exchange) => MemoBuilder(
            inputs: [exchange, selected, onSelect, modules],
            builder: (_) => RecordSelected(
              selected: selected,
              holds: (selected) => selected == exchange.id,
              builder: (context, selected) => HttpRequestRow(
                exchange: exchange,
                selected: selected,
                modules: modules,
                onPressed: () => onSelect(exchange),
                onOnlyApp: _onlyApp,
                onOnlyHost: _onlyHost,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HttpAppLeading extends StatelessWidget implements ListLeadingSpace {
  final String packageName;
  final String method;
  static const double size = 40;

  const _HttpAppLeading({
    required this.packageName,
    required this.method,
  });

  @override
  ListLeadingFit leadingFitIn(BuildContext context) =>
      ListLeadingFit.ink(appIconMarginOf(size));

  @override
  Widget build(BuildContext context) {
    if (packageName.isEmpty) {
      return LabelWell(label: method);
    }
    return OwnPackageIcon(
      packageName: packageName,
      size: size,
      builder: (context, icon) => icon != null
          ? SizedBox.square(dimension: size, child: icon)
          : LabelWell(label: method),
    );
  }
}

class HttpRequestRow extends ConsumerWidget {
  final MitmExchangeSummary exchange;
  final bool selected;
  final List<MitmModule> modules;
  final VoidCallback onPressed;
  final ValueChanged<String>? onOnlyApp;
  final ValueChanged<String>? onOnlyHost;

  const HttpRequestRow({
    super.key,
    required this.exchange,
    required this.onPressed,
    this.selected = false,
    this.modules = const [],
    this.onOnlyApp,
    this.onOnlyHost,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final secondary = colorScheme.onSurfaceVariant;
    final status = exchange.status;
    final mark = exchangeMark(appLocalizations, exchange);
    final process = exchange.app?.process ?? '';
    final processPath = exchange.app?.processPath ?? '';
    final appLabel = process.isEmpty
        ? null
        : ref.watch(appLabelProvider(process)).value;
    final sourceApp = switch (exchange.app) {
      _ when appLabel != null && appLabel.isNotEmpty => appLabel,
      final app? when app.process.isNotEmpty => app.process,
      final app? when app.uid != null => appLocalizations.processUid(app.uid!),
      _ => appLocalizations.unknown,
    };
    final appFilterValue = switch (exchange.app) {
      final app? when app.process.isNotEmpty => app.process,
      final app? when app.uid != null => appLocalizations.processUid(app.uid!),
      _ => '',
    };
    final (statusText, statusColor) = switch (exchange) {
      _ when status > 0 => (
        '$status',
        httpStatusColor(colorScheme, status) ?? secondary,
      ),
      MitmExchangeSummary(pending: true) => (
        appLocalizations.inProgress,
        secondary,
      ),
      _ => (appLocalizations.connectionsFailed, colorScheme.error),
    };
    final row = DecorationListItem(
      isSelected: selected,
      leading: _HttpAppLeading(
        packageName: processPath.isNotEmpty ? processPath : process,
        method: exchange.method,
      ),
      title: Text(
        exchange.path.isNotEmpty ? exchange.path : exchange.url,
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
          text: exchange.host,
          labels: [
            if (appLabel != null && appLabel.isNotEmpty)
              RecordLabel(label: exchange.method),
            RecordLabel(label: sourceApp),
            RecordLabel(label: httpMillisText(exchange.duration)),
            if (mark != null) RecordLabel(label: mark),
          ],
        ),
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 2,
        children: [
          Text(
            statusText,
            style: AppTextStyle.footnote
                .of(context, emphasized: true)
                .toTabular
                .copyWith(color: statusColor),
          ),
          Text(
            exchange.responseSize.traffic.show,
            style: AppTextStyle.caption2
                .of(context)
                .toTabular
                .copyWith(color: secondary),
          ),
        ],
      ),
      onPressed: onPressed,
    );
    return ContextMenuRegion(
      menuBuilder: (_) => _menuItems(context, ref, appFilterValue),
      child: selected ? RecordSelectedRow(child: row) : row,
    );
  }

  List<PopupMenuItem> _menuItems(
    BuildContext context,
    WidgetRef ref,
    String appFilterValue,
  ) {
    final appLocalizations = context.appLocalizations;
    return [
      if (onOnlyApp != null && appFilterValue.isNotEmpty)
        PopupMenuItem(
          glyph: AppGlyphs.filter,
          label: appLocalizations.onlyThisApp,
          onPressed: () => onOnlyApp!(appFilterValue),
        ),
      if (onOnlyHost != null && exchange.host.isNotEmpty)
        PopupMenuItem(
          glyph: AppGlyphs.filter,
          label: appLocalizations.onlyThisDomain,
          onPressed: () => onOnlyHost!(exchange.host),
        ),
      if (exchange.host.isNotEmpty)
        copyMenuItem(
          appLocalizations.copyHost,
          exchange.host,
          section: const PopupMenuSection(),
        ),
      ...mitmExchangeMenuItems(
        context,
        ref,
        url: exchange.url,
        pending: exchange.pending,
        status: exchange.status,
        responseSize: exchange.responseSize,
        modules: modules,
        load: () =>
            ref.read(coreHandlerProvider).api.getMitmExchange(exchange.id),
      ),
    ];
  }
}
