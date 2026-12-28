import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/import_file.dart';
import '../services/keys.dart';
import '../services/platform_info.dart';
import '../services/store.dart';
import 'dialogs.dart';

/// Runs in a background isolate; Ed25519 generation plus bcrypt-style KDF for
/// an encrypted PEM is too slow for the UI thread.
GeneratedKey _generateKey(Map<String, String?> args) =>
    KeyTools.generateEd25519(
      args['comment'] ?? '',
      passphrase: args['passphrase'],
    );

String _validateKey(({String pem, String? passphrase}) input) =>
    KeyTools.validate(input.pem, passphrase: input.passphrase);

enum _KeyAction { copy, share, rename, delete }

class KeysScreen extends StatelessWidget {
  const KeysScreen({super.key});

  Widget _choices(BuildContext context, ValueChanged<String> select) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.key_rounded),
          title: Text(l10n.generateKey),
          onTap: () => select('gen'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.file_open_outlined),
          title: Text(l10n.importFromFile),
          subtitle: const Text(
            'OpenSSH / PEM',
            textDirection: TextDirection.ltr,
          ),
          onTap: () => select('file'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.content_paste),
          title: Text(l10n.pastePrivateKey),
          onTap: () => select('paste'),
        ),
      ],
    );
  }

  Future<void> _add(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: _choices(ctx, (value) => Navigator.pop(ctx, value)),
        ),
      ),
    );
    if (context.mounted && choice != null) await _handleChoice(context, choice);
  }

  Future<void> _handleChoice(BuildContext context, String choice) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    switch (choice) {
      case 'gen':
        final name = await promptText(
          l10n.keyName,
          label: l10n.name,
          initial: 'nabby-ed25519',
        );
        if (name == null || name.trim().isEmpty) return;
        final pass = await promptSecret(
          title: l10n.passphraseOptional,
          label: l10n.passphrase,
          message: l10n.passphraseHelp,
          offerRemember: false,
        );
        if (pass == null || !context.mounted) return;
        try {
          final g = await withProgress(
            context,
            l10n.keyProcessing,
            () => compute(_generateKey, {
              'comment': '${name.trim()}@nabby',
              'passphrase': pass.value.isEmpty ? null : pass.value,
            }),
          );
          final k = StoredKey(
            name: name.trim(),
            publicKey: g.publicLine,
            type: 'ssh-ed25519',
          );
          // The passphrase is not offered for remembering here, so don't keep
          // it in secure storage.
          await store.saveKey(k, pem: g.pem);
          toast(l10n.keyGeneratedHelp);
        } catch (_) {
          toast(l10n.keyCreationFailed);
        }
      case 'file':
        try {
          final f = await FilePicker.pickFile();
          if (f == null || !context.mounted) return;
          final bytes = await withProgress(
            context,
            l10n.readingFile,
            () => readImportFile(f, maxBytes: 1024 * 1024),
          );
          if (!context.mounted) return;
          await _import(context, utf8.decode(bytes), f.name);
        } on ImportTooLarge {
          toast(l10n.fileSizeLimit(1));
        } catch (_) {
          toast(l10n.couldNotImportKey);
        }
      case 'paste':
        if (!context.mounted) return;
        final pem = await _pasteDialog(context);
        if (pem == null || pem.trim().isEmpty || !context.mounted) return;
        await _import(context, pem, 'imported-key');
    }
  }

  Future<String?> _pasteDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    var value = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(l10n.pastePrivateKey),
        content: TextFormField(
          onChanged: (v) => value = v,
          textDirection: TextDirection.ltr,
          enableIMEPersonalizedLearning: false,
          maxLines: 10,
          minLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 11),
          decoration: InputDecoration(
            hintText: l10n.allowPasteKey,
            hintMaxLines: 3,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value),
            child: Text(l10n.import),
          ),
        ],
      ),
    );
  }

  Future<void> _import(
    BuildContext context,
    String text,
    String defaultName,
  ) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    final pem = text.trim();
    if (pem.length > 1024 * 1024) {
      toast(l10n.fileSizeLimit(1));
      return;
    }
    PromptResult? secret;
    if (KeyTools.isEncrypted(pem)) {
      secret = await promptSecret(
        title: l10n.keyPassphrase,
        label: l10n.passphrase,
        message: l10n.keyEncryptedHelp,
      );
      if (secret == null || !context.mounted) return;
    }
    final String publicLine;
    try {
      publicLine = await withProgress(
        context,
        l10n.keyProcessing,
        () => compute(_validateKey, (pem: pem, passphrase: secret?.value)),
      );
    } catch (_) {
      toast(l10n.couldNotImportKey);
      return;
    }
    final identity = KeyTools.publicIdentity(publicLine);
    final duplicate = store.keys
        .where((k) => KeyTools.publicIdentity(k.publicKey) == identity)
        .firstOrNull;
    if (duplicate != null) {
      toast(l10n.keyAlreadyImported(duplicate.name));
      return;
    }
    final key = StoredKey(
      name: defaultName,
      publicKey: publicLine,
      type: publicLine.split(' ').first,
    );
    try {
      await store.saveKey(
        key,
        pem: pem,
        passphrase: secret?.remember == true ? secret!.value : null,
      );
      toast(l10n.keyImported(defaultName));
    } catch (_) {
      toast(l10n.keyActionFailed);
    }
  }

  Future<void> _act(
    BuildContext context,
    StoredKey key,
    _KeyAction action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    try {
      switch (action) {
        case _KeyAction.copy:
          await Clipboard.setData(ClipboardData(text: key.publicKey));
          toast(l10n.publicKeyCopied);
        case _KeyAction.share:
          await SharePlus.instance.share(ShareParams(text: key.publicKey));
        case _KeyAction.rename:
          final name = await promptText(l10n.renameKey, initial: key.name);
          if (name != null && name.trim().isNotEmpty) {
            await store.renameKey(key, name.trim());
          }
        case _KeyAction.delete:
          if (await confirm(
            l10n.deleteKeyTitle,
            l10n.deleteKeyConfirm(key.name),
            ok: l10n.delete,
            destructive: true,
          )) {
            await store.deleteKey(key);
          }
      }
    } catch (_) {
      toast(l10n.keyActionFailed);
    }
  }

  Future<void> _details(
    BuildContext context,
    StoredKey key,
    String? fingerprint,
  ) async {
    final l10n = AppLocalizations.of(context);
    final hosts = context.read<Store>().profiles.where(
      (p) => p.keyId == key.id,
    );
    final action = await showModalBottomSheet<_KeyAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final mono = theme.textTheme.bodySmall?.copyWith(
          fontFamily: 'SourceCodePro',
        );
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(key.name, style: theme.textTheme.titleLarge),
                if (fingerprint != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.fingerprintLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    fingerprint,
                    textDirection: TextDirection.ltr,
                    style: mono,
                  ),
                ],
                const SizedBox(height: 16),
                Text(l10n.publicKeyLabel, style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                SelectableText(
                  key.publicKey,
                  textDirection: TextDirection.ltr,
                  style: mono,
                ),
                if (hosts.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.usedByHosts(hosts.length),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(hosts.map((p) => p.displayName).join(' · ')),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  icon: const Icon(Icons.copy_rounded),
                  label: Text(l10n.copyPublicKey),
                  onPressed: () => Navigator.pop(ctx, _KeyAction.copy),
                ),
                if (!isDesktopPlatform) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.sharePublicKey),
                    onPressed: () => Navigator.pop(ctx, _KeyAction.share),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (context.mounted && action != null) await _act(context, key, action);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = context.watch<Store>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sshKeys)),
      floatingActionButton: store.keys.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _add(context),
              icon: const Icon(Icons.add),
              label: Text(l10n.addKey),
            ),
      body: store.keys.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.key_rounded,
                        size: 52,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(l10n.noKeysHelp, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: _choices(
                          context,
                          (value) => _handleChoice(context, value),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              itemCount: store.keys.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final k = store.keys[i];
                final used = store.profiles
                    .where((p) => p.keyId == k.id)
                    .length;
                final fingerprint = KeyTools.fingerprint(k.publicKey);
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.key_rounded),
                    title: Text(
                      k.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${k.type} · ${l10n.usedByHosts(used)}'),
                        Text(
                          fingerprint ?? k.publicKey,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'SourceCodePro',
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    isThreeLine: true,
                    trailing: PopupMenuButton<_KeyAction>(
                      onSelected: (v) => _act(context, k, v),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _KeyAction.copy,
                          child: Text(l10n.copyPublicKey),
                        ),
                        if (!isDesktopPlatform)
                          PopupMenuItem(
                            value: _KeyAction.share,
                            child: Text(l10n.sharePublicKey),
                          ),
                        PopupMenuItem(
                          value: _KeyAction.rename,
                          child: Text(l10n.rename),
                        ),
                        PopupMenuItem(
                          value: _KeyAction.delete,
                          child: Text(l10n.delete),
                        ),
                      ],
                    ),
                    onTap: () => _details(context, k, fingerprint),
                  ),
                );
              },
            ),
    );
  }
}
