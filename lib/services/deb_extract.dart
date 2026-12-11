import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Minimal `.deb` (ar) extractor for Termux packages.
///
/// Pulls `data.tar.*` out of the archive and writes selected files under
/// [prefix] (typically `…/linux/prefix`), stripping the Termux
/// `data/data/com.termux/files/usr` path prefix.
class DebExtract {
  static const _termuxUsr = 'data/data/com.termux/files/usr/';

  /// Extracts [deb] into [prefix]. Returns paths of written files (relative).
  static Future<List<String>> extractToPrefix(File deb, Directory prefix) async {
    final bytes = await deb.readAsBytes();
    final dataTar = _dataTarFromDeb(bytes);
    final archive = TarDecoder().decodeBytes(dataTar);
    final written = <String>[];
    for (final entry in archive) {
      if (!entry.isFile) continue;
      var name = entry.name;
      if (name.startsWith('./')) name = name.substring(2);
      if (!name.startsWith(_termuxUsr)) continue;
      final rel = name.substring(_termuxUsr.length);
      if (rel.isEmpty) continue;
      final out = File('${prefix.path}/$rel');
      await out.parent.create(recursive: true);
      await out.writeAsBytes(entry.content, flush: true);
      written.add(rel);
    }
    return written;
  }

  static Uint8List _dataTarFromDeb(Uint8List deb) {
    if (deb.length < 8 || utf8.decode(deb.sublist(0, 8)) != '!<arch>\n') {
      throw const FormatException('Not a .deb (ar) archive');
    }
    var offset = 8;
    while (offset + 60 <= deb.length) {
      final header = utf8.decode(deb.sublist(offset, offset + 60));
      final name = header.substring(0, 16).trim();
      final size = int.parse(header.substring(48, 58).trim());
      offset += 60;
      final body = deb.sublist(offset, offset + size);
      offset += size;
      if (offset % 2 == 1) offset++; // ar padding
      if (name.startsWith('data.tar')) {
        if (name.contains('.xz')) {
          return Uint8List.fromList(XZDecoder().decodeBytes(body));
        }
        if (name.contains('.gz') || name.endsWith('.tar.gz')) {
          return Uint8List.fromList(GZipDecoder().decodeBytes(body));
        }
        if (name.contains('.zst')) {
          throw const FormatException('zstd data.tar not supported');
        }
        return body; // plain tar
      }
    }
    throw const FormatException('data.tar.* not found in .deb');
  }
}
