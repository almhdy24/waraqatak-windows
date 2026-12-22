import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../utils/arabic_search_utils.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';

/// One command palette result.
class PaletteItem {
  const PaletteItem({
    required this.icon,
    required this.title,
    required this.group,
    required this.run,
    this.subtitle,
    this.keys,
    this.keywords = '',
  });

  final IconData icon;
  final String title;
  final String group;
  final String? subtitle;
  final String? keys;
  final String keywords;
  final FutureOr<void> Function() run;
}

/// Extra results computed from the typed text (documents, customers...).
typedef PaletteSearch = Future<List<PaletteItem>> Function(String query);

/// Ctrl+K: jump to any window or create any document by typing.
Future<void> showCommandPalette(
  BuildContext context, {
  required List<PaletteItem> items,
  PaletteSearch? search,
  String initialQuery = '',
}) async {
  final picked = await showDialog<PaletteItem>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.2),
    builder: (_) => CommandPalette(
      items: items,
      search: search,
      initialQuery: initialQuery,
    ),
  );
  if (picked != null) await picked.run();
}

class CommandPalette extends StatefulWidget {
  const CommandPalette({
    super.key,
    required this.items,
    this.search,
    this.initialQuery = '',
  });

  final List<PaletteItem> items;
  final PaletteSearch? search;
  final String initialQuery;

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  late final _text = TextEditingController(text: widget.initialQuery);
  final _scroll = ScrollController();
  List<PaletteItem> _found = const [];
  List<PaletteItem> _extra = const [];
  int _index = 0;
  Timer? _debounce;
  int _query = 0;

  @override
  void initState() {
    super.initState();
    _filter();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter() {
    final q = _text.text.trim();
    setState(() {
      // Data results belong to the previous text: drop them until the new
      // search answers, so Enter never opens a stale result.
      _extra = const [];
      _found = q.isEmpty
          ? widget.items
          : [
              for (final i in widget.items)
                if (ArabicSearchUtils.matches(
                  '${i.title} ${i.subtitle ?? ''} ${i.keywords}',
                  q,
                ))
                  i,
            ];
      _index = 0;
    });
    _debounce?.cancel();
    final search = widget.search;
    if (search == null) return;
    final ticket = ++_query;
    _debounce = Timer(const Duration(milliseconds: 160), () async {
      List<PaletteItem> extra;
      try {
        extra = await search(q);
      } catch (_) {
        extra = const [];
      }
      if (mounted && ticket == _query) setState(() => _extra = extra);
    });
  }

  List<PaletteItem> get _all => [..._extra, ..._found];

  void _move(int d) {
    final n = _all.length;
    if (n == 0) return;
    setState(() => _index = (_index + d) % n);
    const h = 48.0;
    if (_scroll.hasClients) {
      final top = _index * h;
      final pos = _scroll.position;
      if (top < pos.pixels) _scroll.jumpTo(top);
      if (top + h > pos.pixels + pos.viewportDimension) {
        _scroll.jumpTo(
          (top + h - pos.viewportDimension).clamp(0, pos.maxScrollExtent),
        );
      }
    }
  }

  bool _done = false;

  void _pick([int? i]) {
    if (_done) return;
    final all = _all;
    final at = i ?? _index;
    if (at < 0 || at >= all.length) return;
    _done = true;
    Navigator.pop(context, all[at]);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final all = _all;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: size.height < 600 ? 16 : 72),
        child: Material(
          key: const ValueKey('command_palette'),
          color: cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: DesktopTokens.brLarge,
            side: BorderSide(color: DesktopTokens.borderOf(context)),
          ),
          clipBehavior: Clip.antiAlias,
          elevation: 8,
          shadowColor: Colors.black26,
          child: SizedBox(
            width: (size.width - 48).clamp(320, 640),
            height: (size.height - 120).clamp(260, 520),
            child: Column(
              children: [
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                        _move(1),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                        _move(-1),
                    const SingleActivator(LogicalKeyboardKey.enter): _pick,
                    const SingleActivator(LogicalKeyboardKey.numpadEnter):
                        _pick,
                  },
                  child: TextField(
                    key: const ValueKey('command_palette_field'),
                    controller: _text,
                    autofocus: true,
                    onChanged: (_) => _filter(),
                    onSubmitted: (_) => _pick(),
                    decoration: InputDecoration(
                      hintText: l.paletteHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: all.isEmpty
                      ? Center(child: Text(l.paletteNoResults))
                      : Scrollbar(
                          controller: _scroll,
                          thumbVisibility: true,
                          child: ListView.builder(
                            controller: _scroll,
                            itemExtent: 48,
                            itemCount: all.length,
                            itemBuilder: (ctx, i) {
                              final it = all[i];
                              final sel = i == _index;
                              return InkWell(
                                key: ValueKey('palette_item_$i'),
                                onTap: () => _pick(i),
                                hoverColor: DesktopTokens.hoverOf(ctx),
                                child: Container(
                                  color: sel
                                      ? DesktopTokens.selectedOf(ctx)
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        it.icon,
                                        size: 20,
                                        color: sel
                                            ? cs.primary
                                            : DesktopTokens.mutedOf(ctx),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text.rich(
                                          TextSpan(
                                            text: it.title,
                                            children: [
                                              if (it.subtitle != null)
                                                TextSpan(
                                                  text: '   ${it.subtitle}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        DesktopTokens.mutedOf(
                                                          ctx,
                                                        ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        it.group,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: DesktopTokens.mutedOf(ctx),
                                        ),
                                      ),
                                      if (it.keys != null) ...[
                                        const SizedBox(width: 8),
                                        ShortcutHint(it.keys!),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    l.paletteFooter,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: DesktopTokens.mutedOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
