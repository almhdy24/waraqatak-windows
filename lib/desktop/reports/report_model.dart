import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../localization/app_localizations.dart';
import '../../localization/report_strings.dart';
import '../../services/feature_access.dart';

/// How a report column is shown, exported and summed.
enum ReportKind { text, money, number, date }

class ReportColumn {
  const ReportColumn(
    this.id,
    this.label, {
    this.kind = ReportKind.text,
    this.width = 140,
    this.visible = true,
    this.groupable = false,
    this.summable = true,
  });

  final String id;
  final String label;
  final ReportKind kind;
  final double width;
  final bool visible;

  /// Offered in "group by".
  final bool groupable;

  /// Money/number column that gets group subtotals and the grand total.
  final bool summable;

  bool get numeric => kind == ReportKind.money || kind == ReportKind.number;
}

enum ReportRowKind { data, group, subtotal, opening, closing }

class ReportRow {
  const ReportRow(
    this.values, {
    this.kind = ReportRowKind.data,
    this.onOpen,
    this.depth = 0,
    this.groupKey,
  });

  /// One value per column, in [ReportSpec.columns] order. Numbers stay
  /// numbers (sorting, totals, export); dates stay [DateTime].
  final List<Object?> values;
  final ReportRowKind kind;

  /// Drill-down: opens the document, contact, product or ledger behind it.
  final void Function(BuildContext context)? onOpen;
  final int depth;

  /// Rows sharing a key collapse under a [ReportRowKind.group] row.
  final String? groupKey;
}

/// One KPI figure, always taken from the report's own totals.
class ReportKpi {
  const ReportKpi(this.label, this.value, {this.kind = ReportKind.money});
  final String label;
  final double value;
  final ReportKind kind;
}

class ReportResult {
  const ReportResult({
    required this.rows,
    this.totals,
    this.kpis = const [],
    this.notice,
    this.truncated = false,
    this.chart = const [],
  });

  final List<ReportRow> rows;

  /// Grand total row (null = sum of the summable columns of data rows).
  final List<Object?>? totals;
  final List<ReportKpi> kpis;
  final String? notice;
  final bool truncated;

  /// Label/value pairs for the optional chart panel.
  final List<(String, double)> chart;
}

/// A filter the underlying report already supports.
class ReportFilter {
  const ReportFilter(
    this.id,
    this.label,
    this.options, {
    this.required = false,
  });
  final String id;
  final String label;

  /// value -> label, loaded once when the report opens.
  final Future<List<(String, String)>> Function() options;
  final bool required;
}

enum RangePreset {
  today,
  yesterday,
  thisWeek,
  thisMonth,
  lastMonth,
  thisQuarter,
  thisYear,
  custom,
}

/// Date range with the presets of the parameter bar.
class ReportRange {
  const ReportRange(this.preset, this.from, this.to);
  final RangePreset preset;
  final DateTime from;
  final DateTime to;

  static DateTime _end(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  factory ReportRange.of(RangePreset p, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    switch (p) {
      case RangePreset.today:
        return ReportRange(p, today, _end(today));
      case RangePreset.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return ReportRange(p, y, _end(y));
      case RangePreset.thisWeek:
        // Saturday-based week, as the app's own filter.
        final start = today.subtract(Duration(days: (n.weekday + 1) % 7));
        return ReportRange(p, start, _end(today));
      case RangePreset.thisMonth:
        return ReportRange(p, DateTime(n.year, n.month), _end(today));
      case RangePreset.lastMonth:
        final start = DateTime(n.year, n.month - 1);
        final end = DateTime(n.year, n.month).subtract(const Duration(days: 1));
        return ReportRange(p, start, _end(end));
      case RangePreset.thisQuarter:
        final q = ((n.month - 1) ~/ 3) * 3 + 1;
        return ReportRange(p, DateTime(n.year, q), _end(today));
      case RangePreset.thisYear:
        return ReportRange(p, DateTime(n.year), _end(today));
      case RangePreset.custom:
        return ReportRange(p, DateTime(n.year, n.month), _end(today));
    }
  }

  /// The same length immediately before this range (compare toggle).
  ReportRange previous() {
    final days = to.difference(from).inDays + 1;
    final pTo = from.subtract(const Duration(milliseconds: 1));
    final pFrom = DateTime(from.year, from.month, from.day - days);
    return ReportRange(RangePreset.custom, pFrom, pTo);
  }

  Map<String, Object> toJson() => {
    'p': preset.name,
    'f': from.toIso8601String(),
    't': to.toIso8601String(),
  };

  static ReportRange fromJson(Object? j) {
    if (j is! Map) return ReportRange.of(RangePreset.thisMonth);
    final p = RangePreset.values.firstWhere(
      (e) => e.name == j['p'],
      orElse: () => RangePreset.thisMonth,
    );
    if (p != RangePreset.custom) return ReportRange.of(p);
    final f = DateTime.tryParse('${j['f']}');
    final t = DateTime.tryParse('${j['t']}');
    if (f == null || t == null) return ReportRange.of(RangePreset.thisMonth);
    return ReportRange(p, f, t);
  }

  static String label(AppLocalizations l, RangePreset p) => switch (p) {
    RangePreset.today => l.today,
    RangePreset.yesterday => l.yesterday,
    RangePreset.thisWeek => l.thisWeek,
    RangePreset.thisMonth => l.thisMonth,
    RangePreset.lastMonth => l.lastMonth,
    RangePreset.thisQuarter => l.rptThisQuarter,
    RangePreset.thisYear => l.thisYear,
    RangePreset.custom => l.customRange,
  };
}

class ReportParams {
  const ReportParams(this.range, [this.filters = const {}]);
  final ReportRange range;
  final Map<String, String> filters;

