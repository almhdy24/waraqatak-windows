import 'package:flutter/material.dart';

import 'workspace_tabs.dart';

/// Back closes one route. Application exit must inspect all editors without
/// popping any of them until the owner has made a single decision.
class EditorPopScope extends StatefulWidget {
  const EditorPopScope({
    super.key,
    required this.title,
    required this.dirty,
    required this.saving,
    this.confirmDiscard,
    this.blockReason,
    required this.child,
  });

  final String title;
  final bool Function() dirty;
  final bool Function() saving;
  // Some screens already manage their own route-level PopScope.
  final Future<bool> Function()? confirmDiscard;
  final String? Function()? blockReason;
  final Widget child;

  static final _open = <_EditorPopScopeState>{};
  static String? get blockReasonForExit {
    for (final editor in _open) {
      final reason = editor.widget.blockReason?.call();
      if (reason != null) return reason;
    }
    return null;
  }

  static bool get busy => _open.any((e) => e.confirming || e.widget.saving());

  // Read controllers at close time. Typing need not rebuild the enclosing form.
  static Iterable<({String title, WorkspaceTab? tab})> get unsaved sync* {
    for (final editor in _open) {
      if (editor.widget.dirty()) {
        yield (title: editor.widget.title, tab: editor.tab);
      }
    }
  }

  @override
  State<EditorPopScope> createState() => _EditorPopScopeState();
}

class _EditorPopScopeState extends State<EditorPopScope> {
  WorkspaceTab? tab;
  bool confirming = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    tab = context.dependOnInheritedWidgetOfExactType<WorkspaceTabScope>()?.tab;
    EditorPopScope._open.add(this);
  }

  @override
  void dispose() {
    EditorPopScope._open.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final confirm = widget.confirmDiscard;
    if (confirm == null) return widget.child;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || confirming || widget.saving()) return;
        confirming = true;
        try {
          final leave = !widget.dirty() || await confirm();
          if (context.mounted &&
              leave &&
              !widget.saving() &&
              ModalRoute.isCurrentOf(context) == true) {
            Navigator.pop(context);
          }
        } finally {
          confirming = false;
        }
      },
      child: widget.child,
    );
  }
}
