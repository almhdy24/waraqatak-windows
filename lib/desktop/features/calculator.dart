import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../utils/format_utils.dart';
import '../widgets/panels.dart';
import '../widgets/toast.dart';

/// Evaluates + - * / and parentheses with decimals (Western or Arabic-Indic
/// digits, × and ÷ accepted). Returns null for anything else.
double? evaluateSum(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final ch in input.split('')) {
    final i = arabic.indexOf(ch);
    b.write(switch (ch) {
      _ when i >= 0 => '$i',
      '×' => '*',
      '÷' => '/',
      '٫' => '.',
      ',' || '،' || ' ' => '',
      _ => ch,
    });
  }
  final s = b.toString();
  var pos = 0;
  double? number() {
    final start = pos;
    while (pos < s.length && RegExp(r'[0-9.]').hasMatch(s[pos])) {
      pos++;
    }
    return start == pos ? null : double.tryParse(s.substring(start, pos));
  }

  late double? Function() expr;
  double? factor() {
    if (pos >= s.length) return null;
    if (s[pos] == '-') {
      pos++;
      final v = factor();
      return v == null ? null : -v;
    }
    if (s[pos] == '+') {
      pos++;
      return factor();
    }
    if (s[pos] == '(') {
      pos++;
      final v = expr();
      if (v == null || pos >= s.length || s[pos] != ')') return null;
      pos++;
      return v;
    }
    return number();
  }

  double? term() {
    var v = factor();
    while (v != null && pos < s.length && (s[pos] == '*' || s[pos] == '/')) {
      final op = s[pos++];
      final r = factor();
      if (r == null) return null;
      v = op == '*' ? v * r : v / r;
    }
    return v;
  }

  expr = () {
    var v = term();
    while (v != null && pos < s.length && (s[pos] == '+' || s[pos] == '-')) {
      final op = s[pos++];
      final r = term();
      if (r == null) return null;
      v = op == '+' ? v + r : v - r;
    }
    return v;
  };
  if (s.isEmpty) return null;
  final v = expr();
  if (v == null || pos != s.length || !v.isFinite) return null;
  return v;
}

/// Floating calculator (Ctrl+Alt+C or the command palette).
Future<void> showCalculator(BuildContext context) => showDialog<void>(
  context: context,
  barrierColor: Colors.black12,
  builder: (_) => const _Calculator(),
);

class _Calculator extends StatefulWidget {
  const _Calculator();
  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  final _c = TextEditingController();
  double? _value;

  Future<void> _copy() async {
    final v = _value;
    if (v == null) return;
    await Clipboard.setData(ClipboardData(text: FormatUtils.formatDecimal(v)));
    if (mounted) {
      DesktopToast.show(context, AppLocalizations.of(context).calcCopied);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final invalid = _c.text.trim().isNotEmpty && _value == null;
    return DesktopDialog(
      key: const ValueKey('calculator'),
      title: l.calculator,
      icon: Icons.calculate_outlined,
      width: 420,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.close),
        ),
        FilledButton.icon(
          onPressed: _value == null ? null : _copy,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: Text(l.calcCopy),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('calculator_input'),
            controller: _c,
            autofocus: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(hintText: l.calcHint),
            onChanged: (t) => setState(() => _value = evaluateSum(t)),
            onSubmitted: (_) => _copy(),
          ),
          const SizedBox(height: 16),
          Text(
            invalid
                ? l.calcInvalid
                : _value == null
                ? ''
                : FormatUtils.formatMoney(_value),
            key: const ValueKey('calculator_result'),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: invalid ? Theme.of(context).colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}