  ReportParams copyWith({ReportRange? range, Map<String, String>? filters}) =>
      ReportParams(range ?? this.range, filters ?? this.filters);

  String encode() => jsonEncode({'r': range.toJson(), 'f': filters});

  static ReportParams decode(String? s, ReportParams fallback) {
    if (s == null) return fallback;
    try {
      final j = jsonDecode(s) as Map;
      return ReportParams(
        ReportRange.fromJson(j['r']),
        Map<String, String>.from(j['f'] as Map? ?? const {}),
      );
    } catch (_) {
      return fallback;
    }
  }
}

enum ReportCategory { sales, purchases, parties, stock, accounting, cash, tax }

/// A report converted to the desktop layout. [load] calls the report's
/// existing service function; it never computes new accounting figures.
class ReportSpec {
  const ReportSpec({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.category,
    required this.columns,
    required this.load,
    this.usesDates = true,
    this.dateIsAsOf = false,
    this.filters = const [],
    this.comparable = false,
    this.landscape = false,
    this.signatures = false,
    this.accessType,
    this.pro,
    this.permission,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final ReportCategory category;
  final List<ReportColumn> columns;
  final Future<ReportResult> Function(ReportParams params) load;
  final bool usesDates;

  /// Only the end date matters (aging "as of").
  final bool dateIsAsOf;
  final List<ReportFilter> filters;

  /// KPIs can be compared with the previous period (same query run twice).
  final bool comparable;
  final bool landscape;

  /// Signature lines on the printout (financial statements).
  final bool signatures;

  /// Screen type whose access policy applies (the old report screen).
  final Type? accessType;
  final Feature? pro;
  final String? permission;
}

/// Remembered parameters, named presets, favourites and recents.
class ReportPrefs {
  ReportPrefs._();

  static Future<SharedPreferences?> _p() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<ReportParams> last(String id, ReportParams fallback) async =>
      ReportParams.decode((await _p())?.getString('rpt.last.$id'), fallback);

  static Future<void> saveLast(String id, ReportParams p) async =>
      (await _p())?.setString('rpt.last.$id', p.encode());

  static Future<Map<String, ReportParams>> presets(
    String id,
    ReportParams fallback,
  ) async {
    final raw = (await _p())?.getString('rpt.presets.$id');
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map;
      return {
        for (final e in m.entries)
          '${e.key}': ReportParams.decode('${e.value}', fallback),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> savePreset(String id, String name, ReportParams p) async {
    final prefs = await _p();
    if (prefs == null) return;
    Map m = {};
    try {
      m = jsonDecode(prefs.getString('rpt.presets.$id') ?? '{}') as Map;
    } catch (_) {}
    m[name] = p.encode();
    await prefs.setString('rpt.presets.$id', jsonEncode(m));
  }

  static Future<void> deletePreset(String id, String name) async {
    final prefs = await _p();
    if (prefs == null) return;
    try {
      final m = jsonDecode(prefs.getString('rpt.presets.$id') ?? '{}') as Map;
      m.remove(name);
      await prefs.setString('rpt.presets.$id', jsonEncode(m));
    } catch (_) {}
  }

  static Future<List<String>> _list(String key) async =>
      (await _p())?.getStringList(key) ?? const [];

  static Future<List<String>> favorites() => _list('rpt.favorites');
  static Future<List<String>> recents() => _list('rpt.recents');

  static Future<void> toggleFavorite(String key) async {
    final prefs = await _p();
    if (prefs == null) return;
    final l = List.of(prefs.getStringList('rpt.favorites') ?? const <String>[]);
    if (!l.remove(key)) l.insert(0, key);
    await prefs.setStringList('rpt.favorites', l);
  }

  static Future<void> touch(String key) async {
    final prefs = await _p();
    if (prefs == null) return;
    final l = List.of(prefs.getStringList('rpt.recents') ?? const <String>[])
      ..remove(key)
      ..insert(0, key);
    await prefs.setStringList('rpt.recents', l.take(8).toList());
  }
}
