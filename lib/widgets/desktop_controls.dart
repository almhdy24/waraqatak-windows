import 'package:flutter/material.dart';

/// A modal route with the normal desktop Escape and focus traversal behavior.
Future<T?> showDesktopDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double width = 560,
}) => showDialog<T>(
  context: context,
  builder: (ctx) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    clipBehavior: Clip.antiAlias,
    constraints: BoxConstraints(maxWidth: width, maxHeight: 720),
    child: SizedBox(
      width: width,
      child: Builder(builder: builder),
    ),
  ),
);

class DesktopPanel extends StatefulWidget {
  const DesktopPanel({super.key, required this.builder});
  final ScrollableWidgetBuilder builder;
  @override
  State<DesktopPanel> createState() => _DesktopPanelState();
}

class _DesktopPanelState extends State<DesktopPanel> {
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, controller);
}

class DesktopAction extends StatelessWidget {
  const DesktopAction({
    super.key,
    required this.onPressed,
    required this.label,
    required this.icon,
  });
  final VoidCallback? onPressed;
  final Widget label;
  final Widget icon;

  @override
  Widget build(BuildContext context) =>
      FilledButton.icon(onPressed: onPressed, icon: icon, label: label);
}

class DesktopBody extends StatelessWidget {
  const DesktopBody({super.key, required this.action, required this.child});
  final Widget? action;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (action != null)
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: action,
          ),
        ),
      Expanded(child: child),
    ],
  );
}
