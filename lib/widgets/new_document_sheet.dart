import 'desktop_controls.dart';
import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';
import '../screens/custom_document_screen.dart';
import '../screens/invoice_screen.dart';
import '../screens/purchase_screen.dart';
import '../screens/quotation_screen.dart';
import '../screens/voucher_screen.dart';
import '../services/access/access_guard.dart';
import '../services/access/permission_registry.dart';
import '../services/access/session_manager.dart';
import '../services/feature_access.dart';
import '../services/license_service.dart';
import 'pro_upgrade_sheet.dart';

/// UX-1 D-01 / X-03: the "new document" choices, filtered by what the user
/// may create (the rule DocumentService enforces). Shared by Home («مستند
/// آخر») and the Documents tab FAB.
class NewDocumentSheet {
  NewDocumentSheet._();

  static bool _can(String permission) =>
      !SessionManager.instance.isMultiUserEnabled ||
      AccessGuard.can(permission);

  static bool get canCreateInvoice => _can(PermissionRegistry.salesCreate);

  static bool get canCreateAny =>
      _can(PermissionRegistry.purchasesCreate) ||
      _can(PermissionRegistry.vouchersCreate) ||
      _can(PermissionRegistry.salesCreate);

  /// [open] pushes the chosen screen; [openProGated] gates a Pro feature
  /// (defaults to an entitlement check + upgrade sheet).
  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(Widget screen) open,
    Future<void> Function(Feature feature, Future<void> Function() open)?
    openProGated,
    bool includeInvoice = false,
  }) {
    final l10n = AppLocalizations.of(context);
    final gate = openProGated ?? (f, o) => _defaultGate(context, f, o);
    Widget tile({
      required Key key,
      required IconData icon,
      required String title,
      required VoidCallback onTap,
      Widget? trailing,
    }) => ListTile(
      key: key,
      leading: Icon(icon),
      title: Text(title),
      trailing: trailing,
      onTap: onTap,
    );
    return showDesktopDialog(
      context: context,
      builder: (ctx) {
        void pick(Future<void> Function() action) {
          Navigator.pop(ctx);
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.createDocument,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (includeInvoice && _can(PermissionRegistry.salesCreate))
                  tile(
                    key: const ValueKey('new_doc_invoice'),
                    icon: Icons.receipt_long,
                    title: l10n.invoice,
                    onTap: () => pick(() => open(const InvoiceScreen())),
                  ),
                if (_can(PermissionRegistry.purchasesCreate))
                  tile(
                    key: const ValueKey('new_doc_purchase'),
                    icon: Icons.shopping_cart_outlined,
                    title: l10n.purchase,
                    trailing: const ProBadge(),
                    onTap: () => pick(
                      () => gate(
                        Feature.purchases,
                        () => open(const PurchaseScreen()),
                      ),
                    ),
                  ),
                if (_can(PermissionRegistry.salesCreate))
                  tile(
                    key: const ValueKey('new_doc_quotation'),
                    icon: Icons.request_quote_outlined,
                    title: l10n.quotation,
                    onTap: () => pick(() => open(const QuotationScreen())),
                  ),
                if (_can(PermissionRegistry.vouchersCreate)) ...[
                  tile(
                    key: const ValueKey('new_doc_receipt'),
                    icon: Icons.call_received,
                    title: l10n.paymentReceipt,
                    onTap: () => pick(
                      () => open(
                        const VoucherScreen(type: VoucherType.paymentReceipt),
                      ),
                    ),
                  ),
                  tile(
                    key: const ValueKey('new_doc_expense'),
                    icon: Icons.money_off,
                    title: l10n.expenseVoucher,
                    onTap: () => pick(
                      () => open(
                        const VoucherScreen(type: VoucherType.expenseVoucher),
                      ),
                    ),
                  ),
                ],
                if (_can(PermissionRegistry.salesCreate))
                  tile(
                    key: const ValueKey('new_doc_custom'),
                    icon: Icons.description_outlined,
                    title: l10n.customDocument,
                    onTap: () => pick(() => open(const CustomDocumentScreen())),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// The document types this user may create, in menu order (UX-2: shared
  /// by the toolbar New menu, the command palette and this dialog).
  static List<NewDocChoice> choices(
    BuildContext context, {
    bool includeInvoice = true,
  }) {
    final l10n = AppLocalizations.of(context);
    return [
      if (includeInvoice && _can(PermissionRegistry.salesCreate))
        NewDocChoice(
          'invoice',
          Icons.receipt_long,
          l10n.invoice,
          () => const InvoiceScreen(),
          keys: 'F2',
        ),
      if (_can(PermissionRegistry.purchasesCreate))
        NewDocChoice(
          'purchase',
          Icons.shopping_cart_outlined,
          l10n.purchase,
          () => const PurchaseScreen(),
          pro: Feature.purchases,
        ),
      if (_can(PermissionRegistry.salesCreate))
        NewDocChoice(
          'quotation',
          Icons.request_quote_outlined,
          l10n.quotation,
          () => const QuotationScreen(),
        ),
      if (_can(PermissionRegistry.vouchersCreate)) ...[
        NewDocChoice(
          'receipt',
          Icons.call_received,
          l10n.paymentReceipt,
          () => const VoucherScreen(type: VoucherType.paymentReceipt),
        ),
        NewDocChoice(
          'expense',
          Icons.money_off,
          l10n.expenseVoucher,
          () => const VoucherScreen(type: VoucherType.expenseVoucher),
        ),
      ],
      if (_can(PermissionRegistry.salesCreate))
        NewDocChoice(
          'custom',
          Icons.description_outlined,
          l10n.customDocument,
          () => const CustomDocumentScreen(),
        ),
    ];
  }

  /// Opens [choice], checking the Pro entitlement first when it needs one.
  static Future<void> openChoice(
    BuildContext context,
    NewDocChoice choice,
    Future<void> Function(Widget screen) open,
  ) {
    final pro = choice.pro;
    if (pro == null) return open(choice.build());
    return openGated(context, pro, () => open(choice.build()));
  }

  /// Entitlement check + upgrade sheet before opening a Pro screen.
  static Future<void> openGated(
    BuildContext context,
    Feature feature,
    Future<void> Function() open,
  ) => _defaultGate(context, feature, open);

  static Future<void> _defaultGate(
    BuildContext context,
    Feature feature,
    Future<void> Function() open,
  ) async {
    final e = await LicenseService.instance.checkEntitlement(force: true);
    if (FeatureAccess.canAccess(feature, e)) return open();
    if (!context.mounted) return;
    final upgraded = await ProUpgradeSheet.show(context, feature: feature);
    if (!upgraded) return;
    final again = await LicenseService.instance.checkEntitlement(force: true);
    if (FeatureAccess.canAccess(feature, again)) await open();
  }
}

/// One "new document" entry.
class NewDocChoice {
  const NewDocChoice(
    this.id,
    this.icon,
    this.title,
    this.build, {
    this.pro,
    this.keys,
  });
  final String id;
  final IconData icon;
  final String title;
  final Widget Function() build;
  final Feature? pro;
  final String? keys;
}
