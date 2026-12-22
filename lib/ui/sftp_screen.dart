import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/downloads.dart';
import '../services/session.dart';
import '../services/sftp_files.dart';
import '../services/ssh_connector.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'sftp_browser.dart';

export '../services/sftp_files.dart' show joinPath, parentPath;
export 'sftp_browser.dart' show formatSize;

class Transfer extends ChangeNotifier {
  Transfer(this.name, this.upload, this.total);
  final String name;
  final bool upload;
  final int? total;
  int done = 0;
  bool finished = false;
  bool cancelled = false;
  String? error;

  double? get progress {
    final t = total;
    if (t == null || t <= 0) return null;
    return (done / t).clamp(0.0, 1.0);
  }

  void update(int d) {
    done = d;
    notifyListeners();
  }

  void finish([String? err]) {
    finished = true;
    error = err;
    notifyListeners();
  }
}

/// SFTP file browser, like Tabby's SFTP panel.
class SftpScreen extends StatefulWidget {
  const SftpScreen({
    super.key,
    required this.profile,
    this.embedded = false,
    this.session,
  });

  final SshProfile profile;

  /// When true the browser is rendered inside the workspace tab strip and owns
  /// no Scaffold or app bar of its own.
  final bool embedded;

  /// Shared tab state so the browser keeps its folder across tab switches.
  final SftpSession? session;

  @override
  State<SftpScreen> createState() => _SftpScreenState();
}

class _SftpScreenState extends State<SftpScreen> {
  List<SSHClient> _ownClients = [];
  SftpClient? _sftp;
  String _path = '/';
  String _home = '/';
  List<SftpName> _items = [];
  bool _loading = true;
  String? _error;
  bool _uploading = false;
  final Set<Timer> _cleanupTimers = {};
  final List<Transfer> _transfers = [];
  int _openGeneration = 0;
  StreamSubscription<void>? _clientDoneSub;

