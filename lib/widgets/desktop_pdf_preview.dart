import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../localization/app_localizations.dart';
import '../services/access/session_manager.dart';

Future<void> previewForPrinting(
  Uint8List bytes,
  String name, {
  bool thermal = false,
}) async {
  final context = SessionManager.navigatorKey.currentState?.overlay?.context;
  if (context == null) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _PrintPreview(bytes, name, thermal),
  );
}

Printer? rememberedPrinter(Iterable<Printer> printers, String? url) =>
    printers.where((p) => p.url == url && p.isAvailable).firstOrNull;

class _PrintPreview extends StatefulWidget {
  const _PrintPreview(this.bytes, this.name, this.thermal);
  final Uint8List bytes;
  final String name;
  final bool thermal;
  @override
  State<_PrintPreview> createState() => _PrintPreviewState();
}

class _PrintPreviewState extends State<_PrintPreview> {
  String get preference =>
      widget.thermal ? 'printer.receipt' : 'printer.document';
  List<Printer> printers = const [];
  Printer? selected;
  bool printing = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final available = await Printing.listPrinters();
      if (!mounted || printing) return;
      setState(() {
        printers = available.where((p) => p.isAvailable).toList();
        selected = rememberedPrinter(printers, prefs.getString(preference));
      });
    } catch (_) {
      // The Windows print dialog remains usable without enumeration.
    }
  }

  Future<void> choose(Printer? value) async {
    setState(() {
      selected = value;
      error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value == null) {
        await prefs.remove(preference);
      } else {
        await prefs.setString(preference, value.url);
      }
    } catch (_) {
      // The selection still applies to this preview.
    }
  }

  Future<void> printDocument() async {
    if (printing) return;
    final message = AppLocalizations.of(context).desktopPrintError;
    setState(() {
      printing = true;
      error = null;
    });
    try {
      final printer = selected;
      if (printer == null) {
        await Printing.layoutPdf(
          onLayout: (_) async => widget.bytes,
          name: widget.name,
          usePrinterSettings: widget.thermal,
        );
      } else {
        final ok = await Printing.directPrintPdf(
          printer: printer,
          onLayout: (_) async => widget.bytes,
          name: widget.name,
          usePrinterSettings: true,
        );
        if (!ok && mounted) setState(() => error = message);
      }
    } catch (_) {
      if (mounted) setState(() => error = message);
    } finally {
      if (mounted) setState(() => printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Dialog(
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
                  Expanded(child: SelectableText(widget.name, maxLines: 1)),
                  TextButton.icon(
                    onPressed: printing ? null : printDocument,
                    icon: const Icon(Icons.print),
                    label: Text('${l.print}  Ctrl+P'),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Text(l.desktopPrinter),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: selected?.url ?? '',
                        items: [
                          DropdownMenuItem(
                            value: '',
                            child: Text(l.desktopSystemPrint),
                          ),
                          for (final p in printers)
                            DropdownMenuItem(
                              value: p.url,
                              child: Text(
                                p.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: printing
                            ? null
                            : (id) => choose(rememberedPrinter(printers, id)),
                      ),
                    ),
                  ],
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Expanded(
                child: PdfPreview(
                  build: (_) async => widget.bytes,
                  useActions: false,
                  canDebug: false,
                  allowSharing: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
