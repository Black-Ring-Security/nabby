import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/keys.dart';
import '../services/store.dart';
import 'dialogs.dart';

/// Runs in a background isolate; Ed25519 generation plus bcrypt-style KDF for
/// an encrypted PEM is too slow for the UI thread.
GeneratedKey _generateKey(Map<String, String?> args) =>
    KeyTools.generateEd25519(args['comment'] ?? '', passphrase: args['passphrase']);

/// Identifies a key by algorithm + blob, ignoring the trailing comment.
String _keyFingerprint(String publicLine) {
  final parts = publicLine.trim().split(RegExp(r'\s+'));
  return parts.length >= 2 ? '${parts[0]} ${parts[1]}' : publicLine.trim();
}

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
          subtitle: const Text('OpenSSH / PEM', textDirection: TextDirection.ltr),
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
        child: SingleChildScrollView(child: _choices(ctx, (value) => Navigator.pop(ctx, value))),
      ),
    );
    if (context.mounted && choice != null) await _handleChoice(context, choice);
  }

  Future<void> _handleChoice(BuildContext context, String choice) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    switch (choice) {
      case 'gen':
        final name = await promptText(l10n.keyName, label: l10n.name, initial: 'nabby-ed25519');
        if (name == null || name.trim().isEmpty) return;
        final pass = await promptSecret(
          title: l10n.passphraseOptional,
          label: l10n.passphrase,
          message: l10n.passphraseHelp,
          offerRemember: false,
        );
        if (pass == null) return;
        try {
          final g = await compute(_generateKey, {
            'comment': '${name.trim()}@nabby',
            'passphrase': pass.value.isEmpty ? null : pass.value,
          });
          final k = StoredKey(
              name: name.trim(), publicKey: g.publicLine, type: 'ssh-ed25519');
          // The passphrase is not offered for remembering here, so don't keep
          // it in secure storage.
          await store.saveKey(k, pem: g.pem);
          toast(l10n.keyGeneratedHelp);
        } catch (e) {
          toast(l10n.couldNotGenerateKey('$e'));
        }
      case 'file':
        final f = await FilePicker.pickFile();
        if (f == null) return;
        final bytes = await f.readAsBytes();
        if (!context.mounted) return;
        await _import(context, utf8.decode(bytes, allowMalformed: true), f.name);
      case 'paste':
        if (!context.mounted) return;
        final pem = await _pasteDialog(context);
        if (pem == null || pem.trim().isEmpty || !context.mounted) return;
        await _import(context, pem, 'imported-key');
    }
  }

  Future<String?> _pasteDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.pastePrivateKey),
        content: TextField(
          controller: c,
          maxLines: 10,
          minLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 11),
          decoration: const InputDecoration(hintText: '-----BEGIN OPENSSH PRIVATE KEY-----'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l10n.import)),
        ],
      ),
    );
  }

  String? _existingKeyName(Store store, String publicLine) {
    final fp = _keyFingerprint(publicLine);
    if (fp.isEmpty) return null;
    final match =
        store.keys.where((k) => _keyFingerprint(k.publicKey) == fp).firstOrNull;
    return match?.name;
  }

  Future<void> _import(BuildContext context, String pem, String defaultName) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    String? passphrase;
    if (KeyTools.isEncrypted(pem)) {
      final r = await promptSecret(
        title: l10n.keyPassphrase,
        label: l10n.passphrase,
        message: l10n.keyEncryptedHelp,
      );
      if (r == null) return;
      passphrase = r.value;
      try {
        final pub = KeyTools.validate(pem, passphrase: passphrase);
        final existing = _existingKeyName(store, pub);
        if (existing != null) {
          toast(l10n.keyAlreadyImported(existing));
          return;
        }
        final k = StoredKey(name: defaultName, publicKey: pub, type: pub.split(' ').first);
        await store.saveKey(k, pem: pem.trim(), passphrase: r.remember ? passphrase : null);
        toast(l10n.keyImported(defaultName));
      } catch (e) {
        toast(l10n.couldNotImportKey);
      }
      return;
    }
    try {
      final pub = KeyTools.validate(pem);
      final existing = _existingKeyName(store, pub);
      if (existing != null) {
        toast(l10n.keyAlreadyImported(existing));
        return;
      }
      final k = StoredKey(name: defaultName, publicKey: pub, type: pub.split(' ').first);
      await store.saveKey(k, pem: pem.trim());
      toast(l10n.keyImported(defaultName));
    } catch (e) {
      toast(l10n.couldNotImportKeyError('$e'));
    }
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
                        child: _choices(context, (value) => _handleChoice(context, value)),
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
                final used = store.profiles.where((p) => p.keyId == k.id).length;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.vpn_key),
                    title: Text(k.name),
                    subtitle: Text(
                      '${k.type} · ${l10n.usedByHosts(used)}\n${k.publicKey}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case 'copy':
                            await Clipboard.setData(ClipboardData(text: k.publicKey));
                            toast(l10n.publicKeyCopied);
                          case 'share':
                            await SharePlus.instance.share(ShareParams(text: k.publicKey));
                          case 'rename':
                            final n = await promptText(l10n.renameKey, initial: k.name);
                            if (n != null && n.trim().isNotEmpty) {
                              await store.renameKey(k, n.trim());
                            }
                          case 'delete':
                            if (await confirm(
                              l10n.deleteKeyTitle,
                              l10n.deleteKeyConfirm(k.name),
                              ok: l10n.delete,
                              destructive: true,
                            )) {
                              await store.deleteKey(k);
                            }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'copy', child: Text(l10n.copyPublicKey)),
                        PopupMenuItem(value: 'share', child: Text(l10n.sharePublicKey)),
                        PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
                        PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                      ],
                    ),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: k.publicKey));
                      toast(l10n.publicKeyCopied);
                    },
                  ),
                );
              },
            ),
    );
  }
}