  @override
  void initState() {
    super.initState();
    // Connect after the first frame: _connect calls setState and updates the
    // tab state, which must not run while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connect();
    });
  }

  @override
  void dispose() {
    for (final timer in _cleanupTimers) {
      timer.cancel();
    }
    _openGeneration++;
    _clientDoneSub?.cancel();
    _clientDoneSub = null;
    _sftp?.close();
    for (final c in _ownClients.reversed) {
      c.close();
    }
    // If the tab outlives this screen (e.g. the user went back to hosts), the
    // connection is gone even though the tab stays in the manager.
    final session = widget.session;
    if (session != null) {
      Future.microtask(() => session.updateState(SessionState.disconnected));
    }
    super.dispose();
  }

  Future<void> _connect() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
      _path = '/';
      // Invalidate any listing still in flight from the old connection.
      _openGeneration++;
    });
    widget.session?.updateState(SessionState.connecting);
    _clientDoneSub?.cancel();
    _clientDoneSub = null;
    _sftp?.close();
    _sftp = null;
    for (final c in _ownClients.reversed) {
      c.close();
    }
    _ownClients = [];
    try {
      _ownClients = await SshConnector(store).connect(widget.profile);
      if (!mounted) {
        _abort();
        return;
      }
      final client = _ownClients.last;
      _sftp = await client.sftp();
      _home = await _sftp!.absolute('.');
      if (!mounted) {
        _abort();
        return;
      }
      _clientDoneSub = client.done.asStream().listen(
        (_) => _onConnectionLost(),
        onError: (Object e) => _onConnectionLost(e),
      );
      store.touchProfile(widget.profile);

      final remembered =
          widget.session?.path ?? store.sftpPathFor(widget.profile);
      final start = (remembered != null && remembered.startsWith('/'))
          ? remembered
          : _home;
      final ok = await _open(start);
      final okHome = ok || start == _home ? ok : await _open(_home);
      if (!mounted) {
        widget.session?.updateState(SessionState.disconnected);
        return;
      }
      if (_error != null) {
        // The connection dropped while the first listing was in flight.
        widget.session?.updateState(SessionState.failed);
      } else if (ok || okHome) {
        widget.session?.updateState(SessionState.connected);
      } else {
        widget.session?.updateState(SessionState.failed);
        setState(() {
          _loading = false;
          _error = l10n.cannotListPath(start);
        });
      }
    } catch (e) {
      _abort();
      widget.session?.updateState(
        mounted ? SessionState.failed : SessionState.disconnected,
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  /// Called when the SSH connection under the SFTP channel goes away.
  void _onConnectionLost([Object? error]) {
    _clientDoneSub?.cancel();
    _clientDoneSub = null;
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _loading = false;
      _openGeneration++;
      _sftp = null;
      _error = error == null
          ? l10n.connectionLost
          : l10n.connectionLostWithError(_msg(error));
    });
    widget.session?.updateState(
      error == null ? SessionState.disconnected : SessionState.failed,
    );
  }

  /// Closes the connection this screen owns (e.g. after the tab was closed
  /// while a connect was still in flight).
  void _abort() {
    _clientDoneSub?.cancel();
    _clientDoneSub = null;
    for (final c in _ownClients.reversed) {
      c.close();
    }
    _ownClients = [];
    _sftp?.close();
    _sftp = null;
  }

  Future<bool> _open(String path) async {
    if (!mounted) return false;
    final sftp = _sftp;
    if (sftp == null) return false;
    final generation = ++_openGeneration;
    setState(() => _loading = true);
    try {
      final items = await sftp.listdir(path);
      items.removeWhere((e) => !isChildName(e.filename));
      // A newer directory request won the race: drop this result entirely.
      if (!mounted || generation != _openGeneration) return false;
      setState(() {
        _path = path;
        _items = items;
        _loading = false;
        _error = null;
      });
      widget.session?.rememberPath(path);
      context.read<Store>().rememberSftpPath(widget.profile, path);
      return true;
    } catch (e) {
      if (!mounted || generation != _openGeneration) return false;
      setState(() => _loading = false);
      toast(AppLocalizations.of(context).cannotOpenPath(path, _msg(e)));
      return false;
    }
  }

  String _msg(Object e) => e is SftpStatusError ? e.message : '$e';

  Future<void> _refresh() async {
    await _open(_path);
  }

  Future<void> _tap(SftpName e) async {
    final sftp = _sftp;
    if (sftp == null) return;
    final dir = _path;
    final full = joinPath(dir, e.filename);
    if (e.attr.isDirectory) {
      await _open(full);
      return;
    }
    if (e.attr.isSymbolicLink) {
      try {
        final st = await sftp.stat(full);
        if (st.isDirectory) {
          await _open(full);
          return;
        }
      } catch (_) {}
    }
    await _fileActions(e, dir);
  }

  /// Adds [t] to the visible transfer list and removes it again a moment
  /// after it finishes, so its error (if any) is still shown.
  void _trackTransfer(Transfer t) {
    if (!mounted) return;
    setState(() => _transfers.add(t));
    widget.session?.setTransferring(true);
    void onChange() {
      if (!t.finished) return;
      t.removeListener(onChange);
      if (!mounted) return;
      setState(() {
        if (t.cancelled) _transfers.remove(t);
      });
      widget.session?.setTransferring(_transfers.any((t) => !t.finished));
      if (t.error != null || t.cancelled) return;
      late final Timer timer;
      timer = Timer(const Duration(seconds: 3), () {
        _cleanupTimers.remove(timer);
        if (mounted) setState(() => _transfers.remove(t));
      });
      _cleanupTimers.add(timer);
    }

    t.addListener(onChange);
  }

  Future<void> _download(SftpName e, String dir, {bool share = false}) async {
    final sftp = _sftp;
    if (sftp == null || !isChildName(e.filename)) return;
    final l10n = AppLocalizations.of(context);
    final transfer = Transfer(e.filename, false, e.attr.size);
    _trackTransfer(transfer);
    Directory? folder;
    String? failure;
    try {
      // Separate downloads, even in different tabs, never share a temp path.
      final cache = await getTemporaryDirectory();
      folder = await cache.createTemp('nabby-sftp-');
      final name = e.filename.replaceAll('\\', '_');
      final file = File(joinPath(folder.path, name));
      final remote = await sftp.open(joinPath(dir, e.filename));
      try {
        final size = (await remote.stat()).size;
        final count = await remote.downloadTo(
          file.openWrite(),
          length: size,
          onProgress: transfer.update,
          closeDestination: true,
        );
        if ((size != null && count != size) || await file.length() != count) {
          throw SftpError(l10n.incompleteTransfer);
        }
      } finally {
        await remote.close();
      }
      if (!mounted) return;
      if (share) {
        final result = await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)]),
        );
        transfer.cancelled = result.status == ShareResultStatus.dismissed;
      } else {
        final saved = await DownloadsSaver.save(file.path, name);
        if (saved == null) {
          transfer.cancelled = true;
        } else {
          toast(l10n.savedTo(saved));
        }
      }
    } catch (err) {
      failure = _msg(err);
      if (mounted) {
        toast(
          share ? l10n.failedWithError(failure) : l10n.downloadFailed(failure),
        );
      }
    } finally {
      // Keep the transfer visible until Android has finished with the file.
      transfer.finish(failure);
      try {
        await folder?.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _edit(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final originalPath = joinPath(dir, e.filename);
    late final String path;
    late SftpFileAttrs original;
    late Uint8List bytes;
    SftpFile? file;
    const limit = 2 * 1024 * 1024;
    try {
      // Resolve links so replacing a file never silently replaces a symlink.
      path = e.attr.isSymbolicLink
          ? await sftp.absolute(originalPath)
          : originalPath;
      file = await sftp.open(path);
      original = await file.stat();
      if (original.size == null) {
        toast(l10n.cannotEditUnknownSize);
        return;
      }
      if (original.size! > limit) {
        toast(l10n.fileTooLargeToEdit);
        return;
      }
      bytes = await file.readBytes(length: limit + 1);
      if (bytes.length > limit) {
        toast(l10n.fileTooLargeToEdit);
        return;
      }
    } catch (err) {
      toast(l10n.cannotOpenFile(_msg(err)));
      return;
    } finally {
      try {
        await file?.close();
      } catch (_) {}
    }
    if (bytes.contains(0)) {
      toast(l10n.notTextFileBinary);
      return;
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      toast(l10n.notTextFileUtf8);
      return;
    }
    if (!mounted) return;
    final bom =
        bytes.length >= 3 &&
        bytes[0] == 0xef &&
        bytes[1] == 0xbb &&
        bytes[2] == 0xbf;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _TextEditor(
          title: e.filename,
          initial: text,
          onSave: (text) async {
            final next = utf8.encode(bom ? '\ufeff$text' : text);
            if (next.length > limit) {
              throw FormatException(l10n.fileTooLargeToEdit);
            }
            await writeRemoteFile(
              sftp,
              path,
              Stream.value(next),
              length: next.length,
              original: original,
              originalBytes: bytes,
            );
            bytes = next;
            original = await sftp.stat(path);
          },
        ),
      ),
    );
    if (mounted && sftp == _sftp && _path == dir) await _refresh();
  }

  Future<void> _upload() async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null || _uploading) return;
    final dir = _path;
    setState(() => _uploading = true);
    try {
      final files = await FilePicker.pickFiles();
      for (final f in files) {
        if (!mounted || sftp != _sftp) break;
        Transfer? transfer;
        try {
          if (!isChildName(f.name)) throw FormatException(l10n.invalidFilename);
          final remotePath = joinPath(dir, f.name);
          final existing = await existingFile(sftp, remotePath);
          if (!mounted || sftp != _sftp) break;
          if (existing != null) {
            if (!existing.isFile) {
              toast(l10n.cannotReplaceType);
              continue;
            }
            if (!await confirm(
              l10n.overwriteTitle,
              l10n.fileExistsReplace(remotePath),
              ok: l10n.replace,
              destructive: true,
            )) {
              continue;
            }
          }
          final length = await f.length();
          if (!mounted || sftp != _sftp) break;
          transfer = Transfer(f.name, true, length);
          _trackTransfer(transfer);
          await writeRemoteFile(
            sftp,
            remotePath,
            f.readAsByteStream(),
            length: length,
            original: existing,
            onProgress: transfer.update,
          );
          transfer.finish();
        } catch (err) {
          final message = err is RemoteFileChanged
              ? l10n.uploadConflict
              : _msg(err);
          transfer?.finish(message);
          toast(l10n.uploadFailed(f.name, message));
        }
      }
      if (files.isNotEmpty && mounted && _path == dir && _sftp == sftp) {
        await _refresh();
      }
    } catch (error) {
      toast(l10n.failedWithError(_msg(error)));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Resolves a typed name against [dir]: absolute input stays absolute,
  /// anything else is relative to the directory the action started in.
  String _resolvePath(String dir, String input) {
    final p = input.trim();
    return p.startsWith('/') ? p : joinPath(dir, p);
  }

  Future<void> _mkdir() async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final dir = _path;
    final name = await promptText(
      l10n.newFolder,
      label: l10n.name,
      ok: l10n.create,
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await sftp.mkdir(_resolvePath(dir, name));
      if (mounted) await _refresh();
    } catch (e) {
      toast(l10n.failedWithError(_msg(e)));
    }
  }

  Future<void> _newFile() async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final dir = _path;
    final name = await promptText(
      l10n.newFile,
      label: l10n.name,
      ok: l10n.create,
    );
    if (name == null || name.trim().isEmpty) return;
    SftpFile? f;
    var created = false;
    try {
      f = await sftp.open(
        _resolvePath(dir, name),
        mode:
            SftpFileOpenMode.create |
            SftpFileOpenMode.write |
            SftpFileOpenMode.exclusive,
      );
      created = true;
    } catch (e) {
      toast(l10n.failedWithError(_msg(e)));
    } finally {
      try {
        await f?.close();
      } catch (_) {}
    }
    if (created && mounted) await _refresh();
  }

  Future<void> _rename(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final source = joinPath(dir, e.filename);
    final name = await promptText(
      l10n.rename,
      initial: e.filename,
      ok: l10n.rename,
    );
    if (name == null || name.trim().isEmpty) return;
    final target = _resolvePath(dir, name);
    if (target == source) return;
    try {
      final destination = await existingFile(sftp, target);
      if (destination != null &&
          !await confirm(
            l10n.replace,
            l10n.fileExistsReplace(target),
            ok: l10n.replace,
            destructive: true,
          )) {
        return;
      }
      await sftp.rename(source, target);
      if (mounted) await _refresh();
    } catch (err) {
      toast(l10n.failedWithError(_msg(err)));
    }
  }

  Future<void> _chmod(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final full = joinPath(dir, e.filename);
    final mode = e.attr.mode?.value ?? 0;
    // All 12 permission bits (including setuid/setgid/sticky), so applying
    // the prefilled value unchanged does not silently strip them.
    final current = mode & 0xFFF;
    final v = await promptText(
      l10n.permissionsOctal,
      initial: current.toRadixString(8).padLeft(4, '0'),
      ok: l10n.apply,
    );
    if (v == null) return;
    final n = int.tryParse(v.trim(), radix: 8);
    if (n == null || n < 0 || n > 0xFFF) {
      toast(l10n.invalidMode);
      return;
    }
    try {
      final type = mode & ~0xFFF;
      await sftp.setStat(
        full,
        SftpFileAttrs(mode: SftpFileMode.value(type | n)),
      );
      if (mounted) await _refresh();
    } catch (err) {
      toast(l10n.failedWithError(_msg(err)));
    }
  }

  Future<bool> _deleteRecursive(
    SftpClient sftp,
    String path, [
    int depth = 0,
  ]) async {
    final l10n = AppLocalizations.of(context);
    if (depth > 128) {
      if (mounted) toast(l10n.folderTooDeep(path));
      return false;
    }
    var ok = true;
    List<SftpName> items;
    try {
      items = await sftp.listdir(path);
    } catch (e) {
      if (mounted) toast(l10n.cannotListWithError(path, _msg(e)));
      return false;
    }
    for (final i in items) {
      if (!mounted) return false;
      if (i.filename == '.' || i.filename == '..') continue;
      if (!isChildName(i.filename)) {
        ok = false;
        continue;
      }
      final p = joinPath(path, i.filename);
      if (i.attr.isDirectory) {
        if (!await _deleteRecursive(sftp, p, depth + 1)) ok = false;
      } else {
        try {
          await sftp.remove(p);
        } catch (e) {
          ok = false;
          if (mounted) toast(l10n.cannotDeleteWithError(p, _msg(e)));
        }
      }
    }
    try {
      await sftp.rmdir(path);
    } catch (e) {
      ok = false;
      if (mounted) toast(l10n.cannotDeleteWithError(path, _msg(e)));
    }
    return ok;
  }

  Future<void> _delete(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final p = joinPath(dir, e.filename);
    final isDir = e.attr.isDirectory;
    final kind = e.attr.isSymbolicLink
        ? l10n.kindLink
        : isDir
        ? l10n.kindFolder
        : l10n.kindFile;
    if (!await confirm(
      l10n.delete,
      isDir
          ? l10n.deleteFolderConfirm(e.filename)
          : l10n.deleteFileConfirm(kind, e.filename),
      ok: l10n.delete,
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    try {
      if (isDir) {
        final ok = await _deleteRecursive(sftp, p);
        if (!ok && mounted) toast(l10n.someItemsNotDeleted);
      } else {
        await sftp.remove(p);
      }
      if (mounted) await _refresh();
    } catch (err) {
      toast(l10n.failedWithError(_msg(err)));
    }
  }

  Future<void> _fileActions(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final full = joinPath(dir, e.filename);
    var isDir = e.attr.isDirectory;
    var isRegular = e.attr.isFile;
    // Listing attributes are lstat data: resolve links (and servers that
    // omit the mode) so special files are never offered Edit/Download.
    if (e.attr.isSymbolicLink || e.attr.mode == null) {
      try {
        final st = await sftp.stat(full);
        isDir = st.isDirectory;
        isRegular = st.isFile;
      } catch (_) {
        isRegular = false;
      }
    }
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  isDir ? Icons.folder : Icons.insert_drive_file_outlined,
                ),
                title: Text(e.filename, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${e.longname.split(RegExp(r'\s+')).first}  ${formatSize(e.attr.size)}',
                ),
              ),
              const Divider(),
              if (!isDir && isRegular) ...[
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: Text(l10n.edit),
                  onTap: () {
                    Navigator.pop(ctx);
                    _edit(e, dir);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: Text(l10n.downloadToNabby),
                  onTap: () {
                    Navigator.pop(ctx);
                    _download(e, dir);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.open_in_new),
                  title: Text(l10n.openWithShare),
                  onTap: () {
                    Navigator.pop(ctx);
                    _download(e, dir, share: true);
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.drive_file_rename_outline),
                title: Text(l10n.renameMove),
                onTap: () {
                  Navigator.pop(ctx);
                  _rename(e, dir);
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(l10n.permissions),
                onTap: () {
                  Navigator.pop(ctx);
                  _chmod(e, dir);
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: Text(l10n.copyPath),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: full));
                  Navigator.pop(ctx);
                  toast(l10n.pathCopied);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
                title: Text(
                  l10n.delete,
                  style: const TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _delete(e, dir);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final content = _error == null
        ? SftpBrowser(
            profile: widget.profile,
            session: widget.session,
            path: _path,
            home: _home,
            items: _items,
            loading: _loading,
            uploading: _uploading,
            onOpen: _open,
            onGoTo: _goTo,
            onRefresh: _refresh,
            onTap: _tap,
            onActions: (entry) => _fileActions(entry, _path),
            onNewFolder: _mkdir,
            onNewFile: _newFile,
            onUpload: _upload,
            transfers: _transfers.isEmpty ? null : _transferList(),
          )
        : Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.link_off_rounded,
                    size: 44,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.profile.address,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _connect,
                    label: Text(l10n.retry),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
          );
    if (widget.embedded) {
      return Material(color: theme.scaffoldBackgroundColor, child: content);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sftpFiles),
        leading: CloseButton(onPressed: () => Navigator.maybePop(context)),
      ),
      body: SafeArea(child: content),
    );
  }

  Future<void> _goTo() async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final dir = _path;
    final text = await promptText(l10n.goToPath, initial: dir, ok: l10n.go);
    if (text == null || text.trim().isEmpty || !mounted || sftp != _sftp) {
      return;
    }
    final input = text.trim();
    try {
      final resolved = await sftp.absolute(_resolvePath(dir, input));
      if (mounted && sftp == _sftp) await _open(resolved);
    } catch (e) {
      toast(l10n.cannotOpenPath(input, _msg(e)));
    }
  }

  Widget _transferList() {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
      shrinkWrap: true,
      itemCount: _transfers.length,
      itemBuilder: (_, i) {
        final t = _transfers[i];
        return ListenableBuilder(
          key: ObjectKey(t),
          listenable: t,
          builder: (_, _) => ListTile(
            dense: true,
            leading: Icon(
              t.error != null
                  ? Icons.error_outline
                  : t.finished
                  ? Icons.check_circle_outline
                  : t.upload
                  ? Icons.upload
                  : Icons.download,
              size: 20,
              color: t.error != null ? cs.error : cs.primary,
            ),
            title: Text(t.name, overflow: TextOverflow.ellipsis),
            subtitle: t.error != null
                ? Text(
                    t.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.error),
                  )
                : t.finished
                ? Text(l10n.transferComplete)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          formatSize(t.done),
                          if (t.total != null) formatSize(t.total),
                        ].join(' / '),
                      ),
                      LinearProgressIndicator(value: t.progress),
                    ],
                  ),
            trailing: t.finished
                ? IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: l10n.dismiss,
                    onPressed: () => setState(() => _transfers.remove(t)),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _TextEditor extends StatefulWidget {
  const _TextEditor({
    required this.title,
    required this.initial,
    required this.onSave,
  });

  final String title;
  final String initial;
  final Future<void> Function(String) onSave;

  @override
  State<_TextEditor> createState() => _TextEditorState();
}

