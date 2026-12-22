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
import '../services/ssh_connector.dart';
import '../services/store.dart';
import 'dialogs.dart';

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

String joinPath(String dir, String name) =>
    dir.endsWith('/') ? '$dir$name' : '$dir/$name';

String parentPath(String path) {
  if (path == '/' || path.isEmpty) return '/';
  final trimmed = path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
  final i = trimmed.lastIndexOf('/');
  return i <= 0 ? '/' : trimmed.substring(0, i);
}

class Transfer extends ChangeNotifier {
  Transfer(this.name, this.upload, this.total);
  final String name;
  final bool upload;
  final int? total;
  int done = 0;
  bool finished = false;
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

enum _Sort { name, size, date }

class _SftpScreenState extends State<SftpScreen> {
  List<SSHClient> _ownClients = [];
  SftpClient? _sftp;
  String _path = '/';
  String _home = '/';
  List<SftpName> _items = [];
  bool _loading = true;
  String? _error;
  bool _showHidden = false;
  _Sort _sort = _Sort.name;
  final List<Transfer> _transfers = [];
  int _openGeneration = 0;
  StreamSubscription<void>? _clientDoneSub;
  int _tempSeq = 0;
  int _saveSeq = 0;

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
          widget.session?.path ?? store.sftpPathFor(widget.profile.id);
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
      items.removeWhere((e) => e.filename == '.' || e.filename == '..');
      // A newer directory request won the race: drop this result entirely.
      if (!mounted || generation != _openGeneration) return false;
      setState(() {
        _path = path;
        _items = items;
        _loading = false;
        _error = null;
      });
      widget.session?.rememberPath(path);
      context.read<Store>().rememberSftpPath(widget.profile.id, path);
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

  List<SftpName> get _visible {
    final list = _items
        .where((e) => _showHidden || !e.filename.startsWith('.'))
        .toList();
    int cmp(SftpName a, SftpName b) => switch (_sort) {
      _Sort.name => a.filename.toLowerCase().compareTo(
        b.filename.toLowerCase(),
      ),
      _Sort.size => (b.attr.size ?? 0).compareTo(a.attr.size ?? 0),
      _Sort.date => (b.attr.modifyTime ?? 0).compareTo(a.attr.modifyTime ?? 0),
    };
    list.sort((a, b) {
      final ad = _isDir(a), bd = _isDir(b);
      if (ad != bd) return ad ? -1 : 1;
      return cmp(a, b);
    });
    return list;
  }

  bool _isDir(SftpName e) => e.attr.isDirectory;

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
    void onChange() {
      if (!t.finished) return;
      t.removeListener(onChange);
      if (!mounted) return;
      setState(() {});
      Timer(const Duration(seconds: 3), () {
        if (!mounted) return;
        setState(() => _transfers.remove(t));
      });
    }

    t.addListener(onChange);
  }

  /// Turns a remote file name into a safe local basename.
  String _safeRemoteName(String name) {
    final base = name.replaceAll('\\', '/').split('/').last;
    if (base.isEmpty || base == '.' || base == '..') {
      throw FormatException('Unsafe file name: $name');
    }
    return base;
  }

  /// Deletes the private temp directory of a transfer.
  Future<void> _cleanupTemp(File f) async {
    try {
      await f.parent.delete(recursive: true);
    } catch (_) {}
  }

