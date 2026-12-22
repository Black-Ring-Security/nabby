import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:xterm/xterm.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/color_schemes.dart';
import '../services/session.dart';
import '../services/settings.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'extra_keys.dart';
import 'linux_env_screen.dart';
import 'profile_edit_screen.dart' show editForward;
import 'sftp_screen.dart';

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final Map<InteractiveTerminalSession, FocusNode> _focus = {};
  final Set<InteractiveTerminalSession> _selectMode = {};
  final Map<int, Offset> _pointers = {};
  double? _pinchStartDistance;
  double _pinchStartFont = 13;

  /// Live font size while pinching; persisted once when the gesture ends.
  double? _pinchFont;
  bool _pinching = false;
  InteractiveTerminalSession? _focusedTerminal;
  bool _popScheduled = false;

  @override
  void initState() {
    super.initState();
    if (context.read<AppSettings>().keepScreenOn) WakelockPlus.enable();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  FocusNode _focusFor(InteractiveTerminalSession s) {
    return _focus.putIfAbsent(s, () {
      final node = FocusNode();
      node.addListener(() {
        if (node.hasFocus || !mounted) return;
        // Losing focus (tab switch, keyboard hidden) drops latched modifiers.
        // Deferred: focus can change during build, and clearLatches notifies.
        scheduleMicrotask(() {
          if (!mounted) return;
          if (context.read<SessionManager>().sessions.contains(s)) {
            s.clearLatches();
          }
        });
      });
      return node;
    });
  }

  /// Moves focus and the text-input client to the active terminal when the
  /// active tab changes, so typing never goes to a hidden terminal.
  void _syncActiveTerminal(InteractiveTerminalSession? terminal) {
    if (terminal == _focusedTerminal) return;
    final previous = _focusedTerminal;
    _focusedTerminal = terminal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (previous != null) {
        _focus[previous]?.unfocus();
        if (context.read<SessionManager>().sessions.contains(previous)) {
          previous.clearLatches();
        }
      }
      if (terminal == null) {
        SystemChannels.textInput.invokeMethod('TextInput.hide');
        return;
      }
      if (_selectMode.contains(terminal) || _pinching) return;
      _focusFor(terminal).requestFocus();
    });
  }

  /// Single guarded pop path for closing the last tab: popping directly from
  /// [_closeTab] and again from the post-frame callback would pop Home too.
  void _schedulePop() {
    if (_popScheduled) return;
    _popScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _popScheduled = false;
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.maybePop(context);
    });
  }

  Future<void> _paste(InteractiveTerminalSession s) async {
    final l10n = AppLocalizations.of(context);
    final warn = context.read<AppSettings>().warnOnMultilinePaste;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    if (warn && text.contains('\n')) {
      final lines = text.split('\n').length;
      if (!await confirm(
        l10n.pasteMultipleLinesTitle,
        l10n.pasteMultipleLinesMessage(lines),
        ok: l10n.paste,
      )) {
        return;
      }
    }
    // Latched CTRL/ALT must not transform pasted text.
    s.clearLatches();
    s.terminal.paste(text);
  }

  void _copy(InteractiveTerminalSession s) {
    final l10n = AppLocalizations.of(context);
    final sel = s.controller.selection;
    if (sel == null) {
      toast(l10n.nothingSelected);
      return;
    }
    Clipboard.setData(ClipboardData(text: s.terminal.buffer.getText(sel)));
    s.controller.clearSelection();
    toast(l10n.copied);
  }

  void _selectAll(InteractiveTerminalSession s) {
    final b = s.terminal.buffer;
    s.controller.setSelection(
      b.createAnchor(0, 0),
      b.createAnchor(s.terminal.viewWidth, b.lines.length - 1),
    );
  }

  /// Selection mode hides the keyboard so long-press/drag selecting text does
  /// not fight with the keyboard resizing the terminal.
  void _toggleSelectMode(InteractiveTerminalSession s, {bool? on}) {
    final enable = on ?? !_selectMode.contains(s);
    setState(() {
      if (enable) {
        _selectMode.add(s);
      } else {
        _selectMode.remove(s);
        s.controller.clearSelection();
      }
    });
    if (enable) {
      FocusManager.instance.primaryFocus?.unfocus();
      SystemChannels.textInput.invokeMethod('TextInput.hide');
    } else {
      // Leaving selection mode must restore typing, not just the selection UI.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (context.read<SessionManager>().active != s) return;
        _focusFor(s).requestFocus();
        SystemChannels.textInput.invokeMethod('TextInput.show');
      });
    }
  }

  Future<void> _closeTab(SessionTab s) async {
    final l10n = AppLocalizations.of(context);
    final mgr = context.read<SessionManager>();
    if (context.read<AppSettings>().confirmClose &&
        s.state == SessionState.connected) {
      if (!await confirm(
        l10n.closeTab,
        l10n.disconnectFrom(s.profile.displayName),
        ok: l10n.close,
      )) {
        return;
      }
    }
    if (s is InteractiveTerminalSession) {
      _selectMode.remove(s);
      if (_focusedTerminal == s) _focusedTerminal = null;
      _focus.remove(s)?.dispose();
    }
    await mgr.closeSession(s);
    // The build method schedules a single guarded pop when no tabs are left.
  }

  Future<void> _newTab() async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    final mgr = context.read<SessionManager>();
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        builder: (ctx, sc) => ListView(
          controller: sc,
          children: [
            ListTile(
              title: Text(
                l10n.openNewTab,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.phonelink_setup),
              title: Text(l10n.localTerminal),
              subtitle: Text(l10n.androidShellSubtitle),
              onTap: () => Navigator.pop(ctx, 'local'),
            ),
            ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: Text(l10n.linuxEnv),
              subtitle: Text(l10n.linuxEnvTabSubtitle),
              onTap: () => Navigator.pop(ctx, 'linux'),
            ),
            if (mgr.activeTerminal != null)
              ListTile(
                leading: const Icon(Icons.copy_all),
                title: Text(
                  l10n.duplicateTabNamed(mgr.activeTerminal!.profile.displayName),
                ),
                onTap: () => Navigator.pop(ctx, mgr.activeTerminal),
              ),
            const Divider(),
            for (final p in store.profiles)
              ListTile(
                leading: CircleAvatar(
                  radius: 6,
                  backgroundColor: Color(
                    p.color ?? Theme.of(ctx).colorScheme.primary.toARGB32(),
                  ),
                ),
                title: Text(p.displayName),
                subtitle: Text(p.address),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'local') {
      mgr.openLocalShell();
    } else if (choice == 'linux') {
      await mgr.linuxEnv.refresh();
      if (!mounted) return;
      if (mgr.linuxEnv.isReady) {
        mgr.openLinuxEnv();
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const LinuxEnvScreen()),
        );
      }
    } else if (choice is InteractiveTerminalSession) {
      mgr.duplicate(choice);
    } else if (choice is SshProfile) {
      mgr.open(choice);
    }
  }

  void _onPointerDown(PointerDownEvent e) {
    if (context.read<SessionManager>().active is! InteractiveTerminalSession) {
      return;
    }
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      final pts = _pointers.values.toList();
      _pinchStartDistance = (pts[0] - pts[1]).distance;
      _pinchStartFont = context.read<AppSettings>().fontSize;
      _pinchFont = _pinchStartFont;
      // A second finger means a pinch, not typing: drop the soft keyboard for
      // the duration of the gesture.
      SystemChannels.textInput.invokeMethod('TextInput.hide');
      setState(() => _pinching = true);
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2 &&
        _pinchStartDistance != null &&
        _pinchStartDistance! > 0) {
      final pts = _pointers.values.toList();
      final scale = (pts[0] - pts[1]).distance / _pinchStartDistance!;
      final size = (_pinchStartFont * scale).clamp(6.0, 32.0).roundToDouble();
      // Preview only: writing settings on every step would persist the whole
      // settings JSON dozens of times per gesture.
      if (size != _pinchFont) setState(() => _pinchFont = size);
    }
  }

  void _onPointerUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length >= 2) return;
    _pinchStartDistance = null;
    if (!_pinching) return;
    final font = _pinchFont;
    setState(() {
      _pinching = false;
      _pinchFont = null;
    });
    if (font != null && font != context.read<AppSettings>().fontSize) {
      context.read<AppSettings>().update((s) => s.fontSize = font);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mgr = context.watch<SessionManager>();
    final settings = context.watch<AppSettings>();
    final active = mgr.active;
    if (active == null) {
      // All tabs were closed (e.g. "Disconnect all" from the notification).
      _schedulePop();
      return Scaffold(
        body: Center(
          child: Text(AppLocalizations.of(context).noOpenSessions),
        ),
      );
    }
    final scheme = ColorSchemes.byName(
      active.profile.colorScheme ?? settings.colorScheme,
    );
    final theme = scheme.toTerminalTheme();

    final InteractiveTerminalSession? terminal =
        active is InteractiveTerminalSession ? active : null;
    final showExtraKeys = terminal != null &&
        settings.showExtraKeys &&
        !_selectMode.contains(terminal);
    _syncActiveTerminal(terminal);

    return Scaffold(
      backgroundColor: scheme.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TabStrip(
              manager: mgr,
              onClose: _closeTab,
              onNew: _newTab,
              menu: terminal != null ? _menu(terminal) : _sftpMenu(active),
            ),
            if (active.state == SessionState.connecting)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: Listener(
                onPointerDown: _onPointerDown,
                onPointerMove: _onPointerMove,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerUp,
                child: IndexedStack(
                  // Index by tab identity, never by a raw counter, so the
                  // visible child always matches the selected tab.
                  index: mgr.sessions.indexOf(active),
                  children: [
                    for (final t in mgr.sessions)
                      // Hidden tabs must not keep focus or a text-input client.
                      ExcludeFocus(
                        key: ObjectKey(t),
                        excluding: t != active,
                        child: t is InteractiveTerminalSession
                            ? _SessionView(
                                session: t,
                                focusNode: _focusFor(t),
                                theme: ColorSchemes.byName(
                                  t.profile.colorScheme ??
                                      settings.colorScheme,
                                ).toTerminalTheme(),
                                settings: settings,
                                isActive: t == active,
                                selectMode: _selectMode.contains(t),
                                pinching: _pinching,
                                fontSize: t == active
                                    ? (_pinchFont ?? settings.fontSize)
                                    : settings.fontSize,
                              )
                            : t is SftpSession
                            ? SftpScreen(
                                profile: t.profile,
                                embedded: true,
                                session: t,
                              )
                            // Keeps one child per session if a new tab kind is
                            // ever added, so indices cannot drift.
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
            if (terminal != null && terminal.activeForwards.isNotEmpty)
              Container(
                width: double.infinity,
                color: theme.background,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  '⇄ ${terminal.activeForwards.join('   ')}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: theme.brightBlack),
                ),
              ),
            if (terminal != null)
              _selectionBar(terminal, bottomSafeArea: !showExtraKeys),
            if (showExtraKeys)
              ListenableBuilder(
                listenable: terminal,
                builder: (_, _) => ExtraKeysBar(
                  session: terminal,
                  onPaste: () => _paste(terminal),
                  onSelect: () => _toggleSelectMode(terminal, on: true),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _selectionBar(
    InteractiveTerminalSession s, {
    required bool bottomSafeArea,
  }) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: s.controller,
      builder: (_, _) {
        final hasSelection = s.controller.selection != null;
        final selecting = _selectMode.contains(s);
        if (!hasSelection && !selecting) return const SizedBox.shrink();
        return Material(
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            top: false,
            // The extra keys bar already handles the bottom inset when shown.
            bottom: bottomSafeArea,
            child: Row(
              children: [
                if (selecting)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.text_fields, size: 16),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              l10n.dragToSelect,
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (hasSelection)
                  IconButton(
                    tooltip: l10n.copySelection,
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () => _copy(s),
                  ),
                IconButton(
                  tooltip: l10n.selectAll,
                  icon: const Icon(Icons.select_all, size: 20),
                  onPressed: () => _selectAll(s),
                ),
                if (selecting)
                  TextButton(
                    onPressed: () => _toggleSelectMode(s, on: false),
                    child: Text(l10n.done),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sftpMenu(SessionTab s) => PopupMenuButton<String>(
    icon: const Icon(Icons.more_vert, size: 20),
    onSelected: (v) {
      if (v == 'close') _closeTab(s);
    },
    itemBuilder: (_) => [
      PopupMenuItem(
          value: 'close',
          child: _MenuRow(Icons.close, AppLocalizations.of(context).closeTab)),
    ],
  );

  Widget _menu(InteractiveTerminalSession s) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (v) async {
        final settings = context.read<AppSettings>();
        switch (v) {
          case 'sftp':
            context.read<SessionManager>().openSftp(s.profile);
          case 'paste':
            _paste(s);
          case 'copy':
            _copy(s);
          case 'select':
            _toggleSelectMode(s, on: true);
          case 'selectall':
            _selectAll(s);
          case 'keyboard':
            _focusFor(s).requestFocus();
            SystemChannels.textInput.invokeMethod('TextInput.show');
          case 'bigger':
            settings.update((x) => x.fontSize = (x.fontSize + 1).clamp(6, 32));
          case 'smaller':
            settings.update((x) => x.fontSize = (x.fontSize - 1).clamp(6, 32));
          case 'keys':
            settings.update((x) => x.showExtraKeys = !x.showExtraKeys);
          case 'forward':
            final f = await editForward(context, null);
            if (f != null) await s.addForward(f);
          case 'clear':
            s.terminal.buffer.clear();
            s.terminal.buffer.setCursor(0, 0);
            s.terminal.textInput('\x0c');
          case 'reconnect':
            s.connect();
          case 'duplicate':
            context.read<SessionManager>().duplicate(s);
          case 'close':
            _closeTab(s);
        }
      },
      itemBuilder: (_) => [
        if (s.supportsSftp)
          PopupMenuItem(
            value: 'sftp',
            child: _MenuRow(Icons.folder_open, l10n.sftpFiles),
          ),
        PopupMenuItem(
          value: 'paste',
          child: _MenuRow(Icons.content_paste, l10n.paste),
        ),
        PopupMenuItem(
          value: 'copy',
          child: _MenuRow(Icons.copy, l10n.copySelection),
        ),
        PopupMenuItem(
          value: 'select',
          child: _MenuRow(Icons.text_fields, l10n.selectText),
        ),
        PopupMenuItem(
          value: 'selectall',
          child: _MenuRow(Icons.select_all, l10n.selectAll),
        ),
        PopupMenuItem(
          value: 'keyboard',
          child: _MenuRow(Icons.keyboard, l10n.showKeyboard),
        ),
        PopupMenuItem(
          value: 'bigger',
          child: _MenuRow(Icons.zoom_in, l10n.biggerFont),
        ),
        PopupMenuItem(
          value: 'smaller',
          child: _MenuRow(Icons.zoom_out, l10n.smallerFont),
        ),
        PopupMenuItem(
          value: 'keys',
          child: _MenuRow(Icons.keyboard_alt_outlined, l10n.toggleExtraKeys),
        ),
        if (s.supportsForwards && s.state == SessionState.connected)
          PopupMenuItem(
            value: 'forward',
            child: _MenuRow(Icons.swap_horiz, l10n.addPortForward),
          ),
        PopupMenuItem(
          value: 'clear',
          child: _MenuRow(Icons.cleaning_services, l10n.clear),
        ),
        PopupMenuItem(
          value: 'reconnect',
          child: _MenuRow(Icons.refresh, l10n.reconnect),
        ),
        PopupMenuItem(
          value: 'duplicate',
          child: _MenuRow(Icons.copy_all, l10n.duplicateTab),
        ),
        PopupMenuItem(
          value: 'close',
          child: _MenuRow(Icons.close, l10n.closeTab),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(label)],
  );
}

class _SessionView extends StatelessWidget {
  const _SessionView({
    required this.session,
    required this.focusNode,
    required this.theme,
    required this.settings,
    required this.isActive,
    required this.selectMode,
    required this.pinching,
    required this.fontSize,
  });

  final InteractiveTerminalSession session;
  final FocusNode focusNode;
  final TerminalTheme theme;
  final AppSettings settings;
  final bool isActive;
  final bool selectMode;
  final bool pinching;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      context: context,
      // The extra keys bar consumes the bottom inset; the terminal must not
      // pad for it a second time.
      removeBottom: true,
      child: TerminalView(
        session.terminal,
        controller: session.controller,
        focusNode: focusNode,
        autofocus: isActive && !selectMode && !pinching,
        theme: theme,
        padding: const EdgeInsets.all(4),
        cursorType: settings.cursorType,
        keyboardType: TextInputType.visiblePassword,
        keyboardAppearance: theme.background.computeLuminance() < 0.4
            ? Brightness.dark
            : Brightness.light,
        deleteDetection: true,
        // Hidden tabs must not resize their PTY; in selection mode or during a
        // pinch no text-input connection exists, so the soft keyboard stays
        // hidden.
        autoResize: isActive,
        hardwareKeyboardOnly: selectMode || pinching,
        textStyle: TerminalStyle(
          fontSize: fontSize,
          fontFamily: settings.fontFamily,
          fontFamilyFallback: const [
            'monospace',
            'Noto Sans Mono',
            'Noto Color Emoji',
          ],
        ),
      ),
    );
  }
}

class _TabStrip extends StatefulWidget {
  const _TabStrip({
    required this.manager,
    required this.onClose,
    required this.onNew,
    required this.menu,
  });

  final SessionManager manager;
  final void Function(SessionTab) onClose;
  final VoidCallback onNew;
  final Widget menu;

  @override
  State<_TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<_TabStrip> {
  final _scroll = ScrollController();
  static const _extent = 148.0;
  (SessionTab?, int, double)? _selection;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Reveal a new selection, but let the user browse other tabs without
  // snapping back when the session publishes a status or title update.
  void _revealActiveTab(double width) {
    final manager = widget.manager;
    final selection = (manager.active, manager.activeIndex, width);
    if (_selection == selection) return;
    _selection = selection;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _selection != selection) return;
      final position = _scroll.position;
      final start = selection.$2 * _extent;
      final end = start + _extent;
      final offset = position.pixels;
      final target = start < offset || _extent > position.viewportDimension
          ? start
          : end > offset + position.viewportDimension
          ? end - position.viewportDimension
          : offset;
      if (offset != target) {
        _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final manager = widget.manager;
    _revealActiveTab(MediaQuery.sizeOf(context).width);
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.hosts,
              icon: const Icon(Icons.arrow_back, size: 20),
              onPressed: () => Navigator.maybePop(context),
            ),
            Expanded(
              child: ReorderableListView.builder(
                scrollController: _scroll,
                itemExtent: _extent,
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                itemCount: manager.sessions.length,
                onReorderItem: manager.reorder,
                itemBuilder: (ctx, i) {
                  final s = manager.sessions[i];
                  final selected = i == manager.activeIndex;
                  final tag = Color(s.profile.color ?? cs.primary.toARGB32());
                  final dot = switch (s.state) {
                    SessionState.connected => Colors.greenAccent,
                    SessionState.connecting => Colors.amber,
                    SessionState.disconnected => Colors.grey,
                    SessionState.failed => Colors.redAccent,
                  };
                  return ReorderableDelayedDragStartListener(
                    key: ObjectKey(s),
                    index: i,
                    child: Semantics(
                      selected: selected,
                      button: true,
                      child: GestureDetector(
                        onTap: () => manager.activate(i),
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 4,
                          ),
                          padding: const EdgeInsetsDirectional.only(start: 10),
                          decoration: BoxDecoration(
                            color: selected
                                ? cs.primary.withValues(alpha: 0.18)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border(
                              bottom: BorderSide(
                                color: selected ? tag : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle, size: 8, color: dot),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  s.title,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: l10n.closeTab,
                                child: InkWell(
                                  onTap: () => widget.onClose(s),
                                  child: const SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Icon(Icons.close, size: 14),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            IconButton(
              tooltip: l10n.newTab,
              icon: const Icon(Icons.add, size: 20),
              onPressed: widget.onNew,
            ),
            widget.menu,
          ],
        ),
      ),
    );
  }
}
