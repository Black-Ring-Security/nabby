import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/color_schemes.dart';

/// A small fake prompt rendered in the scheme's colors.
class SchemePreview extends StatelessWidget {
  const SchemePreview({
    super.key,
    required this.scheme,
    this.compact = false,
    this.fontSize = 12,
    this.fontFamily = 'SourceCodePro',
    this.cursor,
  });

  final ColorScheme16 scheme;
  final bool compact;
  final double fontSize;
  final String fontFamily;
  final String? cursor;

  @override
  Widget build(BuildContext context) {
    final c = scheme.colors;
    TextSpan t(String s, Color col) => TextSpan(
      text: s,
      style: TextStyle(color: col),
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              // A stable preview prevents the slider moving under the finger.
              height: cursor == null ? null : 82,
              child: Align(
                alignment: Alignment.centerLeft,
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final short = bounds.maxWidth / fontSize < 14;
                    return Text.rich(
                      TextSpan(
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: fontSize,
                          height: 1.22,
                        ),
                        children: [
                          if (!short) ...[
                            t('admin', c[2]),
                            t('@', scheme.foreground),
                          ],
                          t('web', c[4]),
                          t(':', scheme.foreground),
                          t('~', c[6]),
                          t(' \$ ', scheme.foreground),
                          t('ls', scheme.foreground),
                          if (!short) t(' -la', c[3]),
                          if (cursor != null)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.bottom,
                              child: Container(
                                width: cursor == 'bar' ? 2 : fontSize * .6,
                                height: cursor == 'underline' ? 2 : fontSize,
                                color: scheme.cursor,
                              ),
                            ),
                          if (!compact) ...[
                            t('\nsrc', c[12]),
                            t('  run.sh', c[10]),
                            if (!short) ...[
                              t('  logs', c[1]),
                              t('  README', c[5]),
                            ],
                          ],
                        ],
                      ),
                      textScaler: cursor == null ? null : TextScaler.noScaling,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      maxLines: compact ? 1 : 2,
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final col in c)
                  Expanded(
                    child: Container(height: compact ? 6 : 10, color: col),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> pickScheme(
  BuildContext context,
  String? current, {
  bool allowDefault = false,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) =>
          _SchemePickerScreen(current: current, allowDefault: allowDefault),
    ),
  );
}

class _SchemePickerScreen extends StatefulWidget {
  const _SchemePickerScreen({this.current, this.allowDefault = false});

  final String? current;
  final bool allowDefault;

  @override
  State<_SchemePickerScreen> createState() => _SchemePickerScreenState();
}

class _SchemePickerScreenState extends State<_SchemePickerScreen> {
  final _query = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _reset() {
    _query.clear();
    setState(() => _filter = 'all');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final q = _query.text.trim().toLowerCase();
    final list = ColorSchemes.all.where((s) {
      if (q.isNotEmpty && !s.name.toLowerCase().contains(q)) return false;
      if (_filter == 'dark' && !s.isDark) return false;
      if (_filter == 'light' && s.isDark) return false;
      return true;
    }).toList();
    final selected = list.indexWhere((s) => s.name == widget.current);
    if (selected > 0) list.insert(0, list.removeAt(selected));
    final showDefault = widget.allowDefault && q.isEmpty && _filter == 'all';
    return Scaffold(
      appBar: AppBar(title: Text(l10n.colorSchemesTitle(list.length))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _query,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            hintText: l10n.searchSchemes,
                            suffixIcon: _query.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: l10n.clear,
                                    onPressed: () => setState(_query.clear),
                                    icon: const Icon(Icons.close),
                                  ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final entry in {
                              'all': l10n.all,
                              'dark': l10n.dark,
                              'light': l10n.light,
                            }.entries)
                              ChoiceChip(
                                showCheckmark: false,
                                label: Text(entry.value),
                                selected: _filter == entry.key,
                                onSelected: (_) =>
                                    setState(() => _filter = entry.key),
                              ),
                          ],
                        ),
                        if (showDefault)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            selected: widget.current == null,
                            leading: Icon(
                              widget.current == null
                                  ? Icons.check_circle
                                  : Icons.terminal,
                            ),
                            title: Text(l10n.useGlobalDefault),
                            subtitle: Text(l10n.followAppScheme),
                            onTap: () => Navigator.pop(context, ''),
                          ),
                      ],
                    ),
                  ),
                ),
                if (list.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text(
                            l10n.noMatches,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(l10n.changeSearch, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: _reset,
                            child: Text(l10n.clear),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    sliver: SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (ctx, index) {
                        final scheme = list[index];
                        final current = scheme.name == widget.current;
                        return Semantics(
                          button: true,
                          selected: current,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.pop(context, scheme.name),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          scheme.name,
                                          style: theme.textTheme.titleSmall,
                                        ),
                                      ),
                                      if (current)
                                        Icon(
                                          Icons.check_circle,
                                          size: 20,
                                          color: theme.colorScheme.primary,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ExcludeSemantics(
                                    child: SchemePreview(
                                      scheme: scheme,
                                      compact: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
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
