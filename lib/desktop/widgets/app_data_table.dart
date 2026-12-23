import 'dart:typed_data';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../services/csv_service.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import 'toast.dart';

/// One column of an [AppDataTable].
class TableColumnSpec<T> {
  const TableColumnSpec({
    required this.label,
    required this.text,
    this.sortValue,
    this.cell,
    this.width = 160,
    this.numeric = false,
    this.sortable = true,
  });

  final String label;

  /// Display text, also used for copy-to-clipboard and tooltips.
  final String Function(T row) text;

  /// Sort key; numbers sort numerically. Defaults to [text].
  final Object Function(T row)? sortValue;

  /// Optional custom cell (badges, chips). [text] is still used for copy.
  final Widget Function(BuildContext context, T row)? cell;
  final double width;
  final bool numeric;
  final bool sortable;
}

enum TableDensity { comfortable, compact }

/// The shared row density, remembered across runs.
class TableDensityController extends ValueNotifier<TableDensity> {
  TableDensityController._() : super(TableDensity.comfortable) {
    _load();
  }
  static final instance = TableDensityController._();
  static const _key = 'desktop_table_density';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_key) == 'compact') value = TableDensity.compact;
    } catch (_) {
      // Preferences unavailable: keep the default.
    }
  }

  Future<void> toggle() async {
    value = value == TableDensity.compact
        ? TableDensity.comfortable
        : TableDensity.compact;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {
      // Not remembered this time; the table still switches.
    }
  }
}

/// Desktop data table: sticky header, sortable and resizable columns, row
/// hover, checkbox selection with bulk actions, right-click menu, keyboard
/// navigation, density toggle and fixed-height virtualised rows (smooth with
/// tens of thousands of rows).
class AppDataTable<T> extends StatefulWidget {
  const AppDataTable({
    super.key,
    required this.rows,
    required this.columns,
    this.onOpen,
    this.actions,
    this.bulkActions,
    this.rowKey,
    this.isActive,
    this.rowBadge,
    this.onSort,
    this.sortedBy,
    this.ascending = true,
    this.loadMore,
    this.compact,
    this.selectable = true,
    this.storageKey,
    this.emptyBuilder,
    this.showFooter = true,
    this.onOpenInTab,
  });

  /// Ctrl+click or middle-click: open the row in a new workspace tab.
  /// Falls back to [onOpen] when null.
  final void Function(T row)? onOpenInTab;

  final List<T> rows;
  final List<TableColumnSpec<T>> columns;

  /// Click, double click or Enter on a row.
  final void Function(T row)? onOpen;

  /// Right-click / Shift+F10 menu items for a row.
  final Map<String, VoidCallback> Function(T row)? actions;

  /// Extra buttons shown while rows are selected.
  final Map<String, void Function(List<T> rows)>? bulkActions;
  final Object Function(T row)? rowKey;
  final bool Function(T row)? isActive;

  /// Small mark shown before the first cell (for example a sync conflict).
  final Widget? Function(BuildContext context, T row)? rowBadge;

  /// When set, sorting is done by the caller (server-side order).
  final void Function(int column, bool ascending)? onSort;
  final int? sortedBy;
  final bool ascending;
  final VoidCallback? loadMore;

  /// Used when the table gets less than 540 px (narrow side panes).
  final WidgetBuilder? compact;
  final bool selectable;

  /// Remembers column widths for this table during the session.
  final String? storageKey;
  final WidgetBuilder? emptyBuilder;
  final bool showFooter;

  @override
  State<AppDataTable<T>> createState() => AppDataTableState<T>();
}

class AppDataTableState<T> extends State<AppDataTable<T>> {
  static final Map<String, List<double>> _savedWidths = {};

