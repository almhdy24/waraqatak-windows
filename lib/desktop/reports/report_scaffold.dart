import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:pdf/pdf.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../localization/report_strings.dart';
import '../../services/access/session_manager.dart';
import '../../services/csv_service.dart';
import '../../utils/format_utils.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/desktop_pdf_preview.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import '../widgets/blocks.dart';
import '../widgets/page_header.dart';
import '../widgets/panels.dart';
import '../widgets/toast.dart';
import 'report_model.dart';
import 'report_pdf.dart';

final _dateFmt = DateFormat('dd/MM/yyyy', 'en_US');

/// Display text of one report value (Western digits, app money format).
String reportText(Object? v, ReportKind kind) {
  if (v == null) return '';
  switch (kind) {
    case ReportKind.money:
      return v is num ? FormatUtils.formatMoney(v) : '$v';
    case ReportKind.number:
      return v is num ? FormatUtils.formatQuantity(v) : '$v';
    case ReportKind.date:
      return v is DateTime ? _dateFmt.format(v) : '$v';
    case ReportKind.text:
      return '$v';
  }
}

/// Grand total of the summable columns over data rows (used when the report
/// does not provide its own totals row).
List<Object?> sumColumns(List<ReportColumn> cols, Iterable<ReportRow> rows) {
  final out = List<Object?>.filled(cols.length, null);
  for (var i = 0; i < cols.length; i++) {
    if (!cols[i].numeric || !cols[i].summable) continue;
    var s = 0.0;
    for (final r in rows) {
      if (r.kind != ReportRowKind.data) continue;
      final v = r.values[i];
      if (v is num) s += v;
    }
    out[i] = s;
  }
  return out;
}

/// Groups data rows by column [by]: a header row per group, then its rows,
/// then a subtotal row. Opening/closing rows keep their place.
List<ReportRow> groupRows(
  List<ReportColumn> cols,
  List<ReportRow> rows,
  int by, {
  Set<String> collapsed = const {},
}) {
  final head = [
    for (final r in rows)
      if (r.kind == ReportRowKind.opening) r,
  ];
  final tail = [
    for (final r in rows)
      if (r.kind == ReportRowKind.closing) r,
  ];
  final groups = <String, List<ReportRow>>{};
  for (final r in rows) {
    if (r.kind != ReportRowKind.data) continue;
    final key = reportText(r.values[by], cols[by].kind);
    (groups[key] ??= []).add(r);
  }
  final out = <ReportRow>[...head];
  for (final e in groups.entries) {
    final label = List<Object?>.filled(cols.length, null);
    label[0] = '${e.key.isEmpty ? '—' : e.key}  (${e.value.length})';
    out.add(ReportRow(label, kind: ReportRowKind.group, groupKey: e.key));
    if (!collapsed.contains(e.key)) out.addAll(e.value);
    final sub = sumColumns(cols, e.value);
    out.add(ReportRow(sub, kind: ReportRowKind.subtotal, groupKey: e.key));
  }
  return out..addAll(tail);
}

/// Every converted report uses this page: parameter bar, KPI strip, the
/// report table with a sticky grand-total footer and a frozen first column,
/// optional chart, export and print.
class ReportScaffold extends StatefulWidget {
  const ReportScaffold({
    super.key,
    required this.spec,
    this.initialFilters,
    this.presetName,
  });
  final ReportSpec spec;

  /// Drill-down from another report (for example an account).
  final Map<String, String>? initialFilters;

  /// A saved preset opened from the report center favourites.
  final String? presetName;

  @override
  State<ReportScaffold> createState() => ReportScaffoldState();
}

class ReportScaffoldState extends State<ReportScaffold> {
  late ReportParams _params = ReportParams(
    ReportRange.of(
      widget.spec.dateIsAsOf ? RangePreset.today : RangePreset.thisMonth,
    ),
  );
  final Map<String, List<(String, String)>> _options = {};
  ReportResult? _result;
  ReportResult? _previous;

  /// Parameters of the result on screen (print and export describe these,
  /// not edits made since).
  ReportParams? _shown;
  bool _loading = false;
  bool _failed = false;
  bool _autoRun = true;
  bool _chart = false;
  bool _compare = false;
  int? _groupBy;
  final Set<String> _collapsed = {};
  late List<int> _order = [
    for (var i = 0; i < widget.spec.columns.length; i++) i,
  ];
  late final Set<int> _hidden = {
    for (final (i, c) in widget.spec.columns.indexed)
      if (!c.visible) i,
  };
  late final List<double> _widths = [
    for (final c in widget.spec.columns) c.width,
  ];
  int? _sortCol;
  bool _sortAsc = true;
  final Set<int> _selected = {};
  int? _current;
  final _focus = FocusNode(debugLabel: 'report-table');
  final _vScroll = ScrollController();
  final _hScroll = ScrollController();
  final _hx = ValueNotifier<double>(0);
  int _ticket = 0;

  ReportSpec get spec => widget.spec;

  /// Row indexes change with sorting, grouping and collapsing.
  void _clearSelection() {
    _selected.clear();
    _current = null;
  }

