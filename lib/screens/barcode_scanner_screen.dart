import 'package:flutter/material.dart';
import '../localization/app_localizations.dart';

/// USB and Bluetooth HID readers type a barcode followed by Enter.
class BarcodeScannerScreen extends StatefulWidget {
  final bool continuousMode;
  final ValueChanged<String>? onContinuousScan;
  const BarcodeScannerScreen({
    super.key,
    this.continuousMode = false,
    this.onContinuousScan,
  });

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  final input = TextEditingController();
  final focus = FocusNode();
  String? last;
  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void submit(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return;
    if (!widget.continuousMode || widget.onContinuousScan == null) {
      Navigator.pop(context, value);
      return;
    }
    input.clear();
    focus.requestFocus();
    setState(() => last = value);
    widget.onContinuousScan!(value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.barcodeScanner)),
      body: Center(
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.qr_code_scanner, size: 64),
              const SizedBox(height: 24),
              TextField(
                controller: input,
                focusNode: focus,
                autofocus: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: l.desktopScanner,
                  suffixIcon: IconButton(
                    tooltip: l.scanBarcode,
                    icon: const Icon(Icons.check),
                    onPressed: () => submit(input.text),
                  ),
                ),
                onEditingComplete: () {},
                onSubmitted: submit,
              ),
              if (last != null)
                SelectableText(last!, textDirection: TextDirection.ltr),
            ],
          ),
        ),
      ),
    );
  }
}
