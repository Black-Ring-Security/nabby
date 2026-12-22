import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/session.dart';
import '../services/settings.dart';
import '../services/sftp_files.dart';
import 'dialogs.dart';

/// Presentation and navigation for one directory. All network mutations
/// remain with the owning SFTP tab.
class SftpBrowser extends StatefulWidget {
  const SftpBrowser({
    super.key,
    required this.profile,
    required this.session,
    required this.path,
    required this.home,
    required this.items,
    required this.loading,
    required this.uploading,
    required this.onOpen,
    required this.onGoTo,
    required this.onRefresh,
    required this.onTap,
    required this.onActions,
    required this.onNewFolder,
    required this.onNewFile,
    required this.onUpload,
    required this.transfers,
  });

  final SshProfile profile;
  final SftpSession? session;
  final String path;
  final String home;
  final List<SftpName> items;
  final bool loading;
  final bool uploading;
  final ValueChanged<String> onOpen;
  final VoidCallback onGoTo;
  final Future<void> Function() onRefresh;
  final ValueChanged<SftpName> onTap;
  final ValueChanged<SftpName> onActions;
  final VoidCallback onNewFolder;
  final VoidCallback onNewFile;
  final VoidCallback onUpload;
  final Widget? transfers;

  @override
  State<SftpBrowser> createState() => _SftpBrowserState();
}

enum _Action { hidden, goTo, copy, refresh, newFile, newFolder, upload }

class _SftpBrowserState extends State<SftpBrowser> {
  final _search = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  final _history = <String>[];
  String? _backTarget;
  bool _searching = false;
  bool _ready = false;
  (List<SftpName>, String, bool, FileSort)? _cacheKey;
  List<SftpName> _visible = [];

  @override
  void initState() {
    super.initState();
    widget.session?.handleBack = _back;
    _ready = !widget.loading;
  }

