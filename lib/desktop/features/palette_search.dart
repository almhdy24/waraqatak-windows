import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../screens/customer_detail_screen.dart';
import '../../screens/document_detail_screen.dart';
import '../../screens/product_form_screen.dart';
import '../../services/access/screen_access_policy.dart';
import '../shell/command_palette.dart';

/// Recently opened documents, customers and products (ids and labels only,
/// kept on this PC).
class RecentItems {
  RecentItems._();
  static const _key = 'desktop_recent_items';

  static Future<List<String>> load() async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_key) ??
          const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add(String kind, int id, String label) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entry = '$kind:$id|$label';
      final list = List.of(prefs.getStringList(_key) ?? const <String>[])
        ..removeWhere((e) => e.startsWith('$kind:$id|'))
        ..insert(0, entry);
      await prefs.setStringList(_key, list.take(10).toList());
    } catch (_) {
      // Not remembered this time.
    }
  }
}

/// Ctrl+K results from the data: documents by number, customers and
/// suppliers by name or phone (their statement), items by name or code.
/// Read-only queries through the existing search functions.
PaletteSearch dataSearch(
  BuildContext context,
  Future<void> Function(Widget screen) open,
) {
  final l = AppLocalizations.of(context);
  Future<void> openDoc(int id, String label) async {
    await RecentItems.add('d', id, label);
    await open(DocumentDetailScreen(documentId: id));
  }

  Future<void> openContact(int id, String label) async {
    await RecentItems.add('c', id, label);
    final c = await DatabaseHelper.instance.getContactById(id);
    if (c != null) await open(CustomerDetailScreen(contact: c));
  }

  Future<void> openProduct(int id, String label) async {
    await RecentItems.add('p', id, label);
    final p = await DatabaseHelper.instance.getProductById(id);
    if (p != null) await open(ProductFormScreen(product: p));
  }

  final docs = ScreenAccessPolicy.canAccess(DocumentDetailScreen);
  final contacts = ScreenAccessPolicy.canAccess(CustomerDetailScreen);
  final products = ScreenAccessPolicy.canAccess(ProductFormScreen);

  return (q) async {
    if (q.length < 2) {
      final out = <PaletteItem>[];
      for (final r in await RecentItems.load()) {
        final i = r.indexOf('|');
        final head = r.substring(0, i);
        final label = r.substring(i + 1);
        final id = int.tryParse(head.substring(2));
        if (id == null) continue;
        switch (head[0]) {
          case 'd' when docs:
            out.add(
              _item(
                Icons.receipt_long,
                label,
                l.paletteRecent,
                () => openDoc(id, label),
              ),
            );
          case 'c' when contacts:
            out.add(
              _item(
                Icons.person_outline,
                label,
                l.paletteRecent,
                () => openContact(id, label),
              ),
            );
          case 'p' when products:
            out.add(
              _item(
                Icons.inventory_2_outlined,
                label,
                l.paletteRecent,
                () => openProduct(id, label),
              ),
            );
        }
      }
      return out;
    }
    final db = DatabaseHelper.instance;
    return [
      if (docs)
        for (final d in (await db.searchDocuments(q)).take(6))
          if (d.id != null)
            _item(
              Icons.receipt_long,
              '${d.documentNumber}  ${d.recipientName ?? ''}',
              l.documents,
              () => openDoc(d.id!, d.documentNumber),
            ),
      if (contacts)
        for (final c in (await db.searchContacts(q)).take(6))
          if (c.id != null)
            _item(
              Icons.person_outline,
              c.name,
              l.paletteStatement,
              () => openContact(c.id!, c.name),
            ),
      if (products)
        for (final p in (await db.searchProducts(q, limit: 6)))
          if (p.id != null)
            _item(
              Icons.inventory_2_outlined,
              p.code == null || p.code!.isEmpty
                  ? p.name
                  : '${p.name}  ${p.code}',
              l.products,
              () => openProduct(p.id!, p.name),
            ),
    ];
  };
}

PaletteItem _item(
  IconData icon,
  String title,
  String group,
  VoidCallback run,
) => PaletteItem(icon: icon, title: title, group: group, run: run);
