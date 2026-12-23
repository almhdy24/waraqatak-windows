import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../sync/sync_diagnostics.dart';
import '../../sync/sync_service.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/responsive.dart';
import '../../widgets/sync_widgets.dart';

/// Shows the redacted sync diagnostics report with copy and save buttons.
class SyncDiagnosticsScreen extends StatefulWidget {
  const SyncDiagnosticsScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<SyncDiagnosticsScreen> createState() => _SyncDiagnosticsScreenState();
}

class _SyncDiagnosticsScreenState extends State<SyncDiagnosticsScreen> {
  String? _report;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final input = await collectSyncDiagnostics(
        widget.service ?? SyncService.instance,
      );
      if (mounted) {
        final report = buildSyncDiagnostics(input);
        setState(() => _report = report);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _copy() async {
    final r = _report;
    if (r == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: r));
    if (mounted) {
      AppSnackBar.show(context, AppLocalizations.of(context).diagCopied);
    }
  }

  Future<void> _save() async {
    final r = _report;
    if (r == null) {
      return;
    }
    try {
      final path = await FilePicker.saveFile(
        fileName: 'waraqatak-sync-diagnostics.txt',
        bytes: Uint8List.fromList(utf8.encode(r)),
      );
      if (path != null && mounted) {
        AppSnackBar.show(context, AppLocalizations.of(context).diagSaved);
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          AppLocalizations.of(context).diagSaveFailed,
          severity: AppSnackBarSeverity.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final r = _report;
    return ScreenAccessGate(
      screenType: SyncDiagnosticsScreen,
      child: SyncControls(
        child: Scaffold(
          appBar: AppBar(title: Text(l.diagTitle)),
          body: ResponsiveCenter(
            maxWidth: 1000,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(l.diagIntro),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('diag_copy'),
                      onPressed: r == null ? null : _copy,
                      icon: const Icon(Icons.copy_rounded),
                      label: Text(l.diagCopy),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('diag_save'),
                      onPressed: r == null ? null : _save,
                      icon: const Icon(Icons.save_alt_rounded),
                      label: Text(l.diagSave),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_failed) ...[
                  Text(
                    l.diagFailed,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  FilledButton(
                    key: const ValueKey('diag_retry'),
                    onPressed: () {
                      setState(() => _failed = false);
                      _load();
                    },
                    child: Text(l.retry),
                  ),
                ] else if (r == null) ...[
                  Text(l.diagPreparing, textAlign: TextAlign.center),
                  const Center(child: CircularProgressIndicator()),
                ] else
                  ExpansionTile(
                    key: const ValueKey('diag_show_report'),
                    title: Text(l.diagShowReport),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        key: const ValueKey('diag_report'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SelectableText(
                          r,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
