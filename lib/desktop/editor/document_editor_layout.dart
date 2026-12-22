import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';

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

/// Wraps one editor line: Ctrl+Delete removes it while focus is inside.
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
          HardwareKeyboard.instance.isControlPressed) {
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
    required this.bar,
    required this.actions,
    required this.onSave,
    this.onAddLine,
  });

  final GlobalKey<FormState> formKey;

  /// documents.type of the new document (invoice, purchase, quotation...).
  final String documentType;
  final List<Widget> main;
  final List<Widget> summary;

  /// The phone-style bottom bar, used only in one-column mode.
  final Widget bar;

  /// Save buttons shown under the summary in two-pane mode.
  final List<Widget> actions;
  final VoidCallback onSave;
  final VoidCallback? onAddLine;

  static const double twoPaneFrom = 900;
  static const double rowsFrom = 700;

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

  Widget _numberStrip(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_number == null) return const SizedBox.shrink();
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
      },
      child: Form(
        key: widget.formKey,
        child: LayoutBuilder(
          builder: (context, box) {
            final twoPane = box.maxWidth >= DocumentEditorLayout.twoPaneFrom;
            if (!twoPane) {
              return EditorLineLayout(
                rows: false,
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsetsDirectional.all(16),
                        children: [
                          _numberStrip(context),
                          ...widget.main,
                          const SizedBox(height: 20),
                          ...widget.summary,
                        ],
                      ),
                    ),
                    widget.bar,
                  ],
                ),
              );
            }
            final summaryW = box.maxWidth >= 1400
                ? 380.0
                : DesktopTokens.editorSummary;
            final linesW = box.maxWidth - summaryW - 1;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: EditorLineLayout(
                    rows: linesW >= DocumentEditorLayout.rowsFrom,
                    child: ListView(
                      key: const ValueKey('editor_lines_pane'),
                      padding: const EdgeInsets.all(DesktopTokens.s6),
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
                      start: BorderSide(color: DesktopTokens.borderOf(context)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          20,
                          16,
                          20,
                          4,
                        ),
                        child: Text(
                          l.editorSummary,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          children: widget.summary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(16),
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
          SizedBox(width: quantityWidth, child: t(l.itemQuantity)),
          const SizedBox(width: 8),
          SizedBox(width: priceWidth, child: t(l.itemPrice)),
          SizedBox(
            width: totalWidth,
            child: t(l.lineTotal, align: TextAlign.end),
          ),
          const SizedBox(width: 96),
        ],
      ),
    );
  }
}
