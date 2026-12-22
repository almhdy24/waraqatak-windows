import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../models/date_range_filter.dart';
import '../../models/document.dart';
import '../../screens/quick_sale_screen.dart';
import '../../screens/sync/sync_screen.dart';
import '../../services/access/access_guard.dart';
import '../../services/access/permission_registry.dart';
import '../../services/access/screen_access_policy.dart';
import '../../services/access/session_manager.dart';
import '../../sync/sync_service.dart';
import '../../widgets/new_document_sheet.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/sync_widgets.dart';
import '../desktop_tokens.dart';
import '../features/backup_now.dart';
import '../widgets/blocks.dart';
import '../widgets/page_header.dart';

/// Stock numbers already loaded by the home screen.
class DashboardStock {
  const DashboardStock({
    required this.total,
    required this.low,
    required this.out,
  });
  final int total;
  final int low;
  final int out;
}

/// The PC home: a grid of cards with real data only (UX-2). The home screen
/// keeps loading the data; this widget only lays it out.
class DesktopDashboard extends StatefulWidget {
  const DesktopDashboard({
    super.key,
    required this.title,
    required this.banners,
    required this.periodBar,
    required this.metrics,
    required this.recent,
    required this.currencyCode,
    required this.currencySymbol,
    required this.stock,
    required this.alertCount,
    required this.alertText,
    required this.openScreen,
    required this.onOpenDocument,
    required this.onViewAll,
    this.onOpenInventory,
    this.onOpenAlerts,
  });

  final String title;
  final List<Widget> banners;
  final Widget periodBar;
  final List<Widget> metrics;
  final List<Document> recent;
  final String currencyCode;
  final String currencySymbol;
  final DashboardStock stock;
  final int alertCount;
  final String alertText;
  final Future<void> Function(Widget screen) openScreen;
  final void Function(Document doc) onOpenDocument;
  final VoidCallback onViewAll;
  final VoidCallback? onOpenInventory;
  final VoidCallback? onOpenAlerts;

  @override
  State<DesktopDashboard> createState() => _DesktopDashboardState();
}

class _DesktopDashboardState extends State<DesktopDashboard> {
  static final _num = NumberFormat('#,##0', 'en_US');
  static final _date = DateFormat('dd/MM/yyyy', 'en_US');
  double? _today;

  @override
  void initState() {
    super.initState();
    _loadToday();
  }

  @override
  void didUpdateWidget(covariant DesktopDashboard old) {
    super.didUpdateWidget(old);
    if (!identical(old.recent, widget.recent)) _loadToday();
  }

  Future<void> _loadToday() async {
    try {
      final range = DateRangeFilter.today();
      final d = await DatabaseHelper.instance.getPeriodSummary(
        from: range.from,
        to: range.to,
        currencyCode: widget.currencyCode,
      );
      if (mounted) {
        setState(() => _today = (d['sales'] as num?)?.toDouble() ?? 0);
      }
    } catch (_) {
      // The card simply stays hidden.
    }
  }

