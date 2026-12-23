import 'package:flutter/material.dart';

import '../desktop/widgets/app_data_table.dart';

/// Thin adapter over the desktop [AppDataTable] (UX-2) that keeps the list
/// screens' original API: sortable headers, lazily built rows, the first
/// action opens a row, every action is in the right-click menu.
class DesktopTable<T> extends StatelessWidget {
  const DesktopTable({
    super.key,
    required this.rows,
    required this.labels,
    required this.values,
    required this.actions,
    required this.compact,
    this.onSort,
    this.sortedBy,
    this.ascending = true,
    this.loadMore,
    this.selected,
    this.rowBadge,
    this.storageKey,
    this.numeric = const {},
    this.onOpenInTab,
  });

  /// Ctrl+click, middle-click and the row menu open the row in a new
  /// workspace tab (UX-3).
  final void Function(T row)? onOpenInTab;
  final List<T> rows;
  final List<String> labels;
  final List<(Object, String)> Function(T) values;
  final Map<String, VoidCallback> Function(T) actions;
  final WidgetBuilder compact;
  final void Function(int, bool)? onSort;
  final int? sortedBy;
  final bool ascending;
  final VoidCallback? loadMore;
  final bool Function(T)? selected;
  final Widget? Function(BuildContext, T)? rowBadge;
  final String? storageKey;

  /// Columns aligned to the end edge (amounts).
  final Set<int> numeric;

  @override
  Widget build(BuildContext context) => AppDataTable<T>(
    key: storageKey == null ? null : PageStorageKey(storageKey),
    rows: rows,
    storageKey: storageKey,
    columns: [
      for (final (i, label) in labels.indexed)
        TableColumnSpec<T>(
          label: label,
          text: (r) => values(r)[i].$2,
          sortValue: (r) => values(r)[i].$1,
          width: i == 0 ? 200 : 130,
          numeric: numeric.contains(i),
        ),
    ],
    onOpen: (r) => actions(r).values.first(),
    onOpenInTab: onOpenInTab,
    actions: actions,
    compact: compact,
    onSort: onSort,
    sortedBy: sortedBy,
    ascending: ascending,
    loadMore: loadMore,
    isActive: selected,
    rowBadge: rowBadge,
  );
}