class _TextEditorState extends State<_TextEditor> {
  late final _c = TextEditingController(text: widget.initial);
  bool _dirty = false;
  bool _saving = false;
  bool _savedOnce = false;
  bool _conflict = false;
  late String _lastSaved = widget.initial;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (_saving || !_dirty || _conflict) return;
    final snapshot = _c.text;
    setState(() => _saving = true);
    try {
      await widget.onSave(snapshot);
      _savedOnce = true;
      _lastSaved = snapshot;
      if (mounted) {
        setState(() {
          // Only clean when nothing was typed while the save was running.
          if (_c.text == snapshot) _dirty = false;
        });
      }
      toast(l10n.saved);
    } on RemoteFileChanged {
      if (mounted) setState(() => _conflict = true);
    } catch (e) {
      toast(l10n.saveFailed('$e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await confirm(
          l10n.discardChangesTitle,
          l10n.discardChangesMessage,
          ok: l10n.discard,
          destructive: true,
        )) {
          _dirty = false;
          if (context.mounted) Navigator.pop(context, _savedOnce);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () => Navigator.maybePop(context, _savedOnce),
          ),
          title: Text(widget.title + (_dirty ? ' •' : '')),
          actions: [
            IconButton(
              tooltip: l10n.save,
              onPressed: _saving || !_dirty || _conflict ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_conflict)
                MaterialBanner(
                  content: Text(l10n.remoteChanged),
                  actions: [
                    TextButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _c.text));
                        toast(l10n.draftCopied);
                      },
                      child: Text(l10n.copyDraft),
                    ),
                  ],
                ),
              Expanded(
                child: TextField(
                  controller: _c,
                  textDirection: TextDirection.ltr,
                  smartQuotesType: SmartQuotesType.disabled,
                  smartDashesType: SmartDashesType.disabled,
                  readOnly: _saving,
                  expands: true,
                  maxLines: null,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.multiline,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(
                    fontFamily: 'SourceCodePro',
                    fontSize: 13,
                  ),
                  onChanged: (_) {
                    final dirty = _c.text != _lastSaved;
                    if (dirty != _dirty) setState(() => _dirty = dirty);
                  },
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.all(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