  Future<File> _downloadToTemp(SftpName e, String remotePath) async {
    final sftp = _sftp;
    if (sftp == null) throw StateError('Not connected');
    final name = _safeRemoteName(e.filename);
    final dir = await getTemporaryDirectory();
    // Every transfer gets its own directory: two downloads of the same file
    // name can never share (and corrupt or delete) the same temp file.
    final target = Directory(
      '${dir.path}/sftp/${DateTime.now().microsecondsSinceEpoch}-${_tempSeq++}',
    );
    await target.create(recursive: true);
    final file = File('${target.path}/$name');
    final t = Transfer(e.filename, false, e.attr.size);
    _trackTransfer(t);
    IOSink? sink;
    var ok = false;
    String? error;
    try {
      sink = file.openWrite();
      final remote = await sftp.open(remotePath);
      try {
        await remote.downloadTo(sink, onProgress: t.update);
      } finally {
        await remote.close();
      }
      await sink.close();
      sink = null;
      ok = true;
      return file;
    } catch (err) {
      error = _msg(err);
      rethrow;
    } finally {
      // Never mask the transfer error with a failed close, and drop the
      // partial file: only this operation owns (and may delete) this path.
      try {
        await sink?.close();
      } catch (_) {}
      if (!ok) await _cleanupTemp(file);
      t.finish(error);
    }
  }

  Future<void> _download(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final remotePath = joinPath(dir, e.filename);
    File? temp;
    try {
      temp = await _downloadToTemp(e, remotePath);
      // Preferred: copy straight into Downloads/Nabby on the Android side.
      // This streams the file, so big downloads never sit in memory.
      final saved = await DownloadsSaver.save(temp.path, e.filename);
      if (saved != null) {
        toast(l10n.savedTo(saved));
        return;
      }
      // Old Android (or non-Android): ask for a location first. The empty
      // bytes only open the dialog; the file itself is never loaded here.
      final uri = await FilePicker.saveFile(
        fileName: e.filename,
        bytes: Uint8List(0),
      );
      if (uri == null) return;
      String? savedTo;
      try {
        savedTo = await DownloadsSaver.saveToUri(
          temp.path,
          uri.toString(),
          e.filename,
        );
      } catch (_) {
        savedTo = null;
      }
      if (savedTo != null) {
        toast(l10n.savedTo(savedTo));
        return;
      }
      final size = await temp.length();
      if (size > 50 * 1024 * 1024) {
        toast(l10n.largeFileWarning(formatSize(size)));
      }
      final bytes = await temp.readAsBytes();
      if (uri.scheme == 'file') {
        await File(uri.toFilePath()).writeAsBytes(bytes, flush: true);
        toast(l10n.savedFile(e.filename));
      } else {
        final fallback = await FilePicker.saveFile(
          fileName: e.filename,
          bytes: bytes,
        );
        if (fallback != null) toast(l10n.savedFile(e.filename));
      }
    } catch (err) {
      toast(l10n.downloadFailed(_msg(err)));
    } finally {
      if (temp != null) await _cleanupTemp(temp);
    }
  }

  Future<void> _share(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    File? f;
    try {
      f = await _downloadToTemp(e, joinPath(dir, e.filename));
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    } catch (err) {
      toast(l10n.failedWithError(_msg(err)));
    } finally {
      // share_plus already copied the file to its own cache.
      if (f != null) await _cleanupTemp(f);
    }
  }

