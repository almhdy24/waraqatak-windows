import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import '../features/backup_now.dart';
import '../widgets/blocks.dart';
import '../widgets/page_header.dart';
import '../widgets/toast.dart';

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

/// One number on the dashboard (real data only).
class DashboardFigure {
  const DashboardFigure({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
    this.note,
    this.key,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final String? note;
  final Key? key;
}

/// Columns of the KPI row for a content width: 4, 2 or 1, never an orphan
/// (the KPI count is a multiple of 2 and 4 by design).
int kpiColumns(double width) => width >= 760 ? 4 : (width >= 380 ? 2 : 1);

/// The PC home (UX-3): a strict grid. Zone 1 is the period KPIs (equal
/// cards, 4 / 2 / 1 per row); zone 2 the recent documents beside today's
/// figures and one uniform command grid; zone 3 status cards of equal
/// width and height. Empty or meaningless containers do not render.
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
    this.balances = const [],
    this.onOpenInventory,
    this.onOpenAlerts,
    this.onOpenDocumentInTab,
    this.onQuickSale,
  });

  final String title;

  /// Notices that say what they mean and what to do (never empty).
  final List<Widget> banners;
  final Widget periodBar;

  /// Period KPIs (sales, purchases, received, paid).
  final List<DashboardFigure> metrics;

  /// All-time balances (owed to you, you owe).
  final List<DashboardFigure> balances;
  final List<Document> recent;
  final String currencyCode;
  final String currencySymbol;
  final DashboardStock stock;
  final int alertCount;
  final String alertText;
  final Future<void> Function(Widget screen) openScreen;
  final void Function(Document doc) onOpenDocument;
  final void Function(Document doc)? onOpenDocumentInTab;
  final VoidCallback onViewAll;
  final VoidCallback? onOpenInventory;
  final VoidCallback? onOpenAlerts;
  final VoidCallback? onQuickSale;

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
      // The figure simply stays hidden.
    }
  }

  bool _can(String p) =>
      !SessionManager.instance.isMultiUserEnabled || AccessGuard.can(p);

  /// Cards of one grid row: equal widths, equal heights, one gutter.
  Widget _row(List<Widget> cells, double gap) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in cells.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: c),
        ],
      ],
    ),
  );

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      DesktopToast.show(context, AppLocalizations.of(context).valueCopied);
    }
  }

  /// Right-click on a figure: copy its value.
  Future<void> _figureMenu(DashboardFigure f, Offset at) async {
    final l = AppLocalizations.of(context);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = overlay.globalToLocal(at);
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        p & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [PopupMenuItem(value: 0, child: Text(l.copyValueOf(f.label)))],
    );
    if (picked == 0) await _copy(f.value);
  }

  Widget _kpi(DashboardFigure f) => StatCard(
    key: f.key,
    label: f.label,
    value: f.value,
    icon: f.icon,
    color: f.color,
    note: f.note,
    expand: true,
    onSecondaryTapDown: (d) => _figureMenu(f, d.globalPosition),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final m = DensityMetrics.of(context);
    final gap = m.gutter;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth - m.pad * 2;
        final showTotals = _can(PermissionRegistry.dashboardViewTotals);
        final kpis = showTotals ? widget.metrics : const <DashboardFigure>[];
        final cols = kpiColumns(w);
        final side = w >= 860;
        final today = [
          if (_today != null && showTotals)
            DashboardFigure(
              key: const ValueKey('dashboard_today_sales'),
              label: l.todaySales,
              value: '${_num.format(_today)} ${widget.currencySymbol}',
              icon: Icons.today_rounded,
            ),
          if (showTotals) ...widget.balances,
        ];
        final status = [
          if (widget.stock.total > 0) _stockCard(context, l),
          if (widget.alertCount > 0) _alertsCard(context, l),
          ?_syncCard(context, l),
        ];
        final commands = _commands(context, l);
        final aside = [
          if (today.isNotEmpty) _figuresCard(context, l, today),
          ?commands,
        ];
        return ListView(
          key: const ValueKey('desktop_dashboard'),
          padding: EdgeInsets.only(bottom: m.pad),
          children: [
            PageHeader(title: widget.title, actions: [widget.periodBar]),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: m.pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in widget.banners) ...[b, SizedBox(height: gap)],
                  ValueListenableBuilder<DateTime?>(
                    valueListenable: BackupNow.last,
                    builder: (context, _, _) =>
                        BackupNow.available && BackupNow.stale
                        ? Padding(
                            padding: EdgeInsets.only(bottom: gap),
                            child: NoticeBar(
                              key: const ValueKey('dashboard_backup_reminder'),
                              icon: Icons.backup_outlined,
                              tone: ChipTone.warning,
                              message: l.backupReminder7Days,
                              actionLabel: l.backupNow,
                              onAction: () => BackupNow.run(context),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (kpis.isNotEmpty) ...[
                    for (var i = 0; i < kpis.length; i += cols) ...[
                      if (i > 0) SizedBox(height: gap),
                      _row([
                        for (var j = i; j < i + cols; j++)
                          j < kpis.length ? _kpi(kpis[j]) : const SizedBox(),
                      ], gap),
                    ],
                    SizedBox(height: gap),
                  ],
                  if (side && aside.isNotEmpty)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 8,
                            child: _recentCard(context, l, expand: true),
                          ),
                          SizedBox(width: gap),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final (i, c) in aside.indexed) ...[
                                  if (i > 0) SizedBox(height: gap),
                                  if (i == aside.length - 1)
                                    Expanded(child: c)
                                  else
                                    c,
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Narrow: today's figures and the commands first, then
                    // the recent documents.
                    for (final c in aside) ...[c, SizedBox(height: gap)],
                    _recentCard(context, l),
                  ],
                  if (status.isNotEmpty) ...[
                    SizedBox(height: gap),
                    if (w >= 600)
                      _row(status, gap)
                    else
                      for (final (i, c) in status.indexed) ...[
                        if (i > 0) SizedBox(height: gap),
                        c,
                      ],
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// Today's sales and the all-time balances, one line each.
  Widget _figuresCard(
    BuildContext context,
    AppLocalizations l,
    List<DashboardFigure> figures,
  ) {
    final muted = DesktopTokens.mutedOf(context);
    return DesktopCard(
      key: const ValueKey('dashboard_figures'),
      child: SelectionArea(
        child: Column(
          children: [
            for (final (i, f) in figures.indexed) ...[
              if (i > 0) const Divider(height: 12),
              GestureDetector(
                key: f.key,
                onSecondaryTapDown: (d) => _figureMenu(f, d.globalPosition),
                child: Row(
                  children: [
                    Icon(f.icon, size: 18, color: f.color ?? muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                          if (f.note != null)
                            Text(
                              f.note!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      f.value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// One uniform command grid: equal cells, label plus shortcut hint.
  Widget? _commands(BuildContext context, AppLocalizations l) {
    final canSell = _can(PermissionRegistry.salesCreate);
    final cmds = <(IconData, String, String?, VoidCallback, bool)>[
      if (canSell)
        (
          Icons.point_of_sale,
          l.posQuickSale,
          'F4',
          widget.onQuickSale ??
              () => widget.openScreen(const QuickSaleScreen()),
          true,
        ),
      for (final c in NewDocumentSheet.choices(context))
        (
          c.icon,
          c.title,
          c.keys,
          () => NewDocumentSheet.openChoice(context, c, widget.openScreen),
          false,
        ),
    ];
    if (cmds.isEmpty) return null;
    final m = DensityMetrics.of(context);
    return DesktopCard(
      key: const ValueKey('dashboard_quick_actions'),
      title: l.quickActions,
      // Two equal columns (no LayoutBuilder: the card sits in a row that
      // shares one height, which needs intrinsic sizes).
      child: Column(
        children: [
          for (var i = 0; i < cmds.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 6),
            SizedBox(
              height: m.control,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 2; j++) ...[
                    if (j > i) const SizedBox(width: 6),
                    Expanded(
                      child: j < cmds.length
                          ? _CommandButton(
                              icon: cmds[j].$1,
                              label: cmds[j].$2,
                              keys: cmds[j].$3,
                              onPressed: cmds[j].$4,
                              primary: cmds[j].$5,
                            )
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _recentCard(
    BuildContext context,
    AppLocalizations l, {
    bool expand = false,
  }) {
    final muted = DesktopTokens.mutedOf(context);
    final head = DesktopTokens.tableHeader(context);
    final rowH = DensityMetrics.of(context).row + 4;
    return DesktopCard(
      key: const ValueKey('dashboard_recent'),
      title: l.recentDocuments,
      expand: expand,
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
                  GestureDetector(
                    onSecondaryTapDown: (e) => _docMenu(d, e.globalPosition),
                    onTertiaryTapUp: (_) => _openInTab(d),
                    child: InkWell(
                      key: ValueKey('dashboard_recent_${d.id}'),
                      onTap: () => HardwareKeyboard.instance.isControlPressed
                          ? _openInTab(d)
                          : widget.onOpenDocument(d),
                      mouseCursor: SystemMouseCursors.click,
                      splashFactory: NoSplash.splashFactory,
                      hoverColor: DesktopTokens.hoverOf(context),
                      child: Container(
                        height: rowH,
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
                  ),
              ],
            ),
    );
  }

  void _openInTab(Document d) =>
      (widget.onOpenDocumentInTab ?? widget.onOpenDocument)(d);

  /// Right-click on a recent document: open, open in a new tab, copy number.
  Future<void> _docMenu(Document d, Offset at) async {
    final l = AppLocalizations.of(context);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = overlay.globalToLocal(at);
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        p & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(value: 0, child: Text(l.open)),
        if (widget.onOpenDocumentInTab != null)
          PopupMenuItem(value: 1, child: Text(l.openInNewTab)),
        PopupMenuItem(value: 2, child: Text(l.copyValueOf(l.documentNumber))),
      ],
    );
    switch (picked) {
      case 0:
        widget.onOpenDocument(d);
      case 1:
        _openInTab(d);
      case 2:
        await _copy(d.documentNumber);
    }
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

  /// Linked: the link state. Not linked: what linking gives and the way
  /// there. Hidden when this user cannot open device linking.
  Widget? _syncCard(BuildContext context, AppLocalizations l) {
    final canOpen = ScreenAccessPolicy.canAccess(SyncScreen);
    if (!canOpen) return null;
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

/// A command of the dashboard grid: icon, label and shortcut, one size.
class _CommandButton extends StatelessWidget {
  const _CommandButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.keys,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final String? keys;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (keys != null) ShortcutHint(keys!, onDark: primary),
      ],
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8),
      ),
      alignment: AlignmentDirectional.centerStart,
      minimumSize: const WidgetStatePropertyAll(Size(0, 0)),
    );
    final button = primary
        ? FilledButton(onPressed: onPressed, style: style, child: child)
        : OutlinedButton(onPressed: onPressed, style: style, child: child);
    return Tooltip(message: withShortcut(label, keys), child: button);
  }
}