  @override
  void didUpdateWidget(SftpBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) {
      if (_ready && widget.path != _backTarget) {
        if (_history.isNotEmpty && _history.last == widget.path) {
          _history.removeLast();
        } else {
          _history.add(oldWidget.path);
          if (_history.length > 100) _history.removeAt(0);
        }
      }
      _searching = false;
      _search.clear();
    }
    if (!widget.loading) {
      _ready = true;
      _backTarget = null;
    }
  }

  @override
  void dispose() {
    widget.session?.handleBack = null;
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _back() {
    if (_searching) {
      _closeSearch();
      return true;
    }
    if (_history.isEmpty || widget.loading) return false;
    // A previous directory may have been deleted or become inaccessible.
    // Consume it once so a failed listing cannot trap Back on the same path.
    _backTarget = _history.removeLast();
    widget.onOpen(_backTarget!);
    return true;
  }

  void _closeSearch() {
    _search.clear();
    setState(() => _searching = false);
    FocusScope.of(context).unfocus();
  }

  void _filter() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final (hidden, sort) = context.select<AppSettings, (bool, FileSort)>(
      (s) => (s.showHiddenFiles, s.fileSort),
    );
    final key = (widget.items, _search.text, hidden, sort);
    if (_cacheKey != key) {
      _visible = visibleFiles(
        widget.items,
        sort: sort,
        showHidden: hidden,
        query: _search.text,
      );
      _cacheKey = key;
    }
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxHeight < 54) return const SizedBox.shrink();
        final compact = bounds.maxHeight < 252 || _searching;
        return Column(
          children: [
            Material(
              color: theme.colorScheme.surface,
              child: Column(
                children: [
                  _toolbar(hidden, sort, compact),
                  if (!compact) _breadcrumbs(),
                ],
              ),
            ),
            if (widget.loading)
              const LinearProgressIndicator(minHeight: 2)
            else
              const Divider(),
            if (widget.transfers != null && bounds.maxHeight >= 180)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: bounds.maxHeight * .25),
                child: widget.transfers,
              ),
            Expanded(child: _listing(hidden)),
            if (!compact) _actions(),
          ],
        );
      },
    );
  }

  Widget _toolbar(bool hidden, FileSort sort, bool compact) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final settings = context.read<AppSettings>();
    final cs = theme.colorScheme;
    if (_searching) {
      return Row(
        children: [
          IconButton(
            tooltip: l10n.closeSearch,
            icon: const Icon(Icons.arrow_back),
            onPressed: _closeSearch,
          ),
          Expanded(
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) => _filter(),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l10n.searchFiles,
                filled: false,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.clear,
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _filter();
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${_visible.length}',
              style: theme.textTheme.labelMedium,
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        const SizedBox(width: 14),
        Expanded(
          child: InkWell(
            onTap: widget.loading ? null : widget.onGoTo,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.profile.address,
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (compact)
                  Text(
                    widget.path,
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.home,
          icon: const Icon(Icons.home_outlined),
          onPressed: widget.loading ? null : () => widget.onOpen(widget.home),
        ),
        IconButton(
          tooltip: l10n.searchFiles,
          icon: const Icon(Icons.search_rounded),
          onPressed: () => setState(() => _searching = true),
        ),
        PopupMenuButton<Object>(
          tooltip: l10n.folderActions,
          icon: const Icon(Icons.tune_rounded),
          onSelected: (value) async {
            switch (value) {
              case FileSort choice:
                await settings.update((s) => s.fileSort = choice);
              case _Action.hidden:
                await settings.update((s) => s.showHiddenFiles = !hidden);
              case _Action.copy:
                await Clipboard.setData(ClipboardData(text: widget.path));
                toast(l10n.pathCopied);
              case _Action.refresh:
                await widget.onRefresh();
              case _Action.goTo:
                widget.onGoTo();
              case _Action.newFile:
                widget.onNewFile();
              case _Action.newFolder:
                widget.onNewFolder();
              case _Action.upload:
                widget.onUpload();
            }
          },
          itemBuilder: (_) => [
            CheckedPopupMenuItem(
              value: _Action.hidden,
              checked: hidden,
              child: Text(l10n.showHiddenFiles),
            ),
            const PopupMenuDivider(),
            for (final option in FileSort.values)
              CheckedPopupMenuItem(
                value: option,
                checked: sort == option,
                child: Text(switch (option) {
                  FileSort.name => l10n.sortByName,
                  FileSort.size => l10n.sortBySize,
                  FileSort.date => l10n.sortByDate,
                }),
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: _Action.goTo,
              enabled: !widget.loading,
              child: Text(l10n.goToPath),
            ),
            PopupMenuItem(
              value: _Action.copy,
              child: Text(l10n.copyCurrentPath),
            ),
            PopupMenuItem(
              value: _Action.refresh,
              enabled: !widget.loading,
              child: Text(l10n.refresh),
            ),
            if (compact && !widget.loading) ...[
              PopupMenuItem(value: _Action.newFile, child: Text(l10n.newFile)),
              PopupMenuItem(
                value: _Action.newFolder,
                child: Text(l10n.newFolder),
              ),
              PopupMenuItem(
                value: _Action.upload,
                enabled: !widget.uploading,
                child: Text(l10n.upload),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _breadcrumbs() {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final paths = <String, String>{'/': '/'};
    var full = '';
    for (final part
        in widget.path.split('/').where((part) => part.isNotEmpty)) {
      full = '$full/$part';
      paths[full] = part;
    }
    // File paths always run from root on the left to the child on the right.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.upOneFolder,
            icon: const Icon(Icons.arrow_upward_rounded, size: 20),
            onPressed: widget.path == '/' || widget.loading
                ? null
                : () => widget.onOpen(parentPath(widget.path)),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  for (final path in paths.entries) ...[
                    if (path.key != '/')
                      Icon(Icons.chevron_right, size: 16, color: cs.outline),
                    TextButton(
                      onPressed: () => widget.onOpen(path.key),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(36, 44),
                        foregroundColor: path.key == widget.path
                            ? cs.onSurface
                            : cs.primary,
                      ),
                      child: Text(
                        path.value,
                        style: const TextStyle(fontFamily: 'SourceCodePro'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.goToPath,
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: widget.loading ? null : widget.onGoTo,
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.newFile,
                  onPressed: widget.loading ? null : widget.onNewFile,
                  icon: const Icon(Icons.note_add_outlined),
                ),
                IconButton(
                  tooltip: l10n.newFolder,
                  onPressed: widget.loading ? null : widget.onNewFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.icon(
                      onPressed: widget.loading || widget.uploading
                          ? null
                          : widget.onUpload,
                      icon: const Icon(Icons.file_upload_outlined),
                      label: Text(l10n.upload),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listing(bool hidden) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final cs = theme.colorScheme;
    final filterEmpty = _search.text.trim().isNotEmpty;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        key: ValueKey(widget.path),
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: _visible.isEmpty && !widget.loading ? 1 : _visible.length,
        itemBuilder: (ctx, i) {
          if (_visible.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Icon(
                    filterEmpty
                        ? Icons.search_off_rounded
                        : Icons.folder_open_rounded,
                    color: cs.primary,
                    size: 42,
                  ),
                  const SizedBox(height: 12),
                  if (filterEmpty)
                    Text(l10n.noFileMatches, textAlign: TextAlign.center)
                  else if (widget.items.isEmpty)
                    Text(l10n.emptyFolder),
                  if (!hidden &&
                      widget.items.any((e) => e.filename.startsWith('.')))
                    TextButton.icon(
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: Text(l10n.showHiddenFiles),
                      onPressed: () => context.read<AppSettings>().update(
                        (s) => s.showHiddenFiles = true,
                      ),
                    ),
                  if (filterEmpty)
                    TextButton(
                      onPressed: _closeSearch,
                      child: Text(l10n.clear),
                    ),
                ],
              ),
            );
          }
          final entry = _visible[i];
          final dir = entry.attr.isDirectory;
          final time = entry.attr.modifyTime;
          final date = time == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(time * 1000);
          final localizations = MaterialLocalizations.of(ctx);
          final size = formatSize(entry.attr.size);
          final parts = [
            if (!dir && size.isNotEmpty)
              Directionality.of(ctx) == TextDirection.rtl
                  ? '\u2066$size\u2069'
                  : size,
            if (date != null) localizations.formatShortDate(date),
            if (date != null)
              localizations.formatTimeOfDay(
                TimeOfDay.fromDateTime(date),
                alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(ctx),
              ),
          ];
          return ListTile(
            key: ValueKey(entry.filename),
            contentPadding: const EdgeInsetsDirectional.only(start: 18, end: 6),
            leading: Icon(
              dir
                  ? Icons.folder_rounded
                  : entry.attr.isSymbolicLink
                  ? Icons.link_rounded
                  : _iconFor(entry.filename),
              color: dir ? cs.primary : cs.onSurfaceVariant,
              size: 26,
            ),
            title: Text(
              entry.filename,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: theme.textTheme.titleSmall,
            ),
            subtitle: parts.isEmpty
                ? null
                : Text(
                    parts.join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
            onTap: widget.loading ? null : () => widget.onTap(entry),
            onLongPress: () => widget.onActions(entry),
            trailing: IconButton(
              tooltip: localizations.showMenuTooltip,
              icon: const Icon(Icons.more_vert, size: 21),
              onPressed: () => widget.onActions(entry),
            ),
          );
        },
      ),
    );
  }

  IconData _iconFor(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'png' ||
      'jpg' ||
      'jpeg' ||
      'gif' ||
      'webp' ||
      'svg' => Icons.image_outlined,
      'zip' ||
      'gz' ||
      'tar' ||
      'tgz' ||
      'xz' ||
      'bz2' ||
      '7z' ||
      'rar' => Icons.archive_outlined,
      'sh' ||
      'py' ||
      'js' ||
      'ts' ||
      'dart' ||
      'go' ||
      'rs' ||
      'c' ||
      'cpp' ||
      'java' ||
      'php' ||
      'rb' => Icons.code,
      'json' ||
      'yaml' ||
      'yml' ||
      'toml' ||
      'ini' ||
      'conf' ||
      'env' ||
      'xml' => Icons.settings_applications_outlined,
      'log' || 'txt' || 'md' => Icons.article_outlined,
      'mp4' || 'mkv' || 'mov' || 'avi' => Icons.movie_outlined,
      'mp3' || 'wav' || 'flac' || 'ogg' => Icons.audiotrack_outlined,
      'pdf' => Icons.picture_as_pdf_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }
}

String formatSize(int? bytes) {
  if (bytes == null) return '';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return i == 0
      ? '$bytes B'
      : '${v.toStringAsFixed(v < 10 ? 1 : 0)} ${units[i]}';
}