  Future<void> _edit(SftpName e, String dir) async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    final path = joinPath(dir, e.filename);
    Uint8List? bytes;
    SftpFile? f;
    try {
      f = await sftp.open(path);
      int? size;
      try {
        size = (await f.stat()).size;
      } catch (_) {
        size = e.attr.size;
      }
      if (size == null) {
        toast(l10n.cannotEditUnknownSize);
        return;
      }
      if (size > 2 * 1024 * 1024) {
        toast(l10n.fileTooLargeToEdit);
        return;
      }
      bytes = await f.readBytes();
    } catch (err) {
      toast(l10n.cannotOpenFile(_msg(err)));
      return;
    } finally {
      try {
        await f?.close();
      } catch (_) {}
    }
    if (bytes.contains(0)) {
      toast(l10n.notTextFileBinary);
      return;
    }
    final String text;
    try {
      // Strict: a lossy decode would corrupt the file on the next save.
      text = utf8.decode(bytes);
    } on FormatException {
      toast(l10n.notTextFileUtf8);
      return;
    }
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _TextEditor(
          title: e.filename,
          initial: text,
          onSave: (text) => _writeRemoteFile(sftp, path, text),
        ),
      ),
    );
    if (!mounted) return;
    // Refresh after the editor closes, including via the system back button.
    await _open(dir);
  }

  /// Saves [text] to [path] atomically: write a sibling temp file, close it,
  /// then rename it over the original. The original stays intact on failure.
  Future<void> _writeRemoteFile(
    SftpClient sftp,
    String path,
    String text,
  ) async {
    // Same directory (so the rename is atomic), short name (so it cannot
    // overflow the server's file name limit for a long original name).
    final tmp = joinPath(
      parentPath(path),
      '.nabby-save-${DateTime.now().microsecondsSinceEpoch}-${_saveSeq++}',
    );
    SftpFile? w;
    var ok = false;
    try {
      w = await sftp.open(
        tmp,
        mode:
            SftpFileOpenMode.write |
            SftpFileOpenMode.truncate |
            SftpFileOpenMode.create,
      );
      await w.writeBytes(Uint8List.fromList(utf8.encode(text)));
      await w.close();
      w = null;
      ok = true;
    } finally {
      try {
        await w?.close();
      } catch (_) {}
      if (!ok) {
        try {
          await sftp.remove(tmp);
        } catch (_) {}
      }
    }
    try {
      await sftp.rename(tmp, path);
    } catch (_) {
      try {
        await sftp.remove(tmp);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _upload() async {
    final l10n = AppLocalizations.of(context);
    final sftp = _sftp;
    if (sftp == null) return;
    // Snapshot: navigating while the picker or a transfer runs must not
    // redirect the remaining files into another folder.
    final dir = _path;
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    try {
      for (final f in files) {
        if (!mounted) break;
        Transfer? t;
        try {
          final remotePath = joinPath(dir, f.name);
          var exists = false;
          try {
            await sftp.stat(remotePath);
            exists = true;
          } catch (_) {}
          if (exists) {
            if (!await confirm(
              l10n.overwriteTitle,
              l10n.fileExistsReplace(f.name),
              ok: l10n.replace,
              destructive: true,
            )) {
              continue;
            }
          }
          if (!mounted) break;
          t = Transfer(f.name, true, await f.length());
          if (!mounted) break;
          _trackTransfer(t);
          final remote = await sftp.open(
            remotePath,
            mode:
                SftpFileOpenMode.create |
                SftpFileOpenMode.truncate |
                SftpFileOpenMode.write,
          );
          try {
            await remote
                .write(f.readAsByteStream(), onProgress: t.update)
                .done;
          } finally {
            try {
              await remote.close();
            } catch (_) {}
          }
          t.finish();
        } catch (err) {
          t?.finish(_msg(err));
          toast(l10n.uploadFailed(f.name, _msg(err)));
        }
      }
    } finally {
      try {
        await FilePicker.clearTemporaryFiles();
      } catch (_) {}
    }
    if (mounted) await _refresh();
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
    final name = await promptText(l10n.newFolder, label: l10n.name, ok: l10n.create);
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
    final name = await promptText(l10n.newFile, label: l10n.name, ok: l10n.create);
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
    final name = await promptText(l10n.rename, initial: e.filename, ok: l10n.rename);
    if (name == null || name.trim().isEmpty) return;
    final target = _resolvePath(dir, name);
    if (target == source) return;
    try {
      var exists = false;
      try {
        await sftp.stat(target);
        exists = true;
      } catch (_) {}
      if (exists &&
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
                    _share(e, dir);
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

  Widget _breadcrumbs() {
    final l10n = AppLocalizations.of(context);
    final parts = _path.split('/').where((p) => p.isNotEmpty).toList();
    final crumbs = <Widget>[_crumb('/', '/')];
    var acc = '';
    for (final p in parts) {
      acc = '$acc/$p';
      crumbs.add(const Icon(Icons.chevron_right, size: 16));
      crumbs.add(_crumb(p, acc));
    }
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          if (_path != '/' && _sftp != null)
            IconButton(
              tooltip: l10n.upOneFolder,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_upward, size: 18),
              onPressed: () => _open(parentPath(_path)),
            ),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [Row(children: crumbs)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _crumb(String label, String path) => InkWell(
    onTap: () => _open(path),
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: path == _path ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      // File rows use the app theme independently of the terminal palette.
      return Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(
          children: [
            _toolbar(context),
            Expanded(
              child: Stack(
                children: [
                  _body(context),
                  if (_sftp != null && _error == null)
                    PositionedDirectional(
                      end: 16,
                      bottom: 16,
                      child: _fabColumn(),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: AppLocalizations.of(context).closeSftp,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: _title(context),
        actions: _toolbarActions(context),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(40),
          child: _breadcrumbs(),
        ),
      ),
      floatingActionButton: _sftp == null ? null : _fabColumn(),
      body: _body(context),
    );
  }

  Widget _title(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'SFTP · ${widget.profile.displayName}',
        style: const TextStyle(fontSize: 16),
        overflow: TextOverflow.ellipsis,
      ),
      Text(
        widget.profile.address,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.outline,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );

  Widget _toolbar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const SizedBox(width: 8),
                Expanded(child: _title(context)),
                ..._toolbarActions(context),
              ],
            ),
          ),
          _breadcrumbs(),
        ],
      ),
    );
  }

  List<Widget> _toolbarActions(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return [
      IconButton(
        tooltip: l10n.home,
        icon: const Icon(Icons.home_outlined),
        onPressed: _sftp == null ? null : () => _open(_home),
      ),
      IconButton(
        tooltip: l10n.goToPath,
        icon: const Icon(Icons.drive_folder_upload_outlined),
        onPressed: _sftp == null
            ? null
            : () async {
                final p = await promptText(
                  l10n.goToPath,
                  initial: _path,
                  ok: l10n.go,
                );
                if (p == null || p.trim().isEmpty) return;
                final sftp = _sftp;
                if (sftp == null) return;
                final input = p.trim();
                try {
                  // Normalize relative input so breadcrumbs and ".." stay sane.
                  await _open(await sftp.absolute(input));
                } catch (e) {
                  toast(l10n.cannotOpenPath(input, _msg(e)));
                }
              },
      ),
      PopupMenuButton<String>(
        onSelected: (v) {
          switch (v) {
            case 'hidden':
              setState(() => _showHidden = !_showHidden);
            case 'name':
              setState(() => _sort = _Sort.name);
            case 'size':
              setState(() => _sort = _Sort.size);
            case 'date':
              setState(() => _sort = _Sort.date);
            case 'newfile':
              _newFile();
            case 'copy':
              Clipboard.setData(ClipboardData(text: _path));
              toast(l10n.pathCopied);
          }
        },
        itemBuilder: (_) => [
          CheckedPopupMenuItem(
            value: 'hidden',
            checked: _showHidden,
            child: Text(l10n.showHiddenFiles),
          ),
          const PopupMenuDivider(),
          CheckedPopupMenuItem(
            value: 'name',
            checked: _sort == _Sort.name,
            child: Text(l10n.sortByName),
          ),
          CheckedPopupMenuItem(
            value: 'size',
            checked: _sort == _Sort.size,
            child: Text(l10n.sortBySize),
          ),
          CheckedPopupMenuItem(
            value: 'date',
            checked: _sort == _Sort.date,
            child: Text(l10n.sortByDate),
          ),
          const PopupMenuDivider(),
          if (_sftp != null)
            PopupMenuItem(value: 'newfile', child: Text(l10n.newFile)),
          PopupMenuItem(value: 'copy', child: Text(l10n.copyCurrentPath)),
        ],
      ),
    ];
  }

  Widget _fabColumn() {
    final l10n = AppLocalizations.of(context);
    final tag = widget.session?.hashCode ?? identityHashCode(this);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton.small(
          heroTag: 'mkdir-$tag',
          tooltip: l10n.newFolder,
          onPressed: _sftp == null ? null : _mkdir,
          child: const Icon(Icons.create_new_folder_outlined),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          heroTag: 'upload-$tag',
          onPressed: _sftp == null ? null : _upload,
          icon: const Icon(Icons.upload),
          label: Text(l10n.upload),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visible = _visible;
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        for (final t in _transfers)
          ListenableBuilder(
            listenable: t,
            builder: (_, _) => ListTile(
              dense: true,
              leading: Icon(
                t.error != null
                    ? Icons.error_outline
                    : t.upload
                    ? Icons.upload
                    : Icons.download,
                size: 20,
                color: t.error != null ? Colors.redAccent : null,
              ),
              title: Text(t.name, overflow: TextOverflow.ellipsis),
              subtitle: t.error != null
                  ? Text(
                      t.error!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.redAccent,
                      ),
                    )
                  : LinearProgressIndicator(value: t.progress),
              trailing: Text(
                '${formatSize(t.done)}${t.total != null ? ' / ${formatSize(t.total)}' : ''}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        Expanded(
          child: _error != null
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 48,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _connect,
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 140),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount:
                        (visible.isEmpty && !_loading ? 1 : visible.length) +
                        (_path == '/' ? 0 : 1),
                    itemBuilder: (ctx, i) {
                      if (_path != '/' && i == 0) {
                        return ListTile(
                          leading: const Icon(Icons.arrow_upward),
                          title: const Text('..'),
                          onTap: () => _open(parentPath(_path)),
                        );
                      }
                      if (visible.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 32,
                            horizontal: 16,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.folder_open_rounded,
                                size: 44,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 12),
                              if (_items.isEmpty)
                                Text(l10n.emptyFolder)
                              else
                                TextButton.icon(
                                  onPressed: () =>
                                      setState(() => _showHidden = true),
                                  icon: const Icon(Icons.visibility_outlined),
                                  label: Text(l10n.showHiddenFiles),
                                ),
                            ],
                          ),
                        );
                      }
                      final e = visible[i - (_path == '/' ? 0 : 1)];
                      final dir = e.attr.isDirectory;
                      final link = e.attr.isSymbolicLink;
                      final mtime = e.attr.modifyTime;
                      final date = mtime == null
                          ? ''
                          : DateTime.fromMillisecondsSinceEpoch(
                              mtime * 1000,
                            ).toString().substring(0, 16);
                      return ListTile(
                        leading: Icon(
                          dir
                              ? Icons.folder
                              : link
                              ? Icons.link
                              : _iconFor(e.filename),
                          color: dir
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(
                          e.filename,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            e.longname.split(RegExp(r'\s+')).first,
                            if (!dir) formatSize(e.attr.size),
                            date,
                          ].where((s) => s.isNotEmpty).join('  ·  '),
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => _tap(e),
                        onLongPress: () => _fileActions(e, _path),
                        trailing: IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).showMenuTooltip,
                          icon: const Icon(Icons.more_vert),
                          onPressed: () => _fileActions(e, _path),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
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

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final snapshot = _c.text;
    setState(() => _saving = true);
    try {
      await widget.onSave(snapshot);
      _savedOnce = true;
      if (mounted) {
        setState(() {
          // Only clean when nothing was typed while the save was running.
          if (_c.text == snapshot) _dirty = false;
        });
      }
      toast(l10n.saved);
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
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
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
              onPressed: _saving ? null : _save,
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
        body: TextField(
          controller: _c,
          readOnly: _saving,
          expands: true,
          maxLines: null,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.multiline,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 13),
          onChanged: (_) {
            if (!_dirty) setState(() => _dirty = true);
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
    );
  }
}
