import 'package:flutter/material.dart';

/// Fixed sortable headers above lazily built rows. Large catalogues only
/// construct the cells in the visible viewport.
class DesktopTable<T> extends StatefulWidget {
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
  });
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

  @override
  State<DesktopTable<T>> createState() => _DesktopTableState<T>();
}

class _DesktopTableState<T> extends State<DesktopTable<T>> {
  int? column;
  bool ascending = true;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void sort(int index) {
    final current = widget.sortedBy ?? column;
    final direction =
        current != index ||
        !(widget.onSort == null ? ascending : widget.ascending);
    if (scroll.hasClients) scroll.jumpTo(0);
    if (widget.onSort != null) {
      widget.onSort!(index, direction);
    } else {
      setState(() {
        column = index;
        ascending = direction;
      });
    }
  }

  int compare(T a, T b) {
    final x = widget.values(a)[column!].$1;
    final y = widget.values(b)[column!].$1;
    final result = x is num && y is num
        ? x.compareTo(y)
        : x.toString().toLowerCase().compareTo(y.toString().toLowerCase());
    return ascending ? result : -result;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      if (box.maxWidth < 540 || box.maxHeight < 145) return widget.compact(ctx);
      final cs = Theme.of(ctx).colorScheme;
      final rows = column == null
          ? widget.rows
          : (widget.rows.toList()..sort(compare));
      final up = widget.onSort == null ? ascending : widget.ascending;
      return Column(
        children: [
          Material(
            color: cs.surfaceContainerHighest,
            child: Row(
              children: [
                for (final (i, label) in widget.labels.indexed)
                  Expanded(
                    flex: i == 0 ? 3 : 2,
                    child: TextButton(
                      onPressed: () => sort(i),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (i == (widget.sortedBy ?? column))
                            Icon(
                              up ? Icons.arrow_upward : Icons.arrow_downward,
                              size: 16,
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: rows.length + (widget.loadMore == null ? 0 : 1),
              itemBuilder: (ctx, i) {
                if (i == rows.length) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) widget.loadMore?.call();
                  });
                  return const LinearProgressIndicator();
                }
                final row = rows[i];
                final actions = widget.actions(row);
                final items = [
                  for (final name in actions.keys)
                    PopupMenuItem<String>(value: name, child: Text(name)),
                ];
                void select(String? value) {
                  if (mounted && ctx.mounted) actions[value]?.call();
                }

                return Material(
                  color: widget.selected?.call(row) == true
                      ? cs.secondaryContainer
                      : i.isEven
                      ? cs.surface
                      : cs.surfaceContainerLow,
                  child: InkWell(
                    onTap: actions.values.first,
                    onSecondaryTapUp: (event) async {
                      final overlay =
                          Overlay.of(ctx).context.findRenderObject()!
                              as RenderBox;
                      final point = overlay.globalToLocal(event.globalPosition);
                      select(
                        await showMenu<String>(
                          context: ctx,
                          items: items,
                          position: RelativeRect.fromRect(
                            point & Size.zero,
                            Offset.zero & overlay.size,
                          ),
                        ),
                      );
                    },
                    child: Row(
                      children: [
                        for (final (j, field) in widget.values(row).indexed)
                          Expanded(
                            flex: j == 0 ? 3 : 2,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Tooltip(
                                message: field.$2,
                                child: Text(
                                  field.$2,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        PopupMenuButton<String>(
                          onSelected: select,
                          itemBuilder: (_) => items,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    },
  );
}