  ReportResult? get result => _result;

  @override
  void initState() {
    super.initState();
    _hScroll.addListener(() => _hx.value = _hScroll.offset);
    _init();
  }

  Future<void> _init() async {
    var last = await ReportPrefs.last(spec.id, _params);
    if (widget.presetName != null) {
      final presets = await ReportPrefs.presets(spec.id, last);
      last = presets[widget.presetName] ?? last;
    }
    if (widget.initialFilters != null) {
      last = last.copyWith(
        filters: {...last.filters, ...widget.initialFilters!},
      );
    }
    for (final f in spec.filters) {
      try {
        _options[f.id] = await f.options();
      } catch (_) {
        _options[f.id] = const [];
      }
    }
    if (!mounted) return;
    setState(() => _params = last);
    run();
  }

  @override
  void dispose() {
    _focus.dispose();
    _vScroll.dispose();
    _hScroll.dispose();
    _hx.dispose();
    super.dispose();
  }

  bool get _missingRequired => spec.filters.any(
    (f) => f.required && (_params.filters[f.id] ?? '').isEmpty,
  );

  Future<void> run() async {
    if (_missingRequired) {
      setState(() {
        _result = null;
        _loading = false;
        _failed = false;
      });
      return;
    }
    final ticket = ++_ticket;
    setState(() {
      _loading = true;
      _failed = false;
    });
    ReportPrefs.saveLast(spec.id, _params);
    try {
      final r = await spec.load(_params);
      ReportResult? prev;
      if (_compare && spec.comparable) {
        prev = await spec.load(
          _params.copyWith(range: _params.range.previous()),
        );
      }
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _result = r;
        _shown = _params;
        _previous = prev;
        _loading = false;
        _selected.clear();
        _current = null;
      });
    } catch (_) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        _failed = true;
        _result = null;
        _shown = null;
      });
    }
  }

  void _change(ReportParams p) {
    setState(() => _params = p);
    if (_autoRun) run();
  }

  void _reset() => _change(
    ReportParams(
      ReportRange.of(
        spec.dateIsAsOf ? RangePreset.today : RangePreset.thisMonth,
      ),
    ),
  );

  // ------------------------------------------------------------ rows

  List<int> get _visibleCols => [
    for (final i in _order)
      if (!_hidden.contains(i)) i,
  ];

  List<ReportRow> get _displayRows {
    final r = _result;
    if (r == null) return const [];
    var rows = r.rows;
    // Account trees keep their own order.
    final tree = rows.any((x) => x.kind == ReportRowKind.group);
    if (_sortCol != null && !tree) {
      final c = _sortCol!;
      final data = [
        for (final x in rows)
          if (x.kind == ReportRowKind.data) x,
      ];
      data.sort((a, b) {
        final x = a.values[c];
        final y = b.values[c];
        final o = x is num && y is num
            ? x.compareTo(y)
            : x is DateTime && y is DateTime
            ? x.compareTo(y)
            : '${x ?? ''}'.compareTo('${y ?? ''}');
        return _sortAsc ? o : -o;
      });
      rows = [
        for (final x in rows)
          if (x.kind == ReportRowKind.opening) x,
        ...data,
        for (final x in rows)
          if (x.kind == ReportRowKind.closing) x,
      ];
    }
    if (_groupBy != null) {
      return groupRows(spec.columns, rows, _groupBy!, collapsed: _collapsed);
    }
    // Spec-provided groups (account trees) collapse too.
    if (_collapsed.isEmpty) return rows;
    return [
      for (final x in rows)
        if (x.kind != ReportRowKind.data || !_collapsed.contains(x.groupKey)) x,
    ];
  }

  List<Object?> get _totals =>
      _result?.totals ?? sumColumns(spec.columns, _result?.rows ?? const []);

  // ----------------------------------------------------- copy and export

  String _tsv(List<ReportRow> rows) {
    final cols = _visibleCols;
    final lines = [
      cols.map((i) => spec.columns[i].label).join('\t'),
      for (final r in rows)
        cols
            .map((i) => reportText(r.values[i], spec.columns[i].kind))
            .join('\t'),
    ];
    return lines.join('\n');
  }

  List<ReportRow> get _selectedRows {
    final rows = _displayRows;
    return [
      for (final i in _selected.toList()..sort())
        if (i < rows.length) rows[i],
    ];
  }

  Future<void> copySelection() async {
    final all = _displayRows;
    final cur = _current;
    final rows = _selectedRows.isEmpty && cur != null && cur < all.length
        ? [all[cur]]
        : _selectedRows;
    if (rows.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _tsv(rows)));
    if (mounted)
      DesktopToast.show(context, AppLocalizations.of(context).rowsCopied);
  }

  /// CSV with UTF-8 BOM through the app's CSV service (permission checked
  /// there).
  Uint8List csvBytes([List<ReportRow>? only]) {
    final cols = _visibleCols;
    final rows = only ?? [..._displayRows];
    Object? raw(Object? v) => v is DateTime ? _dateFmt.format(v) : v;
    final body = [
      for (final r in rows) [for (final i in cols) raw(r.values[i])],
      if (only == null && _result != null)
        [
          for (final (k, i) in cols.indexed)
            k == 0 && _totals[i] == null
                ? AppLocalizations.of(context).rptGrandTotal
                : _totals[i],
        ],
    ];
    return CsvService.instance.exportReportToCsv(
      headers: [for (final i in cols) spec.columns[i].label],
      rows: body,
    );
  }

  Future<void> exportCsv([List<ReportRow>? only]) async {
    try {
      final bytes = csvBytes(only);
      await FilePicker.saveFile(fileName: '${spec.id}.csv', bytes: bytes);
    } catch (_) {
      if (mounted) {
        DesktopToast.show(
          context,
          AppLocalizations.of(context).rptLoadFailed,
          error: true,
        );
      }
    }
  }

  String _rangeText(AppLocalizations l) {
    final r = (_shown ?? _params).range;
    return spec.dateIsAsOf
        ? '${l.rptAsOf} ${_dateFmt.format(r.to)}'
        : '${l.rptFrom} ${_dateFmt.format(r.from)} ${l.rptTo} ${_dateFmt.format(r.to)}';
  }

  List<String> _filterTexts(AppLocalizations l) => [
    for (final f in spec.filters)
      if (((_shown ?? _params).filters[f.id] ?? '').isNotEmpty)
        '${f.label}: ${_options[f.id]?.where((o) => o.$1 == (_shown ?? _params).filters[f.id]).map((o) => o.$2).firstOrNull ?? (_shown ?? _params).filters[f.id]}',
  ];

  /// The printable form of the current view.
  ReportPrint printData(AppLocalizations l) {
    final cols = _visibleCols;
    String t(ReportRow r, int i) =>
        reportText(r.values[i], spec.columns[i].kind);
    final totals = _totals;
    final user = SessionManager.instance.isMultiUserEnabled
        ? SessionManager.instance.currentUser?.displayName
        : l.singleUser;
    return ReportPrint(
      title: spec.title,
      headers: [for (final i in cols) spec.columns[i].label],
      numeric: [for (final i in cols) spec.columns[i].numeric],
      flex: [for (final i in cols) _widths[i] / 60],
      lines: [
        for (final r in _displayRows)
          PdfLine(
            [for (final i in cols) t(r, i)],
            strong: r.kind != ReportRowKind.data,
            shaded:
                r.kind == ReportRowKind.group ||
                r.kind == ReportRowKind.subtotal,
          ),
      ],
      totals: _result == null
          ? null
          : [
              for (final (k, i) in cols.indexed)
                k == 0 && totals[i] == null
                    ? l.rptGrandTotal
                    : reportText(totals[i], spec.columns[i].kind),
            ],
      rangeText: spec.usesDates ? _rangeText(l) : null,
      filters: _filterTexts(l),
      printedBy: user,
      kpis: [
        for (final k in _result?.kpis ?? const <ReportKpi>[])
          (k.label, reportText(k.value, k.kind)),
      ],
      signatures: spec.signatures,
    );
  }

  Future<void> printPreview() async {
    final l = AppLocalizations.of(context);
    final opts = await showDialog<(bool, PdfPageFormat)>(
      context: context,
      builder: (_) =>
          _PrintOptions(landscape: spec.landscape || _visibleCols.length > 6),
    );
    if (opts == null || !mounted) return;
    try {
      final business = await DatabaseHelper.instance.getFirstBusiness();
      if (business == null || !mounted) return;
      final bytes = await buildReportPdf(
        business: business,
        l: l,
        data: printData(l),
        format: opts.$2,
        landscape: opts.$1,
      );
      await previewForPrinting(bytes, spec.title);
    } catch (_) {
      if (mounted) DesktopToast.show(context, l.rptLoadFailed, error: true);
    }
  }

  // --------------------------------------------------------------- presets

  Future<void> _presetsMenu(BuildContext anchor) async {
    final l = AppLocalizations.of(context);
    final presets = await ReportPrefs.presets(spec.id, _params);
    if (!mounted) return;
    final box = anchor.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(
      Offset(0, box.size.height),
      ancestor: overlay,
    );
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        pos & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(value: '\u0000save', child: Text(l.rptSavePreset)),
        const PopupMenuDivider(),
        if (presets.isEmpty)
          PopupMenuItem(enabled: false, child: Text(l.rptNoPresets)),
        for (final name in presets.keys)
          PopupMenuItem(
            value: name,
            child: Row(
              children: [
                Expanded(child: Text(name)),
                IconButton(
                  tooltip: l.rptDeletePreset,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () {
                    ReportPrefs.deletePreset(spec.id, name);
                    Navigator.pop(context);
                  },
                ),
                IconButton(
                  tooltip: l.rptPin,
                  icon: const Icon(Icons.push_pin_outlined, size: 18),
                  onPressed: () {
                    ReportPrefs.toggleFavorite('${spec.id}|$name');
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
      ],
    );
    if (!mounted || pick == null) return;
    if (pick == '\u0000save') {
      final name = await _askName(l);
      if (name != null && name.trim().isNotEmpty) {
        await ReportPrefs.savePreset(spec.id, name.trim(), _params);
      }
    } else if (presets[pick] != null) {
      _change(presets[pick]!);
    }
  }

  /// Opens a named preset (from the report center favourites).
  Future<void> applyPreset(String name) async {
    final presets = await ReportPrefs.presets(spec.id, _params);
    if (presets[name] != null && mounted) _change(presets[name]!);
  }

  Future<String?> _askName(AppLocalizations l) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => DesktopDialog(
        title: l.rptSavePreset,
        width: 420,
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: Text(l.save),
          ),
        ],
        child: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: l.rptPresetName),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): run,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            printPreview,
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): () =>
            exportCsv(),
      },
      // Short windows (1000x640, large text): the parameters, KPIs and tools
      // scroll in the top part so the table always keeps most of the height.
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _paramBar(context, l),
                    if (_result?.kpis.isNotEmpty == true) _kpiStrip(context, l),
                    if (_result?.notice != null)
                      _banner(
                        context,
                        _result!.notice!,
                        Icons.info_outline,
                        ChipTone.info,
                      ),
                    if (_result?.truncated == true)
                      _banner(
                        context,
                        l.rptTruncated,
                        Icons.warning_amber_rounded,
                      ),
                    _toolRow(context, l),
                  ],
                ),
              ),
            ),
            Expanded(child: _body(context, l)),
          ],
        ),
      ),
    );
  }

  Widget _banner(
    BuildContext context,
    String text,
    IconData icon, [
    ChipTone tone = ChipTone.warning,
  ]) => Container(
    margin: const EdgeInsets.fromLTRB(24, 0, 24, 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: StatusChip.colorFor(context, tone).withValues(alpha: 0.08),
      borderRadius: DesktopTokens.br,
      border: Border.all(
        color: StatusChip.colorFor(context, tone).withValues(alpha: 0.3),
      ),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );

  Widget _paramBar(BuildContext context, AppLocalizations l) {
    final r = _params.range;
    Future<void> pickCustom() async {
      final now = DateTime.now();
      final picked = await AppDatePicker.showRange(
        context: context,
        firstDate: DateTime(now.year - 10),
        lastDate: DateTime(now.year + 1),
        initialDateRange: DateTimeRange(start: r.from, end: r.to),
      );
      if (picked != null) {
        _change(
          _params.copyWith(
            range: ReportRange(
              RangePreset.custom,
              picked.start,
              DateTime(
                picked.end.year,
                picked.end.month,
                picked.end.day,
                23,
                59,
                59,
                999,
              ),
            ),
          ),
        );
      }
    }

    return Container(
      key: const ValueKey('report_params'),
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (spec.usesDates) ...[
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<RangePreset>(
                key: ValueKey('report_range_${r.preset.name}'),
                initialValue: r.preset,
                isExpanded: true,
                isDense: true,
                decoration: InputDecoration(
                  labelText: spec.dateIsAsOf ? l.rptAsOf : l.dashboardPeriod,
                  isDense: true,
                ),
                items: [
                  for (final p in RangePreset.values)
                    DropdownMenuItem(
                      value: p,
                      child: Text(ReportRange.label(l, p)),
                    ),
                ],
                onChanged: (p) {
                  if (p == null) return;
                  if (p == RangePreset.custom) {
                    pickCustom();
                  } else {
                    _change(_params.copyWith(range: ReportRange.of(p)));
                  }
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: pickCustom,
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(
                spec.dateIsAsOf
                    ? _dateFmt.format(r.to)
                    : '${_dateFmt.format(r.from)} – ${_dateFmt.format(r.to)}',
                textDirection: TextDirection.ltr,
              ),
            ),
          ],
          for (final f in spec.filters)
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String>(
                key: ValueKey(
                  'report_filter_${f.id}_${_params.filters[f.id] ?? ''}',
                ),
                initialValue: (_params.filters[f.id] ?? '').isEmpty
                    ? ''
                    : _params.filters[f.id],
                isExpanded: true,
                isDense: true,
                decoration: InputDecoration(labelText: f.label, isDense: true),
                items: [
                  if (!f.required)
                    DropdownMenuItem(value: '', child: Text(l.rptAll)),
                  if (f.required && (_params.filters[f.id] ?? '').isEmpty)
                    const DropdownMenuItem(value: '', child: Text('—')),
                  for (final (v, label)
                      in _options[f.id] ?? const <(String, String)>[])
                    DropdownMenuItem(
                      value: v,
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => _change(
                  _params.copyWith(
                    filters: {..._params.filters, f.id: v ?? ''},
                  ),
                ),
              ),
            ),
          FilledButton.icon(
            key: const ValueKey('report_run'),
            onPressed: run,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(l.rptRun),
          ),
          Tooltip(
            message: withShortcut(l.rptRefresh, 'F5'),
            child: IconButton(
              onPressed: run,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          TextButton(onPressed: _reset, child: Text(l.rptReset)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: _autoRun,
                onChanged: (v) => setState(() => _autoRun = v ?? true),
              ),
              Text(l.rptAutoRun),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpiStrip(BuildContext context, AppLocalizations l) {
    final prev = {
      for (final k in _previous?.kpis ?? const <ReportKpi>[]) k.label: k.value,
    };
    return Padding(
      key: const ValueKey('report_kpis'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final kpis = _result!.kpis.take(5).toList();
          final cols = math.max(
            1,
            math.min(kpis.length, (box.maxWidth / 200).floor()),
          );
          final w = (box.maxWidth - 12 * (cols - 1)) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final k in kpis)
                SizedBox(
                  width: w,
                  child: StatCard(
                    label: k.label,
                    value: reportText(k.value, k.kind),
                    note: _compare && prev[k.label] != null
                        ? _delta(prev[k.label]!, k.value)
                        : null,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String _delta(double before, double now) {
    final d = now - before;
    final sign = d >= 0 ? '+' : '';
    final pct = before == 0
        ? ''
        : '  ($sign${FormatUtils.formatDecimal(d / before.abs() * 100, decimals: 1)}%)';
    return '$sign${FormatUtils.formatMoney(d)}$pct';
  }

  Widget _toolRow(BuildContext context, AppLocalizations l) {
    final groupable = [
      for (final (i, c) in spec.columns.indexed)
        if (c.groupable) i,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (groupable.isNotEmpty)
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<int>(
                key: ValueKey('report_group_by_${_groupBy ?? -1}'),
                initialValue: _groupBy ?? -1,
                isExpanded: true,
                isDense: true,
                decoration: InputDecoration(
                  labelText: l.rptGroupBy,
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: -1, child: Text(l.rptNoGrouping)),
                  for (final i in groupable)
                    DropdownMenuItem(
                      value: i,
                      child: Text(spec.columns[i].label),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _groupBy = v == null || v < 0 ? null : v;
                  _collapsed.clear();
                  _clearSelection();
                }),
              ),
            ),
          PopupMenuButton<int>(
            tooltip: l.rptColumns,
            itemBuilder: (_) => [
              for (final (i, c) in spec.columns.indexed)
                CheckedPopupMenuItem(
                  value: i,
                  checked: !_hidden.contains(i),
                  enabled: i != 0,
                  child: Text(c.label),
                ),
            ],
            onSelected: (i) => setState(() {
              if (!_hidden.remove(i)) _hidden.add(i);
            }),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.view_column_outlined, size: 18),
                  const SizedBox(width: 4),
                  Text(l.rptColumns),
                ],
              ),
            ),
          ),
          if (_result?.chart.isNotEmpty == true)
            FilterChip(
              key: const ValueKey('report_chart_toggle'),
              avatar: const Icon(Icons.bar_chart_rounded, size: 18),
              label: Text(l.rptChart),
              selected: _chart,
              onSelected: (v) => setState(() => _chart = v),
            ),
          if (spec.comparable)
            FilterChip(
              key: const ValueKey('report_compare'),
              label: Text(l.rptCompare),
              selected: _compare,
              onSelected: (v) {
                setState(() => _compare = v);
                run();
              },
            ),
          Builder(
            builder: (b) => TextButton.icon(
              key: const ValueKey('report_presets'),
              onPressed: () => _presetsMenu(b),
              icon: const Icon(Icons.bookmarks_outlined, size: 18),
              label: Text(l.rptPresets),
            ),
          ),
          Tooltip(
            message: withShortcut(l.rptExportCsv, 'Ctrl+E'),
            child: OutlinedButton.icon(
              key: const ValueKey('report_export'),
              onPressed: _result == null ? null : () => exportCsv(),
              icon: const Icon(Icons.table_view_outlined, size: 18),
              label: Text(l.rptExportCsv),
            ),
          ),
          Tooltip(
            message: withShortcut(l.rptPrint, 'Ctrl+P'),
            child: OutlinedButton.icon(
              key: const ValueKey('report_print'),
              onPressed: _result == null ? null : printPreview,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: Text(l.rptPrint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l) {
    if (_loading && _result == null) return const Skeleton(rows: 10);
    if (_failed) return ErrorState(message: l.rptLoadFailed, onRetry: run);
    if (_missingRequired) {
      return EmptyState(icon: Icons.tune_rounded, title: l.rptChooseFirst);
    }
    final r = _result;
    if (r == null) return const Skeleton(rows: 10);
    if (r.rows.isEmpty) {
      return EmptyState(
        icon: Icons.inbox_outlined,
        title: l.rptEmpty,
        message: l.rptEmptyHint,
        actionLabel: spec.usesDates ? l.rptChangeDates : null,
        onAction: spec.usesDates
            ? () => _change(
                _params.copyWith(range: ReportRange.of(RangePreset.thisYear)),
              )
            : null,
      );
    }
    final table = Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: DesktopTokens.borderOf(context)),
          borderRadius: DesktopTokens.br,
        ),
        child: ClipRRect(
          borderRadius: DesktopTokens.br,
          child: _grid(context, l),
        ),
      ),
    );
    if (!_chart || r.chart.isEmpty) return table;
    // UX-3: on short windows (911x512) the chart gives way to the table.
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxHeight < 360) {
          // The chart is on but does not fit: say so instead of a toggle
          // that seems to do nothing.
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: NoticeBar(
                  key: const ValueKey('report_chart_no_room'),
                  message: l.rptChartNeedsRoom,
                ),
              ),
              Expanded(child: table),
            ],
          );
        }
        return Column(
          children: [
            SizedBox(
              height: math.min(180.0, box.maxHeight * 0.4),
              child: ReportBarChart(points: r.chart),
            ),
            Expanded(child: table),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------- grid

  static const _rowH = 34.0;

  Widget _grid(BuildContext context, AppLocalizations l) {
    final cs = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final cols = _visibleCols;
    final rows = _displayRows;
    final first = cols.first;
    final rest = cols.skip(1).toList();
    final restW = rest.fold<double>(0, (s, i) => s + _widths[i]);
    final tabular = DesktopTokens.tableText(
      context,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    Widget cellText(ReportRow r, int i, {bool strong = false}) {
      final c = spec.columns[i];
      final v = r.values[i];
      final neg = c.numeric && v is num && v < 0;
      return Text(
        reportText(v, c.kind),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: c.numeric ? TextAlign.end : TextAlign.start,
        textDirection: c.numeric ? TextDirection.ltr : null,
        style: tabular.copyWith(
          color: neg ? cs.error : null,
          fontWeight: strong ? FontWeight.w700 : null,
        ),
      );
    }

    Widget cellBox(double w, Widget child, {bool numeric = false}) => SizedBox(
      width: w,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Align(
          alignment: numeric
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: child,
        ),
      ),
    );

    // The scrolling (non-frozen) part of one line.
    Widget sliding(Widget child) => Expanded(
      child: ClipRect(
        child: ValueListenableBuilder<double>(
          valueListenable: _hx,
          builder: (_, x, c) =>
              Transform.translate(offset: Offset(rtl ? x : -x, 0), child: c),
          child: OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            minWidth: restW,
            maxWidth: restW,
            child: child,
          ),
        ),
      ),
    );

    Widget headerCell(int i) {
      final c = spec.columns[i];
      return GestureDetector(
        onSecondaryTapUp: (e) => _columnMenu(i, e.globalPosition),
        child: InkWell(
          onTap: () => setState(() {
            _sortAsc = _sortCol == i ? !_sortAsc : true;
            _sortCol = i;
            _clearSelection();
          }),
          child: cellBox(
            _widths[i],
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    c.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DesktopTokens.tableHeader(context),
                  ),
                ),
                if (_sortCol == i)
                  Icon(
                    _sortAsc ? Icons.arrow_upward : Icons.arrow_downward,
                    size: 14,
                    color: cs.primary,
                  ),
                MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(() {
                      _widths[i] =
                          (_widths[i] + (rtl ? -d.delta.dx : d.delta.dx)).clamp(
                            60,
                            600,
                          );
                    }),
                    child: const SizedBox(width: 8, height: 24),
                  ),
                ),
              ],
            ),
            numeric: c.numeric,
          ),
        ),
      );
    }

    final header = Container(
      height: DensityMetrics.of(context).header,
      color: cs.surfaceContainerLow,
      child: Row(
        children: [
          headerCell(first),
          sliding(Row(children: [for (final i in rest) headerCell(i)])),
        ],
      ),
    );

    Widget line(BuildContext ctx, int idx) {
      final r = rows[idx];
      final strong = r.kind != ReportRowKind.data;
      final selected = _selected.contains(idx);
      final current = _current == idx && _focus.hasFocus;
      final shade = switch (r.kind) {
        ReportRowKind.group => cs.surfaceContainerHigh,
        ReportRowKind.subtotal ||
        ReportRowKind.opening ||
        ReportRowKind.closing => cs.surfaceContainerLow,
        ReportRowKind.data =>
          selected ? DesktopTokens.selectedOf(ctx) : cs.surface,
      };
      Widget firstCell;
      if (r.kind == ReportRowKind.group) {
        final open = !_collapsed.contains(r.groupKey);
        firstCell = InkWell(
          onTap: () => setState(() {
            if (!_collapsed.remove(r.groupKey)) {
              _collapsed.add(r.groupKey ?? '');
            }
            _clearSelection();
          }),
          child: cellBox(
            _widths[first],
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  open
                      ? Icons.expand_more_rounded
                      : (rtl ? Icons.chevron_left : Icons.chevron_right),
                  size: 18,
                ),
                Flexible(child: cellText(r, first, strong: true)),
              ],
            ),
          ),
        );
      } else if (r.kind == ReportRowKind.subtotal) {
        firstCell = cellBox(
          _widths[first],
          Text(
            r.values[first] is String ? '${r.values[first]}' : l.rptSubtotal,
            style: tabular.copyWith(fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      } else {
        final open = r.onOpen;
        firstCell = cellBox(
          _widths[first],
          Padding(
            padding: EdgeInsetsDirectional.only(start: 14.0 * r.depth),
            child: open == null
                ? cellText(r, first, strong: strong)
                : InkWell(
                    onTap: () => open(ctx),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: cs.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: cs.primary.withValues(alpha: 0.4),
                      ),
                      child: Text(
                        reportText(r.values[first], spec.columns[first].kind),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tabular.copyWith(
                          color: cs.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
          ),
          numeric: spec.columns[first].numeric,
        );
      }
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          setState(() {
            final ctrl = HardwareKeyboard.instance.isControlPressed;
            if (!ctrl) _selected.clear();
            if (!_selected.remove(idx)) _selected.add(idx);
            _current = idx;
          });
        },
        onDoubleTap: r.onOpen == null ? null : () => r.onOpen!(ctx),
        onSecondaryTapUp: (e) => _rowMenu(ctx, idx, e.globalPosition),
        child: Container(
          decoration: BoxDecoration(
            color: shade,
            border: Border(
              bottom: BorderSide(
                color: DesktopTokens.borderOf(ctx).withValues(alpha: 0.6),
              ),
            ),
          ),
          foregroundDecoration: current
              ? BoxDecoration(border: Border.all(color: cs.primary, width: 1.5))
              : null,
          child: Row(
            children: [
              firstCell,
              sliding(
                Row(
                  children: [
                    for (final i in rest)
                      cellBox(
                        _widths[i],
                        cellText(r, i, strong: strong),
                        numeric: spec.columns[i].numeric,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final totals = _totals;
    final footer = Container(
      key: const ValueKey('report_grand_total'),
      height: DensityMetrics.of(context).header,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        border: Border(top: BorderSide(color: DesktopTokens.borderOf(context))),
      ),
      child: Row(
        children: [
          cellBox(
            _widths[first],
            Text(
              totals[first] is String ? '${totals[first]}' : l.rptGrandTotal,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tabular.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          sliding(
            Row(
              children: [
                for (final i in rest)
                  cellBox(
                    _widths[i],
                    cellText(ReportRow(totals), i, strong: true),
                    numeric: spec.columns[i].numeric,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final scrollW = math.max(0.0, box.maxWidth - _widths[first]);
        return Focus(
          focusNode: _focus,
          onFocusChange: (_) => setState(() {}),
          onKeyEvent: (_, e) => _key(e, rows),
          child: Column(
            children: [
              header,
              Expanded(
                child: Scrollbar(
                  controller: _vScroll,
                  thumbVisibility: true,
                  child: ListView.builder(
                    key: const ValueKey('report_rows'),
                    controller: _vScroll,
                    itemExtent: _rowH,
                    itemCount: rows.length,
                    itemBuilder: line,
                  ),
                ),
              ),
              footer,
              if (restW > scrollW)
                Row(
                  children: [
                    SizedBox(width: _widths[first]),
                    Expanded(
                      child: Scrollbar(
                        controller: _hScroll,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _hScroll,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(width: restW, height: 12),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  KeyEventResult _key(KeyEvent e, List<ReportRow> rows) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent)
      return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    void move(int d) {
      if (rows.isEmpty) return;
      setState(() {
        _current = ((_current ?? -1) + d).clamp(0, rows.length - 1);
        _selected
          ..clear()
          ..add(_current!);
      });
      if (_vScroll.hasClients) {
        final top = _current! * _rowH;
        final p = _vScroll.position;
        if (top < p.pixels) _vScroll.jumpTo(top);
        if (top + _rowH > p.pixels + p.viewportDimension) {
          _vScroll.jumpTo(
            math.min(p.maxScrollExtent, top + _rowH - p.viewportDimension),
          );
        }
      }
    }

    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        move(1);
      case LogicalKeyboardKey.arrowUp:
        move(-1);
      case LogicalKeyboardKey.pageDown:
        move(15);
      case LogicalKeyboardKey.pageUp:
        move(-15);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        final c = _current;
        if (c == null || c >= rows.length || rows[c].onOpen == null) {
          return KeyEventResult.ignored;
        }
        rows[c].onOpen!(context);
      case LogicalKeyboardKey.keyC when ctrl:
        copySelection();
      case LogicalKeyboardKey.keyA when ctrl:
        setState(
          () => _selected
            ..clear()
            ..addAll([for (var i = 0; i < rows.length; i++) i]),
        );
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _columnMenu(int i, Offset at) async {
    final l = AppLocalizations.of(context);
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final p = overlay.globalToLocal(at);
    final pos = _order.indexOf(i);
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        p & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        if (pos > 1) PopupMenuItem(value: 'start', child: Text(l.rptMoveStart)),
        if (pos > 0 && pos < _order.length - 1)
          PopupMenuItem(value: 'end', child: Text(l.rptMoveEnd)),
        if (pos > 0) PopupMenuItem(value: 'hide', child: Text(l.rptHideColumn)),
        if (spec.columns[i].groupable)
          PopupMenuItem(
            value: 'group',
            child: Text('${l.rptGroupBy}: ${spec.columns[i].label}'),
          ),
      ],
    );
    if (pick == null || !mounted) return;
    setState(() {
      switch (pick) {
        case 'start':
          _order
            ..removeAt(pos)
            ..insert(pos - 1, i);
        case 'end':
          _order
            ..removeAt(pos)
            ..insert(pos + 1, i);
        case 'hide':
          _hidden.add(i);
        case 'group':
          _groupBy = i;
          _collapsed.clear();
          _clearSelection();
      }
      _order = List.of(_order);
    });
  }

  Future<void> _rowMenu(BuildContext ctx, int idx, Offset at) async {
    final l = AppLocalizations.of(context);
    final rows = _displayRows;
    if (idx >= rows.length) return;
    final r = rows[idx];
    if (!_selected.contains(idx)) {
      setState(() {
        _selected
          ..clear()
          ..add(idx);
        _current = idx;
      });
    }
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final p = overlay.globalToLocal(at);
    // Which cell was clicked: walk the visible columns by width.
    final box = context.findRenderObject() as RenderBox?;
    String cellValue = '';
    if (box != null) {
      final local = box.globalToLocal(at);
      final rtl = Directionality.of(context) == TextDirection.rtl;
      var x = rtl ? box.size.width - local.dx - 24 : local.dx - 24;
      final cols = _visibleCols;
      var hit = cols.first;
      if (x > _widths[cols.first]) {
        x = x - _widths[cols.first] + _hx.value;
        hit = cols.last;
        for (final i in cols.skip(1)) {
          if (x < _widths[i]) {
            hit = i;
            break;
          }
          x -= _widths[i];
        }
      }
      cellValue = reportText(r.values[hit], spec.columns[hit].kind);
    }
    final pick = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        p & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        if (r.onOpen != null)
          PopupMenuItem(value: 'open', child: Text(l.rptOpen)),
        PopupMenuItem(value: 'cell', child: Text(l.rptCopyCell)),
        PopupMenuItem(value: 'row', child: Text(l.rptCopyRow)),
        PopupMenuItem(value: 'export', child: Text(l.rptExportSelection)),
      ],
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'open':
        if (ctx.mounted) r.onOpen?.call(ctx);
      case 'cell':
        await Clipboard.setData(ClipboardData(text: cellValue));
      case 'row':
        await Clipboard.setData(ClipboardData(text: _tsv([r])));
      case 'export':
        await exportCsv(_selectedRows);
    }
  }
}

class _PrintOptions extends StatefulWidget {
  const _PrintOptions({required this.landscape});
  final bool landscape;
  @override
  State<_PrintOptions> createState() => _PrintOptionsState();
}

class _PrintOptionsState extends State<_PrintOptions> {
  late bool _landscape = widget.landscape;
  String _paper = 'A4';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    const papers = {
      'A4': PdfPageFormat.a4,
      'A3': PdfPageFormat.a3,
      'A5': PdfPageFormat.a5,
      'Letter': PdfPageFormat.letter,
    };
    return DesktopDialog(
      key: const ValueKey('report_print_options'),
      title: l.rptPrint,
      icon: Icons.print_outlined,
      width: 440,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () =>
              Navigator.pop(context, (_landscape, papers[_paper]!)),
          child: Text(l.rptPrint),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(l.rptPortrait),
                icon: const Icon(Icons.crop_portrait),
              ),
              ButtonSegment(
                value: true,
                label: Text(l.rptLandscape),
                icon: const Icon(Icons.crop_landscape),
              ),
            ],
            selected: {_landscape},
            onSelectionChanged: (s) => setState(() => _landscape = s.first),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _paper,
            decoration: const InputDecoration(
              labelText: 'A4 / A3 / A5 / Letter',
            ),
            items: [
              for (final p in papers.keys)
                DropdownMenuItem(value: p, child: Text(p)),
            ],
            onChanged: (v) => setState(() => _paper = v ?? 'A4'),
          ),
        ],
      ),
    );
  }
}

/// Simple horizontal bar chart in the brand colour (top values).
class ReportBarChart extends StatelessWidget {
  const ReportBarChart({super.key, required this.points});
  final List<(String, double)> points;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top =
        (points.toList()..sort((a, b) => b.$2.abs().compareTo(a.$2.abs())))
            .take(8)
            .toList();
    final max = top.fold<double>(0, (m, p) => math.max(m, p.$2.abs()));
    return Padding(
      key: const ValueKey('report_chart'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: DesktopCard(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, box) => Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final (label, v) in top)
                Row(
                  children: [
                    SizedBox(
                      width: 160,
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: max == 0
                              ? 0
                              : (v.abs() / max).clamp(0.0, 1.0),
                          child: Container(
                            height: 12,
                            decoration: BoxDecoration(
                              color: v < 0 ? cs.error : DesktopTokens.primary,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: Text(
                        FormatUtils.formatMoney(v),
                        textAlign: TextAlign.end,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
