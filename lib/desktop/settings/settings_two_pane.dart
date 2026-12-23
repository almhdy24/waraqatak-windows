import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../utils/arabic_search_utils.dart';
import '../../widgets/responsive.dart';
import '../desktop_tokens.dart';

/// A settings section heading. The two-pane layout splits the settings list
/// at these markers; the one-column layout shows them as before.
class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 6),
    child: Text(
      title,
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.bold,
        fontSize: 13,
      ),
    ),
  );
}

/// Texts found in a settings widget (tile titles and subtitles) for search.
@visibleForTesting
List<String> settingsTexts(Widget w) {
  final out = <String>[];
  void walk(Widget? w) {
    switch (w) {
      case null:
        return;
      case Text(:final data?):
        out.add(data);
      case ListTile(:final title, :final subtitle):
        walk(title);
        walk(subtitle);
      case SwitchListTile(:final title, :final subtitle):
        walk(title);
        walk(subtitle);
      case CheckboxListTile(:final title, :final subtitle):
        walk(title);
        walk(subtitle);
      case Padding(:final child):
        walk(child);
      case Card(:final child):
        walk(child);
      case Column(:final children):
        children.forEach(walk);
      case SettingsSectionTitle(:final title):
        out.add(title);
      default:
        return;
    }
  }

  walk(w);
  return out;
}

class _Section {
  _Section(this.title, this.widgets);
  final String title;
  final List<Widget> widgets;
  late final String text = [
    title,
    for (final w in widgets) ...settingsTexts(w),
  ].join(' ');
}

/// Settings as two panes on wide windows: a searchable category list on the
/// start side and the chosen category's settings beside it. Narrow windows
/// keep the single scrolling list.
class SettingsTwoPane extends StatefulWidget {
  const SettingsTwoPane({super.key, required this.children});
  final List<Widget> children;

  @override
  State<SettingsTwoPane> createState() => _SettingsTwoPaneState();
}

class _SettingsTwoPaneState extends State<SettingsTwoPane> {
  final _search = TextEditingController();
  int _selected = 0;

  /// The user clicked a category while searching: show that one only.
  bool _picked = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Section> _sections(AppLocalizations l) {
    final out = [_Section(l.settingsAll, <Widget>[])];
    for (final w in widget.children) {
      if (w is SettingsSectionTitle) {
        out.add(_Section(w.title, []));
      } else {
        out.last.widgets.add(w);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        // UX-3: two panes down to 760 px (911x512 windows keep search and
        // categories).
        if (box.maxWidth < 760) {
          return ResponsiveCenter(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: widget.children,
            ),
          );
        }
        final sections = _sections(l);
        final q = _search.text.trim();
        final matches = [
          for (final (i, s) in sections.indexed)
            if (q.isEmpty || i > 0 && ArabicSearchUtils.matches(s.text, q)) i,
        ];
        final selected = matches.contains(_selected)
            ? _selected
            : (matches.isEmpty ? -1 : matches.first);
        final cs = Theme.of(context).colorScheme;
        final List<Widget> body;
        if (selected < 0) {
          body = [
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(l.settingsNoMatch, textAlign: TextAlign.center),
            ),
          ];
        } else if (selected == 0 && q.isEmpty) {
          // "All settings": the first group (profile, licence) and every
          // section, as the one-column list.
          body = widget.children;
        } else if (q.isNotEmpty && !(_picked && selected > 0)) {
          body = [
            for (final i in matches) ...[
              SettingsSectionTitle(sections[i].title),
              ...sections[i].widgets,
            ],
          ];
        } else {
          body = [
            SettingsSectionTitle(sections[selected].title),
            ...sections[selected].widgets,
          ];
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const ValueKey('settings_categories'),
              width: box.maxWidth < 1000 ? 200 : 260,
              decoration: BoxDecoration(
                border: BorderDirectional(
                  end: BorderSide(color: DesktopTokens.borderOf(context)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      key: const ValueKey('settings_search'),
                      controller: _search,
                      onChanged: (_) => setState(() => _picked = false),
                      decoration: InputDecoration(
                        hintText: l.settingsSearch,
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: [
                        for (final i in matches)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1),
                            child: Material(
                              color: i == selected
                                  ? DesktopTokens.selectedOf(context)
                                  : Colors.transparent,
                              borderRadius: DesktopTokens.br,
                              child: InkWell(
                                key: ValueKey('settings_cat_$i'),
                                borderRadius: DesktopTokens.br,
                                onTap: () => setState(() {
                                  _selected = i;
                                  _picked = true;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Text(
                                    sections[i].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: i == selected ? cs.primary : null,
                                      fontWeight: i == selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DesktopTokens.maxForm,
                  ),
                  child: ListView(
                    key: ValueKey('settings_pane_$selected$q'),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: body,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
