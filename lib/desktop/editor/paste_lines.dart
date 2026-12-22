import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../models/product.dart';
import '../../utils/number_input.dart';
import '../widgets/panels.dart';

enum PasteRole { ignore, item, quantity, price }

/// One pasted line matched to an item.
class PastedLine {
  const PastedLine(this.product, this.quantity, this.price);
  final Product product;
  final double quantity;

  /// Null keeps the item's own price.
  final double? price;
}

/// Tab-separated rows (Excel / Google Sheets copy), blank rows dropped.
List<List<String>> parseTsv(String text) => [
  for (final line in text.replaceAll('\r\n', '\n').split('\n'))
    if (line.trim().isNotEmpty) line.split('\t').map((c) => c.trim()).toList(),
];

/// Guesses the column roles from the first row (header words or values).
List<PasteRole> guessRoles(List<List<String>> rows) {
  final n = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  final roles = List.filled(n, PasteRole.ignore);
  if (rows.isEmpty) return roles;
  bool numeric(int c) => rows
      .skip(1)
      .take(5)
      .where((r) => c < r.length && r[c].isNotEmpty)
      .every((r) => NumberInput.parse(r[c]) != null);
  var item = -1;
  for (var c = 0; c < n; c++) {
    if (!numeric(c) || rows.length == 1) {
      item = c;
      break;
    }
  }
  if (item >= 0) roles[item] = PasteRole.item;
  final nums = [
    for (var c = 0; c < n; c++)
      if (c != item && numeric(c)) c,
  ];
  if (nums.isNotEmpty) roles[nums[0]] = PasteRole.quantity;
  if (nums.length > 1) roles[nums[1]] = PasteRole.price;
  return roles;
}

/// Finds an item by barcode, code, then exact name (read-only lookups).
Future<Product?> matchProduct(String key) async {
  final k = key.trim();
  if (k.isEmpty) return null;
  final db = DatabaseHelper.instance;
  final byBarcode = await db.getProductByBarcode(k);
  if (byBarcode != null) return byBarcode;
  final byCode = await db.getProductByCode(k);
  if (byCode != null) return byCode;
  for (final p in await db.searchProducts(k, limit: 20)) {
    if (p.name.trim() == k) return p;
  }
  return null;
}

/// Result of matching: lines to add and the rows that matched no item.
class PasteResult {
  const PasteResult(this.lines, this.unmatched);
  final List<PastedLine> lines;
  final List<String> unmatched;
}

Future<PasteResult> resolvePaste(
  List<List<String>> rows,
  List<PasteRole> roles, {
  bool skipHeader = false,
}) async {
  final item = roles.indexOf(PasteRole.item);
  final qty = roles.indexOf(PasteRole.quantity);
  final price = roles.indexOf(PasteRole.price);
  final lines = <PastedLine>[];
  final unmatched = <String>[];
  for (final r in rows.skip(skipHeader ? 1 : 0)) {
    String cell(int c) => c >= 0 && c < r.length ? r[c] : '';
    final p = await matchProduct(cell(item));
    if (p == null) {
      unmatched.add(r.join('  '));
      continue;
    }
    // A mapped quantity must be a positive number; 1 only when no quantity
    // column was chosen. A bad quantity or price is reported, never guessed.
    final q = qty < 0 ? 1.0 : NumberInput.parse(cell(qty));
    final pr = price < 0 || cell(price).isEmpty ? null : NumberInput.parse(cell(price));
    if (q == null || q <= 0 || (price >= 0 && cell(price).isNotEmpty && (pr == null || pr < 0))) {
      unmatched.add(r.join('  '));
      continue;
    }
    lines.add(PastedLine(p, q, pr));
  }
  return PasteResult(lines, unmatched);
}

/// Reads the clipboard, shows the column mapping preview and returns the
/// matched lines (null when cancelled or empty).
Future<PasteResult?> pasteLinesFromClipboard(BuildContext context) async {
  final data = await Clipboard.getData(Clipboard.kTextPlain);
  final rows = parseTsv(data?.text ?? '');
  if (rows.isEmpty || !context.mounted) return null;
  return showDialog<PasteResult>(
    context: context,
    builder: (_) => PasteMappingDialog(rows: rows),
  );
}

class PasteMappingDialog extends StatefulWidget {
  const PasteMappingDialog({super.key, required this.rows});
  final List<List<String>> rows;

  @override
  State<PasteMappingDialog> createState() => _PasteMappingDialogState();
}

class _PasteMappingDialogState extends State<PasteMappingDialog> {
  late final List<PasteRole> _roles = guessRoles(widget.rows);
  late bool _header =
      widget.rows.length > 1 &&
      widget.rows.first.every((c) => NumberInput.parse(c) == null);
  bool _busy = false;

  String _label(AppLocalizations l, PasteRole r) => switch (r) {
    PasteRole.ignore => l.pasteIgnore,
    PasteRole.item => l.pasteItem,
    PasteRole.quantity => l.pasteQuantity,
    PasteRole.price => l.pastePrice,
  };

  Future<void> _add() async {
    setState(() => _busy = true);
    final r = await resolvePaste(widget.rows, _roles, skipHeader: _header);
    if (mounted) Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final rows = widget.rows;
    final n = _roles.length;
    return DesktopDialog(
      key: const ValueKey('paste_mapping'),
      title: l.pasteTitle,
      icon: Icons.content_paste_rounded,
      width: 720,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('paste_add'),
          onPressed: _busy || !_roles.contains(PasteRole.item) ? null : _add,
          child: Text(l.pasteAdd(rows.length - (_header ? 1 : 0))),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.pasteExplain),
          CheckboxListTile(
            value: _header,
            onChanged: (v) => setState(() => _header = v ?? false),
            title: Text(l.pasteHeaderRow),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 64,
              columns: [
                for (var c = 0; c < n; c++)
                  DataColumn(
                    label: DropdownButton<PasteRole>(
                      value: _roles[c],
                      items: [
                        for (final r in PasteRole.values)
                          DropdownMenuItem(value: r, child: Text(_label(l, r))),
                      ],
                      onChanged: (v) => setState(() {
                        if (v != null && v != PasteRole.ignore) {
                          for (var i = 0; i < n; i++) {
                            if (_roles[i] == v) _roles[i] = PasteRole.ignore;
                          }
                        }
                        _roles[c] = v ?? PasteRole.ignore;
                      }),
                    ),
                  ),
              ],
              rows: [
                for (final r in rows.take(6))
                  DataRow(
                    cells: [
                      for (var c = 0; c < n; c++)
                        DataCell(Text(c < r.length ? r[c] : '')),
                    ],
                  ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}