  final _scroll = ScrollController();
  final _hScroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'AppDataTable');
  final _hover = ValueNotifier<int?>(null);

  /// Column under the mouse, for "copy value" in the row menu.
  int? _hoverColumn;
  final Set<Object> _selected = {};
  late List<double> _widths;
  int? _column;
  bool _ascending = true;
  int? _current;
  List<T>? _sortedCache;
  Object? _sortedFor;

  @override
  void initState() {
    super.initState();
    _widths = _initialWidths();
    _loadWidths();
  }

  /// Column widths are remembered across runs per table.
  Future<void> _loadWidths() async {
    final key = widget.storageKey;
    if (key == null || _savedWidths.containsKey(key)) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getStringList(
        'table_widths_$key',
      );
      final w = raw?.map(double.tryParse).toList();
      if (w == null || w.length != widget.columns.length || w.contains(null)) {
        return;
      }
      if (!mounted) return;
      setState(() {
        _widths = [for (final x in w) x!];
        _savedWidths[key] = List.of(_widths);
      });
    } catch (_) {
      // Default widths.
    }
  }

  void _saveWidths() {
    final key = widget.storageKey;
    if (key == null) return;
    _savedWidths[key] = List.of(_widths);
    SharedPreferences.getInstance()
        .then(
          (p) => p.setStringList('table_widths_$key', [
            for (final w in _widths) '$w',
          ]),
        )
        .catchError((_) => false);
  }

  List<double> _initialWidths() {
    final saved = widget.storageKey == null
        ? null
        : _savedWidths[widget.storageKey];
    if (saved != null && saved.length == widget.columns.length) {
      return List.of(saved);
    }
    return [for (final c in widget.columns) c.width];
  }

  @override
  void didUpdateWidget(covariant AppDataTable<T> old) {
    super.didUpdateWidget(old);
    if (old.columns.length != widget.columns.length) {
      _widths = _initialWidths();
    }
    if (!identical(old.rows, widget.rows)) {
      _sortedCache = null;
      final keys = {for (final r in widget.rows) _keyOf(r)};
      _selected.retainWhere(keys.contains);
      if (_current != null && _current! >= widget.rows.length) _current = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _hScroll.dispose();
    _focus.dispose();
    _hover.dispose();
    super.dispose();
  }

  Object _keyOf(T row) => widget.rowKey?.call(row) ?? row as Object;

  List<T> get _rows {
    if (widget.onSort != null || _column == null) return widget.rows;
    final tag = (widget.rows, _column, _ascending);
    if (_sortedCache != null && _sortedFor == tag) return _sortedCache!;
    final col = widget.columns[_column!];
    Object key(T r) => col.sortValue?.call(r) ?? col.text(r);
    final out = widget.rows.toList()
      ..sort((a, b) {
        final x = key(a);
        final y = key(b);
        final r = x is num && y is num
            ? x.compareTo(y)
            : x.toString().toLowerCase().compareTo(y.toString().toLowerCase());
        return _ascending ? r : -r;
      });
    _sortedFor = tag;
    return _sortedCache = out;
  }

  int? get _sortColumn => widget.onSort != null ? widget.sortedBy : _column;
  bool get _sortAscending =>
      widget.onSort != null ? widget.ascending : _ascending;

  void _sort(int i) {
    if (!widget.columns[i].sortable) return;
    final asc = _sortColumn != i || !_sortAscending;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (widget.onSort != null) {
      widget.onSort!(i, asc);
    } else {
      setState(() {
        _column = i;
        _ascending = asc;
      });
    }
  }

  /// Table row height: the table's own density inside the window density
  /// (UX-3: 28-32 px rows on small laptop windows).
  double get _rowHeight {
    final small = DesktopDensity.compactOf(context);
    final tight = TableDensityController.instance.value == TableDensity.compact;
    return small
        ? (tight ? 28 : 32)
        : (tight ? DesktopTokens.rowCompact : DesktopTokens.rowComfortable);
  }

  void _open(T row) => widget.onOpen?.call(row);

  void _toggle(T row) => setState(() {
    final k = _keyOf(row);
    if (!_selected.remove(k)) _selected.add(k);
  });

  void _selectAll(bool on) => setState(() {
    _selected.clear();
    if (on) _selected.addAll(widget.rows.map(_keyOf));
  });

  List<T> get _selectedRows => [
    for (final r in _rows)
      if (_selected.contains(_keyOf(r))) r,
  ];

  Future<void> _copy(List<T> rows) async {
    final lines = [
      widget.columns.map((c) => c.label).join('\t'),
      for (final r in rows)
        widget.columns.map((c) => c.text(r).replaceAll('\t', ' ')).join('\t'),
    ];
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (mounted) {
      DesktopToast.show(context, AppLocalizations.of(context).rowsCopied);
    }
  }

  /// CSV with UTF-8 BOM (Arabic opens correctly in Excel) through the
  /// app's CSV service, which checks the export permission.
  Uint8List csvBytes(List<T> rows) => CsvService.instance.exportReportToCsv(
    headers: [for (final c in widget.columns) c.label],
    rows: [
      for (final r in rows) [for (final c in widget.columns) c.text(r)],
    ],
  );

  Future<void> _exportCsv(List<T> rows) async {
    try {
      await FilePicker.saveFile(
        fileName: '${widget.storageKey ?? 'table'}.csv',
        bytes: csvBytes(rows),
      );
    } catch (_) {
      if (mounted) {
        DesktopToast.show(
          context,
          AppLocalizations.of(context).operationFailed,
          error: true,
        );
      }
    }
  }

  Future<void> _menu(T row, Offset global, {int? column}) async {
    final l = AppLocalizations.of(context);
    final actions = widget.actions?.call(row) ?? const {};
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final point = overlay.globalToLocal(global);
    final picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        point & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final name in actions.keys)
          PopupMenuItem<String>(value: name, child: Text(name)),
        if (actions.isNotEmpty) const PopupMenuDivider(),
        if (widget.onOpenInTab != null)
          PopupMenuItem<String>(
            value: '\u0000tab',
            child: Text(l.openInNewTab),
          ),
        if (column != null && column < widget.columns.length)
          PopupMenuItem<String>(
            value: '\u0000cell',
            child: Text(l.copyValueOf(widget.columns[column].label)),
          ),
        PopupMenuItem<String>(value: '\u0000copy', child: Text(l.copyRows)),
      ],
    );
    if (!mounted || picked == null) return;
    if (picked == '\u0000tab') {
      widget.onOpenInTab?.call(row);
    } else if (picked == '\u0000cell') {
      await Clipboard.setData(
        ClipboardData(text: widget.columns[column!].text(row)),
      );
      if (mounted) DesktopToast.show(context, l.valueCopied);
    } else if (picked == '\u0000copy') {
      final sel = _selectedRows;
      await _copy(
        sel.isEmpty || !_selected.contains(_keyOf(row)) ? [row] : sel,
      );
    } else {
      actions[picked]?.call();
    }
  }

  void _moveCurrent(int delta) {
    final n = _rows.length;
    if (n == 0) return;
    setState(() => _current = ((_current ?? -1) + delta).clamp(0, n - 1));
    final top = _current! * _rowHeight;
    if (_scroll.hasClients) {
      final pos = _scroll.position;
      if (top < pos.pixels) {
        _scroll.jumpTo(top);
      } else if (top + _rowHeight > pos.pixels + pos.viewportDimension) {
        _scroll.jumpTo(
          math.min(
            pos.maxScrollExtent,
            top + _rowHeight - pos.viewportDimension,
          ),
        );
      }
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final rows = _rows;
    final cur = _current != null && _current! < rows.length
        ? rows[_current!]
        : null;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _moveCurrent(1);
      case LogicalKeyboardKey.arrowUp:
        _moveCurrent(-1);
      case LogicalKeyboardKey.pageDown:
        _moveCurrent(10);
      case LogicalKeyboardKey.pageUp:
        _moveCurrent(-10);
      case LogicalKeyboardKey.home when ctrl:
        _moveCurrent(-rows.length);
      case LogicalKeyboardKey.end when ctrl:
        _moveCurrent(rows.length);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (cur == null) return KeyEventResult.ignored;
        _open(cur);
      case LogicalKeyboardKey.space:
        if (cur == null || !widget.selectable) return KeyEventResult.ignored;
        _toggle(cur);
      case LogicalKeyboardKey.keyA when ctrl && widget.selectable:
        _selectAll(true);
      case LogicalKeyboardKey.keyC when ctrl:
        final sel = _selectedRows;
        if (sel.isEmpty && cur == null) return KeyEventResult.ignored;
        _copy(sel.isEmpty ? [cur as T] : sel);
      case LogicalKeyboardKey.f10 when HardwareKeyboard.instance.isShiftPressed:
        if (cur == null) return KeyEventResult.ignored;
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return KeyEventResult.ignored;
        _menu(cur, box.localToGlobal(Offset(box.size.width / 2, 80)));
      case LogicalKeyboardKey.contextMenu:
        if (cur == null) return KeyEventResult.ignored;
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return KeyEventResult.ignored;
        _menu(cur, box.localToGlobal(Offset(box.size.width / 2, 80)));
      case LogicalKeyboardKey.escape when _selected.isNotEmpty:
        _selectAll(false);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      if (widget.compact != null &&
          (box.maxWidth < 540 || box.maxHeight < 145)) {
        return widget.compact!(ctx);
      }
      return ValueListenableBuilder<TableDensity>(
        valueListenable: TableDensityController.instance,
        builder: (ctx, _, _) => _table(ctx, box),
      );
    },
  );

  Widget _table(BuildContext context, BoxConstraints box) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final rows = _rows;
    const checkW = 44.0;
    // UX-3: a narrow column of its own for the hover row-menu button, so it
    // never covers a value.
    const menuW = 32.0;
    final fixed =
        (widget.selectable ? checkW : 0) +
        menuW +
        _widths.skip(1).fold<double>(0, (s, w) => s + w);
    // The first column takes the free space; the table scrolls sideways only
    // when the columns cannot fit.
    final firstW = math.max(_widths.first, box.maxWidth - fixed);
    final total = fixed + firstW;
    final widths = [firstW, ..._widths.skip(1)];
    final allSelected =
        rows.isNotEmpty && _selected.length == widget.rows.length;
    final rowH = _rowHeight;

    Widget header() => Container(
      height: DensityMetrics.of(context).header,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
      ),
      child: Row(
        children: [
          if (widget.selectable)
            SizedBox(
              width: checkW,
              child: Checkbox(
                value: allSelected
                    ? true
                    : _selected.isEmpty
                    ? false
                    : null,
                tristate: true,
                onChanged: (_) => _selectAll(!allSelected),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                semanticLabel: l.selectAllRows,
              ),
            ),
          for (final (i, c) in widget.columns.indexed)
            SizedBox(
              width: widths[i],
              child: Stack(
                children: [
                  Positioned.fill(
                    child: InkWell(
                      onTap: c.sortable ? () => _sort(i) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: c.numeric
                              ? MainAxisAlignment.end
                              : MainAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Text(
                                c.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DesktopTokens.tableHeader(context),
                              ),
                            ),
                            if (_sortColumn == i)
                              Icon(
                                _sortAscending
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                                size: 14,
                                color: cs.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (i > 0 || widget.columns.length == 1)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      bottom: 0,
                      width: 8,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragUpdate: (d) => setState(() {
                            final delta = rtl ? -d.delta.dx : d.delta.dx;
                            _widths[i] = (_widths[i] + delta).clamp(64, 640);
                            _saveWidths();
                          }),
                          child: Center(
                            child: Container(
                              width: 1,
                              height: 18,
                              color: DesktopTokens.borderOf(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(width: menuW),
        ],
      ),
    );

    Widget row(BuildContext ctx, int i) {
      if (i == rows.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.loadMore?.call();
        });
        return const Center(child: LinearProgressIndicator());
      }
      final r = rows[i];
      final key = _keyOf(r);
      final checked = _selected.contains(key);
      final active = widget.isActive?.call(r) == true;
      final badge = widget.rowBadge?.call(ctx, r);
      return MouseRegion(
        cursor: widget.onOpen == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        onEnter: (_) => _hover.value = i,
        onExit: (_) {
          if (_hover.value == i) _hover.value = null;
          _hoverColumn = null;
        },
        child: ValueListenableBuilder<int?>(
          valueListenable: _hover,
          builder: (ctx, hovered, child) => Container(
            decoration: BoxDecoration(
              color: active || checked
                  ? DesktopTokens.selectedOf(ctx)
                  : hovered == i
                  ? DesktopTokens.hoverOf(ctx)
                  : cs.surface,
              border: Border(
                bottom: BorderSide(
                  color: DesktopTokens.borderOf(ctx).withValues(alpha: 0.7),
                ),
              ),
            ),
            foregroundDecoration: _current == i && _focus.hasFocus
                ? BoxDecoration(
                    border: Border.all(color: cs.primary, width: 1.5),
                  )
                : null,
            child: child,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _focus.requestFocus();
              setState(() => _current = i);
              final ctrl = HardwareKeyboard.instance.isControlPressed;
              if (ctrl && widget.onOpenInTab != null) {
                widget.onOpenInTab!(r);
              } else {
                _open(r);
              }
            },
            onTertiaryTapUp: (_) {
              setState(() => _current = i);
              (widget.onOpenInTab ?? _open)(r);
            },
            onSecondaryTapUp: (e) {
              setState(() => _current = i);
              _menu(r, e.globalPosition, column: _hoverColumn);
            },
            child: Row(
              children: [
                if (widget.selectable)
                  MouseRegion(
                    onEnter: (_) => _hoverColumn = null,
                    child: SizedBox(
                      width: checkW,
                      child: Checkbox(
                        value: checked,
                        onChanged: (_) => _toggle(r),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                for (final (j, c) in widget.columns.indexed)
                  MouseRegion(
                    onEnter: (_) => _hoverColumn = j,
                    child: SizedBox(
                      width: widths[j],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: c.numeric
                              ? MainAxisAlignment.end
                              : MainAxisAlignment.start,
                          children: [
                            if (j == 0 && badge != null) ...[
                              badge,
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child:
                                  c.cell?.call(ctx, r) ??
                                  Tooltip(
                                    message: c.text(r),
                                    waitDuration: const Duration(
                                      milliseconds: 700,
                                    ),
                                    child: Text(
                                      c.text(r),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: c.numeric
                                          ? TextAlign.end
                                          : TextAlign.start,
                                      style: DesktopTokens.tableText(ctx),
                                    ),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                // Row actions revealed on hover (the same right-click
                // menu), in their own column.
                MouseRegion(
                  onEnter: (_) => _hoverColumn = null,
                  child: SizedBox(
                    width: menuW,
                    child: ValueListenableBuilder<int?>(
                      valueListenable: _hover,
                      builder: (ctx, hovered, _) => hovered != i
                          ? const SizedBox.shrink()
                          : Center(
                              child: IconButton(
                                key: ValueKey('table_row_menu_$i'),
                                tooltip: l.rowMenu,
                                iconSize: 18,
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(26, 26),
                                  backgroundColor: cs.surface,
                                  side: BorderSide(
                                    color: DesktopTokens.borderOf(ctx),
                                  ),
                                ),
                                onPressed: () {
                                  final b =
                                      ctx.findRenderObject() as RenderBox?;
                                  setState(() => _current = i);
                                  _menu(
                                    r,
                                    b == null
                                        ? Offset.zero
                                        : b.localToGlobal(
                                            Offset(
                                              b.size.width / 2,
                                              b.size.height,
                                            ),
                                          ),
                                  );
                                },
                                icon: const Icon(Icons.more_horiz_rounded),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final body = rows.isEmpty && widget.emptyBuilder != null
        ? widget.emptyBuilder!(context)
        : Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: ListView.builder(
              controller: _scroll,
              itemExtent: rowH,
              itemCount: rows.length + (widget.loadMore == null ? 0 : 1),
              itemBuilder: row,
            ),
          );

    final grid = SizedBox(
      width: total,
      child: Column(
        children: [
          header(),
          Expanded(child: body),
        ],
      ),
    );

    final bulk = _selected.isEmpty
        ? null
        : Container(
            key: const ValueKey('table_bulk_bar'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: DesktopTokens.selectedOf(context),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l.selectedRows(_selected.length),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  onPressed: () => _copy(_selectedRows),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(l.copyRows),
                ),
                for (final e in (widget.bulkActions ?? const {}).entries)
                  TextButton(
                    onPressed: () => e.value(_selectedRows),
                    child: Text(e.key),
                  ),
                TextButton(
                  onPressed: () => _selectAll(false),
                  child: Text(l.clearSelection),
                ),
              ],
            ),
          );

    final footer = !widget.showFooter
        ? null
        : Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: DesktopTokens.borderOf(context)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.rowsTotal(widget.rows.length),
                    style: TextStyle(
                      fontSize: DesktopTokens.labelSize,
                      color: DesktopTokens.mutedOf(context),
                    ),
                  ),
                ),
                Tooltip(
                  message: l.exportCsvTable,
                  child: IconButton(
                    key: const ValueKey('table_export_csv'),
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _exportCsv(_rows),
                    icon: const Icon(Icons.file_download_outlined),
                  ),
                ),
                Tooltip(
                  message: l.densityLabel,
                  child: TextButton.icon(
                    key: const ValueKey('table_density'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(32, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: TableDensityController.instance.toggle,
                    icon: Icon(
                      TableDensityController.instance.value ==
                              TableDensity.compact
                          ? Icons.density_small_rounded
                          : Icons.density_medium_rounded,
                      size: 16,
                    ),
                    label: Text(
                      TableDensityController.instance.value ==
                              TableDensity.compact
                          ? l.densityCompact
                          : l.densityComfortable,
                      style: const TextStyle(fontSize: DesktopTokens.labelSize),
                    ),
                  ),
                ),
              ],
            ),
          );

    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      onFocusChange: (_) => setState(() {}),
      child: Column(
        children: [
          ?bulk,
          Expanded(
            child: total <= box.maxWidth + 0.5
                ? grid
                : Scrollbar(
                    controller: _hScroll,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _hScroll,
                      scrollDirection: Axis.horizontal,
                      dragStartBehavior: DragStartBehavior.down,
                      child: grid,
                    ),
                  ),
          ),
          ?footer,
        ],
      ),
    );
  }
}
