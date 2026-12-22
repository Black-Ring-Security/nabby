import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:uuid/uuid.dart';

import 'sftp_transfer.dart';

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

/// Directory entries and picker filenames must identify one child. Typed
/// paths in Go to path and Move are deliberately handled separately.
bool isChildName(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !name.contains('\x00');

enum FileSort { name, size, date }

List<SftpName> visibleFiles(
  Iterable<SftpName> entries, {
  required FileSort sort,
  required bool showHidden,
  String query = '',
}) {
  final text = query.trim().toLowerCase();
  final result = entries
      .where(
        (entry) =>
            isChildName(entry.filename) &&
            (showHidden || !entry.filename.startsWith('.')) &&
            (text.isEmpty || entry.filename.toLowerCase().contains(text)),
      )
      .toList();
  result.sort((a, b) {
    if (a.attr.isDirectory != b.attr.isDirectory) {
      return a.attr.isDirectory ? -1 : 1;
    }
    final order = switch (sort) {
      FileSort.name => 0,
      FileSort.size => (b.attr.size ?? 0).compareTo(a.attr.size ?? 0),
      FileSort.date => (b.attr.modifyTime ?? 0).compareTo(
        a.attr.modifyTime ?? 0,
      ),
    };
    if (order != 0) return order;
    final nameOrder = a.filename.toLowerCase().compareTo(
      b.filename.toLowerCase(),
    );
    return nameOrder != 0 ? nameOrder : a.filename.compareTo(b.filename);
  });
  return result;
}

class RemoteFileChanged implements Exception {
  const RemoteFileChanged();
}

Future<SftpFileAttrs?> existingFile(SftpClient sftp, String path) async {
  try {
    return await sftp.stat(path, followLink: false);
  } on SftpStatusError catch (e) {
    if (e.code == SftpStatusCode.noSuchFile) return null;
    rethrow;
  }
}

bool _sameFile(SftpFileAttrs? a, SftpFileAttrs? b) {
  if (a == null || b == null) return a == b;
  return a.isFile &&
      b.isFile &&
      a.size == b.size &&
      a.modifyTime == b.modifyTime &&
      a.mode?.value == b.mode?.value &&
      a.userID == b.userID &&
      a.groupID == b.groupID;
}

/// Write to an exclusively-created sibling. Publish only after a successful
/// write, verified length, close and final check of the destination. Never
/// truncate the target or delete it as a fallback for unsupported rename.
Future<void> writeRemoteFile(
  SftpClient sftp,
  String path,
  Stream<Uint8List> bytes, {
  required int? length,
  required SftpFileAttrs? original,
  Uint8List? originalBytes,
  Transfer? transfer,
}) async {
  transfer?.checkCancelled();
  if (original != null && !original.isFile) throw const RemoteFileChanged();
  final temp = joinPath(parentPath(path), '.nabby-${const Uuid().v4()}.tmp');
  final file = await sftp.open(
    temp,
    mode:
        SftpFileOpenMode.create |
        SftpFileOpenMode.write |
        SftpFileOpenMode.exclusive,
  );
  var published = false;
  try {
    final permissions = original?.mode?.value;
    if (permissions != null) {
      // Avoid exposing a private file under a more permissive server umask.
      await file.setStat(
        SftpFileAttrs(mode: SftpFileMode.value(permissions & 0x1ff)),
      );
    }
    var consumed = 0;
    final counted = bytes.map((chunk) {
      transfer?.checkCancelled();
      consumed += chunk.length;
      return chunk;
    });
    transfer?.checkCancelled();
    await file.write(counted, onProgress: transfer?.update).done;
    transfer?.checkCancelled();
    final size = (await file.stat()).size;
    if ((length != null && length != consumed) ||
        (size != null && size != consumed)) {
      throw SftpError('Incomplete transfer');
    }
    await file.close();
    final current = await existingFile(sftp, path);
    if (!_sameFile(current, original)) throw const RemoteFileChanged();
    if (originalBytes != null) {
      // SFTP modification times have second resolution. A text file can be
      // replaced by one of exactly the same length in that window.
      final existing = await sftp.open(path);
      try {
        final latest = await existing.readBytes(
          length: originalBytes.length + 1,
        );
        if (!listEquals(latest, originalBytes)) throw const RemoteFileChanged();
      } finally {
        await existing.close();
      }
    }
    transfer?.beginFinalizing();
    await sftp.rename(temp, path);
    published = true;
  } finally {
    if (!published) {
      try {
        await file.close();
      } catch (_) {}
      try {
        await sftp.remove(temp);
      } catch (_) {}
    }
  }
}
