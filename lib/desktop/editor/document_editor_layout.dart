import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';
import '../shell/workspace_tabs.dart';
import '../widgets/toast.dart';
import '../../widgets/responsive.dart';
import 'paste_lines.dart';

/// Tells line widgets (DocumentItemForm) to draw themselves as one table row
/// instead of a phone card.
class EditorLineLayout extends InheritedWidget {
  const EditorLineLayout({super.key, required this.rows, required super.child});
  final bool rows;

  static bool rowsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EditorLineLayout>()?.rows ??
      false;

  @override
  bool updateShouldNotify(EditorLineLayout old) => old.rows != rows;
}

/// Wraps one editor line: Ctrl+Shift+Delete removes it while focus is inside.
class EditorLine extends StatelessWidget {
  const EditorLine({super.key, required this.onRemove, required this.child});
  final VoidCallback onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, e) {
      if (e is KeyDownEvent &&
          e.logicalKey == LogicalKeyboardKey.delete &&
          HardwareKeyboard.instance.isControlPressed &&
          HardwareKeyboard.instance.isShiftPressed) {
        onRemove();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}

/// The number the next document of [type] would get on this PC (device
/// series included, for example INV-KM-00042). Computed inside a
/// transaction that is always rolled back, so nothing is reserved.
class DocumentNumberPreview {
  DocumentNumberPreview._();

  static Future<String?> peek(String type) async {
    String? number;
    try {
      final db = await DatabaseHelper.instance.database;
      await db.transaction<void>((txn) async {
        number = await DatabaseHelper.instance.getNextDocumentNumber(txn, type);
        throw const _Rollback();
      });
    } on _Rollback {
      // Expected: the transaction is always rolled back.
    } catch (_) {
      return null;
    }
    return number;
  }
}

class _Rollback implements Exception {
  const _Rollback();
}

/// Desktop document editor: the lines on the start side and a fixed totals
/// and payment panel on the end side. Narrow windows get one column with the
/// save bar at the bottom. Ctrl+S saves, Insert adds a line, Esc (shell)
/// leaves with the unsaved-changes question.
class DocumentEditorLayout extends StatefulWidget {
  const DocumentEditorLayout({
    super.key,
    required this.formKey,
    required this.documentType,
    required this.main,
    required this.summary,
    required this.actions,
    required this.onSave,
    this.onAddLine,
    this.onPaste,
    this.pinned,
  });

  /// Always visible above the save buttons in two-pane mode (UX-3: the
  /// grand total, so nobody saves without seeing the final amount).
  final Widget? pinned;

  final GlobalKey<FormState> formKey;

  /// documents.type of the new document (invoice, purchase, quotation...).
  final String documentType;
  final List<Widget> main;
  final List<Widget> summary;

  /// Save buttons shown under the summary in two-pane mode.
  final List<Widget> actions;
  final VoidCallback onSave;
  final VoidCallback? onAddLine;

  /// Adds lines pasted from Excel (Ctrl+Shift+V or the toolbar button).
  final Future<void> Function(List<PastedLine> lines)? onPaste;

  /// Two panes from the minimum desktop window up (UX-3: also 1366x768 at
  /// 150%, 911 px); only narrower windows keep the one-column editor with
  /// its bottom save bar.
  static bool isTwoPane(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= DesktopTokens.minWindow.width;

  /// Lines become table rows from this pane width (compact column widths
  /// on small windows, see [EditorLinesHeader]).
  static double rowsFrom(BuildContext context) =>
      DesktopDensity.compactOf(context) ? 520 : 700;

  @override
  State<DocumentEditorLayout> createState() => _DocumentEditorLayoutState();
}

class _DocumentEditorLayoutState extends State<DocumentEditorLayout> {
  String? _number;

  @override
  void initState() {
    super.initState();
    DocumentNumberPreview.peek(widget.documentType).then((n) {
      if (mounted && n != null) setState(() => _number = n);
    });
  }

  Future<void> _paste() async {
    final onPaste = widget.onPaste;
    if (onPaste == null) return;
    final l = AppLocalizations.of(context);
    final r = await pasteLinesFromClipboard(context);
    if (r == null || !mounted) return;
    await onPaste(r.lines);
    if (!mounted) return;
    DesktopToast.show(
      context,
      r.unmatched.isEmpty
          ? l.pasteAdded(r.lines.length)
          : '${l.pasteAdded(r.lines.length)} ${l.pasteUnmatched(r.unmatched.length)}',
      error: r.unmatched.isNotEmpty,
      duration: const Duration(seconds: 6),
    );
  }

  Widget _numberStrip(BuildContext context) {
    final l = AppLocalizations.of(context);
    final paste = widget.onPaste == null
        ? null
        : Tooltip(
            message: withShortcut(l.pasteButton, 'Ctrl+Shift+V'),
            child: OutlinedButton.icon(
              key: const ValueKey('editor_paste'),
              onPressed: _paste,
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: Text(l.pasteButton),
            ),
          );
    if (_number == null) {
      return paste == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: DesktopTokens.s3),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: paste,
              ),
            );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: DesktopTokens.s3),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${l.expectedNumber}:',
            style: TextStyle(color: DesktopTokens.mutedOf(context)),
          ),
          Text(
            _number!,
            key: const ValueKey('editor_expected_number'),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          ?paste,
          Text(
            l.numberOnSave,
            style: TextStyle(
              fontSize: DesktopTokens.labelSize,
              color: DesktopTokens.mutedOf(context),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            widget.onSave,
        if (widget.onAddLine != null)
          const SingleActivator(LogicalKeyboardKey.insert): widget.onAddLine!,
        if (widget.onPaste != null)
          const SingleActivator(
            LogicalKeyboardKey.keyV,
            control: true,
            shift: true,
          ): _paste,
      },
      child: Form(
        key: widget.formKey,
        // Workspace tabs show a dot while the document has unsaved changes.
        onChanged: () => WorkspaceTabScope.markDirty(context),
        child: !DocumentEditorLayout.isTwoPane(context)
            // The original one-column editor, unchanged.
            ? ResponsiveCenter(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsetsDirectional.all(16),
                  children: [
                    ...widget.main,
                    const SizedBox(height: 20),
                    ...widget.summary,
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (context, box) {
                  final compact = DesktopDensity.compactOf(context);
                  final summaryW = box.maxWidth >= 1400
                      ? 380.0
                      : compact
                      // Wide enough for the three payment options (paid,
                      // partly paid, unpaid) to stay readable.
                      ? (box.maxWidth >= 1000 ? 300.0 : 280.0)
                      : DesktopTokens.editorSummary;
                  final pad = compact ? 12.0 : DesktopTokens.s6;
                  final linesW = box.maxWidth - summaryW - 1;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: EditorLineLayout(
                          rows:
                              linesW - pad * 2 >=
                              DocumentEditorLayout.rowsFrom(context) - 48,
                          child: ListView(
                            key: const ValueKey('editor_lines_pane'),
                            padding: EdgeInsets.all(pad),
                            children: [_numberStrip(context), ...widget.main],
                          ),
                        ),
                      ),
                      Container(
                        key: const ValueKey('editor_summary_pane'),
                        width: summaryW,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          border: BorderDirectional(
                            start: BorderSide(
                              color: DesktopTokens.borderOf(context),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsetsDirectional.fromSTEB(
                                compact ? 12 : 20,
                                compact ? 10 : 16,
                                compact ? 12 : 20,
                                4,
                              ),
                              child: Text(
                                l.editorSummary,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Expanded(
                              child: ListView(
                                padding: EdgeInsets.fromLTRB(
                                  compact ? 12 : 20,
                                  8,
                                  compact ? 12 : 20,
                                  compact ? 10 : 16,
                                ),
                                children: widget.summary,
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.all(compact ? 10 : 16),
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                    color: DesktopTokens.borderOf(context),
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (widget.pinned != null) ...[
                                    KeyedSubtree(
                                      key: const ValueKey('editor_pinned'),
                                      child: widget.pinned!,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: widget.actions,
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: 12,
                                    runSpacing: 4,
                                    children: [
                                      _hint(context, 'Ctrl+S', l.save),
                                      if (widget.onAddLine != null)
                                        _hint(context, 'Insert', l.keyAddLine),
                                      _hint(context, 'Esc', l.cancel),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _hint(BuildContext context, String keys, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ShortcutHint(keys),
      const SizedBox(width: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: DesktopTokens.labelSize,
          color: DesktopTokens.mutedOf(context),
        ),
      ),
    ],
  );
}

/// Column titles above the line rows (only in the wide row layout).
class EditorLinesHeader extends StatelessWidget {
  const EditorLinesHeader({super.key});

  static const double quantityWidth = 88;
  static const double priceWidth = 120;
  static const double totalWidth = 112;

  // Column widths for the current density (UX-3: narrower on small
  // laptop windows so the lines stay rows, not phone cards).
  static double quantityOf(BuildContext c) =>
      DesktopDensity.compactOf(c) ? 72 : quantityWidth;
  static double priceOf(BuildContext c) =>
      DesktopDensity.compactOf(c) ? 100 : priceWidth;
  static double totalOf(BuildContext c) =>
      DesktopDensity.compactOf(c) ? 96 : totalWidth;
  static double actionsOf(BuildContext c) =>
      DesktopDensity.compactOf(c) ? 64 : 96;

  @override
  Widget build(BuildContext context) {
    if (!EditorLineLayout.rowsOf(context)) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final style = DesktopTokens.tableHeader(context);
    Widget t(String s, {TextAlign align = TextAlign.start}) => Text(
      s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: style,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
      ),
      child: Row(
        children: [
          Expanded(flex: 5, child: t(l.productName)),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: t(l.itemDescription)),
          const SizedBox(width: 8),
          SizedBox(width: quantityOf(context), child: t(l.itemQuantity)),
          const SizedBox(width: 8),
          SizedBox(width: priceOf(context), child: t(l.itemPrice)),
          SizedBox(
            width: totalOf(context),
            child: t(l.lineTotal, align: TextAlign.end),
          ),
          SizedBox(width: actionsOf(context)),
        ],
      ),
    );
  }
}

/// The grand total line pinned above the save buttons.
class EditorTotalLine extends StatelessWidget {
  const EditorTotalLine({super.key, required this.label, required this.amount});
  final String label;
  final Widget amount;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      amount,
    ],
  );
}
