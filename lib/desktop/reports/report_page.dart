import 'package:flutter/material.dart';

import 'report_model.dart';
import 'report_scaffold.dart';

/// A converted report opened in the content area: the app bar keeps the
/// way back (Esc) to the report center with its state.
class ReportPage extends StatelessWidget {
  const ReportPage({
    super.key,
    required this.spec,
    this.initialFilters,
    this.presetName,
  });

  final ReportSpec spec;
  final Map<String, String>? initialFilters;
  final String? presetName;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(spec.title)),
    body: ReportScaffold(
      key: ValueKey('report_${spec.id}'),
      spec: spec,
      initialFilters: initialFilters,
      presetName: presetName,
    ),
  );
}