  bool _can(String p) =>
      !SessionManager.instance.isMultiUserEnabled || AccessGuard.can(p);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final cols = w >= 1300 ? 4 : (w >= 860 ? 3 : 2);
        final side = w >= 980;
        const gap = DesktopTokens.s4;
        final cell = (w - 48 - gap * (cols - 1)) / cols;
        final metrics = [
          if (_today != null && _can(PermissionRegistry.dashboardViewTotals))
            StatCard(
              key: const ValueKey('dashboard_today_sales'),
              label: l.todaySales,
              value: '${_num.format(_today)} ${widget.currencySymbol}',
              icon: Icons.today_rounded,
            ),
          ...widget.metrics,
        ];
        final recent = _recentCard(context, l);
        final column = [
          _quickActions(context, l),
          if (widget.stock.total > 0) _stockCard(context, l),
          if (widget.alertCount > 0) _alertsCard(context, l),
          _syncCard(context, l),
        ];
        return ListView(
          key: const ValueKey('desktop_dashboard'),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            PageHeader(title: widget.title, actions: [widget.periodBar]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...widget.banners,
                  ValueListenableBuilder<DateTime?>(
                    valueListenable: BackupNow.last,
                    builder: (context, _, _) =>
                        BackupNow.available && BackupNow.stale
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: gap),
                            child: DesktopCard(
                              key: const ValueKey('dashboard_backup_reminder'),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.backup_outlined,
                                    color: StatusChip.colorFor(
                                      context,
                                      ChipTone.warning,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(l.backupReminder7Days)),
                                  TextButton(
                                    onPressed: () => BackupNow.run(context),
                                    child: Text(l.backupNow),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final m in metrics) SizedBox(width: cell, child: m),
                    ],
                  ),
                  const SizedBox(height: gap),
                  if (side)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: recent),
                        const SizedBox(width: gap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final c in column) ...[
                                c,
                                const SizedBox(height: gap),
                              ],
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    recent,
                    for (final c in column) ...[const SizedBox(height: gap), c],
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _recentCard(BuildContext context, AppLocalizations l) {
    final muted = DesktopTokens.mutedOf(context);
    final head = DesktopTokens.tableHeader(context);
    return DesktopCard(
      key: const ValueKey('dashboard_recent'),
      title: l.recentDocuments,
      action: widget.recent.isEmpty
          ? null
          : TextButton(onPressed: widget.onViewAll, child: Text(l.viewAll)),
      child: widget.recent.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                l.noDocuments,
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(l.documentNumber, style: head),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(l.displayName, style: head),
                      ),
                      Expanded(flex: 2, child: Text(l.date, style: head)),
                      Expanded(
                        flex: 2,
                        child: Text(
                          l.total,
                          style: head,
                          textAlign: TextAlign.end,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(width: 110, child: Text(l.status, style: head)),
                    ],
                  ),
                ),
                const Divider(height: 1),
                for (final d in widget.recent)
                  InkWell(
                    onTap: () => widget.onOpenDocument(d),
                    hoverColor: DesktopTokens.hoverOf(context),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: DesktopTokens.borderOf(context),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              d.documentNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              textAlign:
                                  Directionality.of(context) ==
                                      TextDirection.rtl
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              d.recipientName?.isNotEmpty == true
                                  ? d.recipientName!
                                  : '—',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              _date.format(d.date),
                              maxLines: 1,
                              style: TextStyle(color: muted),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${_num.format(d.total)} ${d.currencySymbol}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 110,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: StatusBadge(status: d.status),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _quickActions(BuildContext context, AppLocalizations l) {
    final choices = NewDocumentSheet.choices(context);
    final canSell = _can(PermissionRegistry.salesCreate);
    return DesktopCard(
      key: const ValueKey('dashboard_quick_actions'),
      title: l.quickActions,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (canSell)
            FilledButton.icon(
              onPressed: () => widget.openScreen(const QuickSaleScreen()),
              icon: const Icon(Icons.point_of_sale, size: 18),
              label: Text(l.posQuickSale),
            ),
          for (final c in choices)
            OutlinedButton.icon(
              onPressed: () =>
                  NewDocumentSheet.openChoice(context, c, widget.openScreen),
              icon: Icon(c.icon, size: 18),
              label: Text(c.title),
            ),
        ],
      ),
    );
  }

  Widget _stockCard(BuildContext context, AppLocalizations l) {
    final s = widget.stock;
    return DesktopCard(
      key: const ValueKey('dashboard_stock'),
      title: l.stockCardTitle,
      onTap: widget.onOpenInventory,
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          if (s.out > 0)
            StatusChip(label: l.outOfStockCount(s.out), tone: ChipTone.danger),
          if (s.low > 0)
            StatusChip(label: l.lowStockCount(s.low), tone: ChipTone.warning),
          if (s.out == 0 && s.low == 0)
            StatusChip(
              label: l.trackedProductsCount(s.total),
              tone: ChipTone.success,
            ),
        ],
      ),
    );
  }

  Widget _alertsCard(BuildContext context, AppLocalizations l) => DesktopCard(
    key: const ValueKey('dashboard_alerts'),
    title: l.businessAlerts,
    onTap: widget.onOpenAlerts,
    action: StatusChip(
      label: _num.format(widget.alertCount),
      tone: ChipTone.warning,
    ),
    child: Text(
      widget.alertText,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: DesktopTokens.mutedOf(context)),
    ),
  );

  Widget _syncCard(BuildContext context, AppLocalizations l) {
    final canOpen = ScreenAccessPolicy.canAccess(SyncScreen);
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: SyncService.instance.status,
      builder: (context, s, _) {
        final on = s.linked && s.link != SyncLink.off;
        final (icon, text) = on
            ? SyncStatusChip.describe(l, s.link)
            : (Icons.devices_outlined, l.syncCardOff);
        return DesktopCard(
          key: const ValueKey('dashboard_sync'),
          title: l.syncCardTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: DesktopTokens.mutedOf(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text)),
                ],
              ),
              if (on && s.lastSync != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    DateFormat(
                      'dd/MM/yyyy HH:mm',
                      'en_US',
                    ).format(s.lastSync!.toLocal()),
                    style: TextStyle(
                      fontSize: 12,
                      color: DesktopTokens.mutedOf(context),
                    ),
                  ),
                ),
              if (canOpen)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => widget.openScreen(const SyncScreen()),
                    child: Text(l.syncCardOpen),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
