import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../localization/app_localizations.dart';
import '../services/access/session_manager.dart';

Future<void> previewForPrinting(Uint8List bytes, String name) async {
  final context = SessionManager.navigatorKey.currentState?.overlay?.context;
  if (context == null) return;
  final l10n = AppLocalizations.of(context);
  Future<void> printDocument() async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
  }

  await showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      constraints: const BoxConstraints(maxWidth: 980),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyP, control: true):
              printDocument,
        },
        child: Focus(
          autofocus: true,
          child: Column(
            children: [
              Row(
                children: [
                  const CloseButton(),
                  Expanded(child: SelectableText(name)),
                  TextButton.icon(
                    onPressed: printDocument,
                    icon: const Icon(Icons.print),
                    label: Text('${l10n.print}  Ctrl+P'),
                  ),
                ],
              ),
              Expanded(
                child: PdfPreview(
                  build: (_) async => bytes,
                  useActions: false,
                  canDebug: false,
                  allowSharing: false,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
