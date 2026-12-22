import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/color_schemes.dart';
import '../services/store.dart';
import 'color_choices.dart';
import 'dialogs.dart';
import 'keys_screen.dart';
import 'scheme_picker.dart';

const profileColors = [
  0xFF4E9AF1,
  0xFF5BC0BE,
  0xFF7BD389,
  0xFFF4D35E,
  0xFFF79D65,
  0xFFEE6C4D,
  0xFFE56B9A,
  0xFFB388EB,
  0xFF8D99AE,
];

typedef SavedHost = ({SshProfile profile, bool connect});

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, this.profile, this.initial});

  final SshProfile? profile;
  final SshProfile? initial;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final SshProfile p =
      (widget.profile ?? widget.initial)?.copy() ?? SshProfile();
  late final String _original;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: p.name);
  late final _group = TextEditingController(text: p.group);
  late final _host = TextEditingController(text: p.host);
  late final _port = TextEditingController(text: '${p.port}');
  late final _user = TextEditingController(text: p.user);
  final _password = TextEditingController();
  late final _startup = TextEditingController(text: p.startupCommand);
  late final _keepalive = TextEditingController(text: '${p.keepaliveInterval}');
  late final _timeout = TextEditingController(text: '${p.readyTimeout}');
  late final _term = TextEditingController(text: p.term);
  bool _hasStoredPassword = false;
  bool _forgetPassword = false;
  bool _showPassword = false;
  bool _saving = false;
  bool _showErrors = false;
  bool _confirming = false;

  List<TextEditingController> get _controllers => [
    _name,
    _group,
    _host,
    _port,
    _user,
    _password,
    _startup,
    _keepalive,
    _timeout,
    _term,
  ];

  bool get _dirty =>
      _forgetPassword ||
      _password.text.isNotEmpty ||
      _name.text != p.name ||
      _group.text != p.group ||
      _host.text != p.host ||
      _port.text != '${p.port}' ||
      _user.text != p.user ||
      _startup.text != p.startupCommand ||
      _keepalive.text != '${p.keepaliveInterval}' ||
      _timeout.text != '${p.readyTimeout}' ||
      _term.text != p.term ||
      jsonEncode(p.toJson()) != _original;

  bool get _changedEndpoint =>
      widget.profile != null &&
      (SshProfile.normalizeHost(_host.text)?.toLowerCase() !=
              p.host.toLowerCase() ||
          int.tryParse(_port.text) != p.port ||
          _user.text.trim() != p.user);

  Future<void> _discard() async {
    if (_saving || _confirming) return;
    _confirming = true;
    final l10n = AppLocalizations.of(context);
    final discard = await confirm(
      l10n.discardChangesTitle,
      l10n.discardChangesMessage,
      ok: l10n.discard,
      destructive: true,
    );
    _confirming = false;
    if (mounted && discard) Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    _original = jsonEncode(p.toJson());
    if (widget.profile != null) _loadStoredPassword();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadStoredPassword() async {
    try {
      final v = await context.read<Store>().passwordFor(p.id);
      if (mounted) {
        setState(() => _hasStoredPassword = v != null && v.isNotEmpty);
      }
    } on PlatformException {
      if (mounted) setState(() => _hasStoredPassword = false);
    } catch (_) {
      if (mounted) setState(() => _hasStoredPassword = false);
    }
  }

  /// True when making [candidate] this profile's jump host would form a loop.
  bool _jumpWouldCycle(SshProfile candidate, Store store) {
    final seen = <String>{};
    SshProfile? cur = candidate;
    while (cur != null) {
      if (cur.jumpHostId == p.id) return true;
      if (!seen.add(cur.id)) return true;
      cur = store.profileById(cur.jumpHostId);
    }
    return false;
  }

  Future<void> _save({bool connect = false}) async {
    if (_saving) return;
    final store = context.read<Store>();
    // Drop references to entries that were deleted while this screen was open.
    if (p.keyId != null && store.keyById(p.keyId) == null) p.keyId = null;
    if (p.jumpHostId != null) {
      final jump = store.profileById(p.jumpHostId);
      if (jump == null || _jumpWouldCycle(jump, store)) p.jumpHostId = null;
    }
    if (p.colorScheme != null &&
        ColorSchemes.all.isNotEmpty &&
        !ColorSchemes.all.any((s) => s.name == p.colorScheme)) {
      p.colorScheme = null;
    }
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      setState(() => _showErrors = true);
      final field = invalid.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (field.mounted) {
          Scrollable.ensureVisible(
            field.context,
            alignment: .2,
            duration: const Duration(milliseconds: 250),
          );
        }
      });
      return;
    }
    setState(() => _saving = true);
    final saved = p.copy();
    try {
      saved
        ..name = _name.text.trim()
        ..group = _group.text.trim()
        ..host = SshProfile.normalizeHost(_host.text)!
        ..port = int.tryParse(_port.text) ?? 22
        ..user = _user.text.trim()
        ..startupCommand = _startup.text
        ..keepaliveInterval = int.tryParse(_keepalive.text) ?? 30
        ..readyTimeout = int.tryParse(_timeout.text) ?? 20
        ..term = _term.text.trim().isEmpty
            ? 'xterm-256color'
            : _term.text.trim();
      String? password;
      if (_password.text.isNotEmpty && p.auth != AuthType.publicKey) {
        password = _password.text;
      } else if (_forgetPassword) {
        password = '';
      }
      await store.saveProfile(saved, password: password);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      final strings = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is CredentialSaveFailure
                ? strings.hostPasswordFailed
                : strings.hostSaveFailed,
          ),
        ),
      );
      return;
    }
    if (mounted) {
      Navigator.pop<SavedHost>(context, (profile: saved, connect: connect));
    }
  }

  Widget _section(IconData icon, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 24, 0, 14),
    child: Row(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 21),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = context.watch<Store>();
    // Normalize references that disappeared while this screen was open.
    if (p.keyId != null && store.keyById(p.keyId) == null) p.keyId = null;
    if (p.jumpHostId != null) {
      final jump = store.profileById(p.jumpHostId);
      if (jump == null || _jumpWouldCycle(jump, store)) p.jumpHostId = null;
    }
    final jumpCandidates =
        store.profiles
            .where((o) => o.id != p.id && !_jumpWouldCycle(o, store))
            .toList()
          ..sort(
            (a, b) => a.displayName.toLowerCase().compareTo(
              b.displayName.toLowerCase(),
            ),
          );
    const gap = SizedBox(height: 12);
    final parsed = SshProfile.normalizeHost(_host.text) == null
        ? SshProfile.parseQuick(_host.text)
        : null;
    if (parsed != null &&
        !_host.text.contains('@') &&
        _user.text.trim().isNotEmpty) {
      parsed.user = _user.text.trim();
    }
    return PopScope<SavedHost>(
      canPop: !_saving && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _discard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.profile == null ? l10n.newHost : l10n.editHost),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: TextButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(l10n.save),
              ),
            ),
          ],
        ),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _save(connect: true),
                            icon: const Icon(Icons.terminal_rounded),
                            label: Text(l10n.saveAndConnect),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        body: Form(
          key: _form,
          onChanged: () => setState(() {}),
          autovalidateMode: _showErrors
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          // Keep every validator mounted even when Save is tapped at the bottom.
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 48),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _section(Icons.dns_outlined, l10n.connection),
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(labelText: l10n.nameOptional),
                    ),
                    gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _host,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            enableSuggestions: false,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.url,
                            decoration: InputDecoration(
                              labelText: l10n.host,
                              hintText: 'server.example.com',
                              hintTextDirection: TextDirection.ltr,
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? l10n.required
                                : SshProfile.normalizeHost(v) == null
                                ? l10n.invalidHost
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _port,
                            textInputAction: TextInputAction.next,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: l10n.port),
                            validator: (v) {
                              final n = int.tryParse(
                                v?.trim() ?? '',
                                radix: 10,
                              );
                              return (n == null || n < 1 || n > 65535)
                                  ? '1-65535'
                                  : null;
                            },
                          ),
                        ),
                      ],
                    ),
                    if (parsed != null)
                      TextButton.icon(
                        icon: const Icon(
                          Icons.auto_fix_high_outlined,
                          size: 18,
                        ),
                        onPressed: () => setState(() {
                          _user.text = parsed.user;
                          _host.text = parsed.host;
                          _port.text = '${parsed.port}';
                        }),
                        label: Text(l10n.applyAddress(parsed.address)),
                      ),
                    gap,
                    TextFormField(
                      controller: _user,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(labelText: l10n.username),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? l10n.required
                          : v.trim().contains(RegExp(r'[:\x00-\x1F]'))
                          ? l10n.invalidUsername
                          : null,
                    ),
                    gap,
                    TextFormField(
                      controller: _group,
                      decoration: InputDecoration(
                        labelText: l10n.groupOptional,
                        suffixIcon: store.groups.isEmpty
                            ? null
                            : PopupMenuButton<String>(
                                icon: const Icon(Icons.arrow_drop_down),
                                onSelected: (g) =>
                                    setState(() => _group.text = g),
                                itemBuilder: (_) => [
                                  for (final g in store.groups)
                                    PopupMenuItem(value: g, child: Text(g)),
                                ],
                              ),
                      ),
                    ),
                    _section(Icons.lock_outline_rounded, l10n.authentication),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final type in AuthType.values)
                          ChoiceChip(
                            label: Text(switch (type) {
                              AuthType.auto => l10n.authAuto,
                              AuthType.password => l10n.authPassword,
                              AuthType.publicKey => l10n.authKey,
                              AuthType.keyboardInteractive =>
                                l10n.authInteractive,
                            }),
                            selected: p.auth == type,
                            showCheckmark: false,
                            onSelected: (_) {
                              if (p.auth == type) return;
                              setState(() {
                                p.auth = type;
                                _showPassword = false;
                              });
                            },
                          ),
                      ],
                    ),
                    gap,
                    if (p.auth != AuthType.publicKey) ...[
                      TextFormField(
                        controller: _password,
                        obscureText: !_showPassword,
                        enableIMEPersonalizedLearning: false,
                        keyboardType: TextInputType.visiblePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: l10n.password,
                          helperText:
                              _hasStoredPassword &&
                                  !_forgetPassword &&
                                  !_changedEndpoint
                              ? l10n.savedPasswordHint
                              : l10n.passwordHint,
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_hasStoredPassword &&
                                  !_forgetPassword &&
                                  !_changedEndpoint)
                                IconButton(
                                  tooltip: l10n.forgetSavedPassword,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => setState(() {
                                    _password.clear();
                                    _forgetPassword = true;
                                  }),
                                ),
                              IconButton(
                                tooltip: _showPassword
                                    ? l10n.hidePassword
                                    : l10n.showPassword,
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      gap,
                    ],
                    if (_hasStoredPassword &&
                        (_forgetPassword || _changedEndpoint))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.info_outline_rounded),
                        title: Text(
                          _changedEndpoint
                              ? l10n.passwordWillReset
                              : l10n.passwordRemoved,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: _changedEndpoint
                            ? null
                            : TextButton(
                                onPressed: () =>
                                    setState(() => _forgetPassword = false),
                                child: Text(l10n.undo),
                              ),
                      ),
                    if (p.auth == AuthType.auto || p.auth == AuthType.publicKey)
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              key: ValueKey(p.keyId),
                              initialValue: store.keyById(p.keyId)?.id,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: l10n.privateKey,
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: null,
                                  child: Text(l10n.none),
                                ),
                                for (final k in store.keys)
                                  DropdownMenuItem(
                                    value: k.id,
                                    child: Text('${k.name}  (${k.type})'),
                                  ),
                              ],
                              validator: (v) =>
                                  p.auth == AuthType.publicKey &&
                                      (v == null || store.keyById(v) == null)
                                  ? l10n.selectKeyForKeyAuth
                                  : null,
                              onChanged: (v) => setState(() => p.keyId = v),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.manageKeys,
                            icon: const Icon(Icons.vpn_key_outlined),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const KeysScreen(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    _section(Icons.alt_route, l10n.jumpHostForwarding),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('jump-${p.jumpHostId}'),
                      initialValue: store.profileById(p.jumpHostId)?.id,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l10n.jumpHost),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(l10n.noneDirect),
                        ),
                        for (final o in jumpCandidates)
                          DropdownMenuItem(
                            value: o.id,
                            child: Text('${o.displayName}  ${o.address}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => p.jumpHostId = v),
                    ),
                    gap,
                    for (final f in p.forwards)
                      Card(
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.swap_horiz),
                          title: Text(f.label),
                          subtitle: f.description.isEmpty
                              ? null
                              : Text(f.description),
                          onTap: () async {
                            final edited = await editForward(context, f);
                            if (edited != null) setState(() {});
                          },
                          trailing: IconButton(
                            tooltip: l10n.removePortForward,
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => p.forwards.remove(f)),
                          ),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final f = await editForward(context, null);
                        if (f != null) setState(() => p.forwards.add(f));
                      },
                      icon: const Icon(Icons.add),
                      label: Text(l10n.addPortForward),
                    ),
                    _section(Icons.terminal_rounded, l10n.terminal),
                    TextFormField(
                      controller: _startup,
                      textDirection: TextDirection.ltr,
                      enableSuggestions: false,
                      minLines: 1,
                      maxLines: 5,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: l10n.startupCommands,
                        helperText: l10n.startupCommandsHelp,
                      ),
                    ),
                    gap,
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.colorScheme),
                      subtitle: Text(p.colorScheme ?? l10n.useGlobalDefault),
                      trailing: p.colorScheme == null
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              tooltip: l10n.clear,
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  setState(() => p.colorScheme = null),
                            ),
                      onTap: () async {
                        final s = await pickScheme(
                          context,
                          p.colorScheme,
                          allowDefault: true,
                        );
                        if (s != null) {
                          setState(() => p.colorScheme = s.isEmpty ? null : s);
                        }
                      },
                    ),
                    if (p.colorScheme != null)
                      SchemePreview(scheme: ColorSchemes.byName(p.colorScheme)),
                    gap,
                    Text(l10n.tagColor),
                    const SizedBox(height: 8),
                    ColorChoices(
                      colors: profileColors,
                      selected: p.color,
                      label: l10n.tagColor,
                      noneLabel: l10n.none,
                      onSelected: (color) => setState(() => p.color = color),
                    ),
                    _section(Icons.tune, l10n.advanced),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _keepalive,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.keepalive,
                            ),
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              return (n == null || n < 0 || n > 86400)
                                  ? '0-86400'
                                  : null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _timeout,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: l10n.timeout,
                            ),
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              return (n == null || n < 1 || n > 65535)
                                  ? '1-65535'
                                  : null;
                            },
                          ),
                        ),
                      ],
                    ),
                    gap,
                    TextFormField(
                      controller: _term,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      decoration: const InputDecoration(labelText: 'TERM'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<PortForward?> editForward(BuildContext context, PortForward? existing) {
  final l10n = AppLocalizations.of(context);
  final f =
      existing ??
      PortForward(
        type: ForwardType.local,
        port: 8080,
        targetAddress: '127.0.0.1',
        targetPort: 80,
      );
  var type = f.type;
  final host = TextEditingController(text: f.host);
  final port = TextEditingController(text: '${f.port}');
  final tHost = TextEditingController(text: f.targetAddress);
  final tPort = TextEditingController(text: '${f.targetPort}');
  final desc = TextEditingController(text: f.description);

  int? parsePort(String v) {
    final n = int.tryParse(v.trim());
    return (n != null && n >= 1 && n <= 65535) ? n : null;
  }

  return showDialog<PortForward>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final bindPort = parsePort(port.text);
        final targetPort = parsePort(tPort.text);
        final needsTarget = type != ForwardType.dynamic;
        final valid =
            bindPort != null &&
            host.text.trim().isNotEmpty &&
            (!needsTarget ||
                (targetPort != null && tHost.text.trim().isNotEmpty));
        return AlertDialog(
          title: Text(l10n.portForward),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<ForwardType>(
                  segments: [
                    ButtonSegment(
                      value: ForwardType.local,
                      label: Text(l10n.forwardLocal),
                    ),
                    ButtonSegment(
                      value: ForwardType.remote,
                      label: Text(l10n.forwardRemote),
                    ),
                    ButtonSegment(
                      value: ForwardType.dynamic,
                      label: Text(l10n.forwardSocks),
                    ),
                  ],
                  showSelectedIcon: false,
                  selected: {type},
                  onSelectionChanged: (s) => setState(() => type = s.first),
                ),
                const SizedBox(height: 12),
                Text(switch (type) {
                  ForwardType.local => l10n.forwardLocalHelp,
                  ForwardType.remote => l10n.forwardRemoteHelp,
                  ForwardType.dynamic => l10n.forwardDynamicHelp,
                }, style: Theme.of(ctx).textTheme.bodySmall),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: host,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: l10n.bindAddress,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: port,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: l10n.port,
                          errorText: bindPort == null ? '1-65535' : null,
                        ),
                      ),
                    ),
                  ],
                ),
                if (needsTarget) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: tHost,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.targetHost,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: tPort,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: l10n.port,
                            errorText: targetPort == null ? '1-65535' : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: desc,
                  decoration: InputDecoration(labelText: l10n.description),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: valid
                  ? () {
                      f
                        ..type = type
                        ..host = host.text.trim()
                        ..port = bindPort
                        ..targetAddress = tHost.text.trim()
                        ..targetPort = needsTarget ? targetPort! : 0
                        ..description = desc.text;
                      Navigator.pop(ctx, f);
                    }
                  : null,
              child: Text(l10n.ok),
            ),
          ],
        );
      },
    ),
  );
}
