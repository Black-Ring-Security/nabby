import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
// `path` comes in through the archive/http dependencies; it is not declared
// in this app's pubspec, but it is the correct way to reason about paths.
// ignore: depend_on_referenced_packages
import 'package:path/path.dart' as p;

/// Minimal `.deb` (ar) extractor for Termux packages.
///
/// Pulls `data.tar.*` out of the archive and writes selected files under
/// [prefix] (typically `…/linux/prefix`), stripping the Termux
/// `data/data/com.termux/files/usr` path prefix.
class DebExtract {
  static const _termuxUsr = 'data/data/com.termux/files/usr/';
  static const _termuxUsrRoot = '/data/data/com.termux/files/usr';

  /// Hard cap on bytes written while unpacking, against decompression bombs.
  static const _maxExtractedBytes = 1 << 30; // 1 GiB
  static const _maxEntries = 200000;
  static const _maxArEntryBytes = 1 << 30;

  /// Extracts [deb] into [prefix]. Returns paths of written files (relative).
  static Future<List<String>> extractToPrefix(
    File deb,
    Directory prefix,
  ) {
    final debPath = deb.path;
    final prefixPath = prefix.path;
    // Parsing/decompressing a package blocks for a while; keep it off the UI
    // isolate. The data.tar itself is streamed, never held whole in memory.
    return Isolate.run(
      () => _extractToPrefixSync(debPath, prefixPath),
      debugName: 'nabby-deb-extract',
    );
  }

  static List<String> _extractToPrefixSync(
    String debPath,
    String prefixPath,
  ) {
    final range = _dataTarRange(debPath);
    final written = <String>[];
    final links = <_PendingLink>[];
    final modes = <int, List<String>>{};
    var totalWritten = 0;
    var entries = 0;

    final input = InputFileStream(debPath);
    try {
      final body = InputFileStream.fromFileStream(
        input,
        position: range.offset,
        length: range.length,
      );
      final InputStream tar;
      switch (range.compression) {
        case _Compression.xz:
          tar = XZDecoder().decodeLazy(body, verify: true);
        case _Compression.gzip:
          tar = GZipDecoder().decodeLazy(body, verify: true);
        case _Compression.none:
          tar = body;
        case _Compression.zstd:
          throw const FormatException('zstd data.tar is not supported');
      }

      final decoder = TarDecoder();
      decoder.decodeStream(
        tar,
        verify: true,
        throwOnError: true,
        callback: (entry) {
          // Keep the raw header around: it carries the tar type flag, which
          // ArchiveFile folds into "file"/"directory".
          final header = decoder.files.last;
          final type = header.typeFlag;
          if (type == TarFile.fifo ||
              type == TarFile.charSpec ||
              type == TarFile.blockSpec) {
            return;
          }
          entries++;
          if (entries > _maxEntries) {
            throw const FormatException('data.tar has too many entries');
          }
          final rel = _relativeName(entry.name);
          if (rel == null) return;
          final outPath = _safeJoin(prefixPath, rel);
          if (outPath == null) return;

          if (entry.isSymbolicLink || entry.isHardLink) {
            links.add(_PendingLink(
              outPath: outPath,
              target: entry.symbolicLink ?? '',
              isHardLink: entry.isHardLink,
              mode: header.mode,
            ));
            return;
          }
          if (!entry.isFile) {
            Directory(outPath).createSync(recursive: true);
            return;
          }
          totalWritten += entry.size;
          if (totalWritten > _maxExtractedBytes) {
            throw const FormatException(
              'data.tar expands past the size limit',
            );
          }
          File(outPath).parent.createSync(recursive: true);
          final out = OutputFileStream(outPath);
          try {
            entry.writeContent(out);
            out.flush();
          } catch (_) {
            out.closeSync();
            try {
              File(outPath).deleteSync();
            } catch (_) {}
            rethrow;
          } finally {
            out.closeSync();
          }
          final mode = header.mode & 0x1ff;
          if (mode != 0 && mode != 0x1a4) {
            (modes[mode] ??= <String>[]).add(outPath);
          }
          written.add(rel);
        },
      );
      // The tar can end before the compressed stream does; drain it so the
      // xz/gzip checksum is verified too.
      while (!tar.isEOS) {
        tar.readBytes(1 << 16);
      }
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Invalid data.tar: $e');
    } finally {
      input.closeSync();
    }

    // Links go last so no later entry can be written through one of them.
    for (final link in links) {
      final rel = _writeLink(link, prefixPath);
      if (rel != null) written.add(rel);
    }
    modes.forEach(_chmod);
    return written;
  }

  /// Strips the Termux prefix; null when the entry is outside it.
  static String? _relativeName(String name) {
    var n = name;
    while (n.startsWith('./')) {
      n = n.substring(2);
    }
    if (n.startsWith('/')) return null;
    if (!n.startsWith(_termuxUsr)) return null;
    final rel = n.substring(_termuxUsr.length);
    return rel.isEmpty ? null : rel;
  }

  /// Joins [rel] under [prefixPath], refusing `..`/absolute escapes.
  static String? _safeJoin(String prefixPath, String rel) {
    final root = p.normalize(p.absolute(prefixPath));
    if (p.isAbsolute(rel)) return null;
    for (final part in p.posix.split(rel)) {
      if (part == '..') return null;
    }
    final out = p.normalize(p.join(root, rel));
    if (out == root || !p.isWithin(root, out)) return null;
    return out;
  }

  static String? _writeLink(_PendingLink link, String prefixPath) {
    final root = p.normalize(p.absolute(prefixPath));
    final linkPath = link.outPath;
    String resolved;
    if (link.isHardLink) {
      resolved = p.normalize(p.join(p.dirname(linkPath), link.target));
    } else if (p.isAbsolute(link.target)) {
      // Absolute Termux targets are remapped into our prefix; any other
      // absolute target would escape it, so it is refused.
      if (link.target != _termuxUsrRoot &&
          !link.target.startsWith('$_termuxUsrRoot/')) {
        return null;
      }
      final tail = link.target
          .substring(_termuxUsrRoot.length)
          .replaceFirst(RegExp('^/+'), '');
      resolved = p.normalize(p.join(root, tail));
    } else {
      resolved = p.normalize(p.join(p.dirname(linkPath), link.target));
    }
    if (resolved != root && !p.isWithin(root, resolved)) return null;

    _deleteExisting(linkPath);
    Directory(p.dirname(linkPath)).createSync(recursive: true);

    if (link.isHardLink) {
      final target = File(resolved);
      if (!target.existsSync()) return null;
      String realTarget;
      try {
        realTarget = target.resolveSymbolicLinksSync();
      } catch (_) {
        return null;
      }
      if (realTarget != root && !p.isWithin(root, realTarget)) return null;
      // dart:io cannot create hard links; a copy keeps the content and is
      // safe (the target is validated to live inside the prefix).
      target.copySync(linkPath);
      if (link.mode != 0) _chmod(link.mode, [linkPath]);
      return p.relative(linkPath, from: root);
    }

    final storedTarget = p.isAbsolute(link.target)
        ? resolved
        : p.relative(resolved, from: p.dirname(linkPath));
    Link(linkPath).createSync(storedTarget);
    return p.relative(linkPath, from: root);
  }

  static void _deleteExisting(String path) {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    switch (type) {
      case FileSystemEntityType.notFound:
        return;
      case FileSystemEntityType.directory:
        Directory(path).deleteSync(recursive: true);
      case FileSystemEntityType.link:
        Link(path).deleteSync();
      default:
        File(path).deleteSync();
    }
  }

  /// Applies tar permissions in batches; best effort where chmod is missing.
  static void _chmod(int mode, List<String> paths) {
    final octal = (mode & 0x1ff).toRadixString(8).padLeft(3, '0');
    for (var i = 0; i < paths.length; i += 50) {
      final end = i + 50 < paths.length ? i + 50 : paths.length;
      try {
        Process.runSync('chmod', [octal, ...paths.sublist(i, end)]);
      } catch (_) {
        // Extraction result is still usable without exact modes.
      }
    }
  }

  /// Locates `data.tar.*` in the ar archive without loading the .deb.
  static _TarRange _dataTarRange(String debPath) {
    final raf = File(debPath).openSync();
    try {
      final fileLength = raf.lengthSync();
      final magic = raf.readSync(8);
      if (magic.length != 8 || latin1.decode(magic) != '!<arch>\n') {
        throw const FormatException('Not a .deb (ar) archive');
      }
      var offset = 8;
      while (offset + 60 <= fileLength) {
        raf.setPositionSync(offset);
        final rawHeader = raf.readSync(60);
        if (rawHeader.length < 60) {
          throw const FormatException('Truncated ar header');
        }
        final header = latin1.decode(rawHeader);
        final name = header
            .substring(0, 16)
            .trim()
            .replaceFirst(RegExp(r'/$'), '');
        final sizeField = header.substring(48, 58).trim();
        final size = int.tryParse(sizeField);
        if (size == null || size < 0 || size > _maxArEntryBytes) {
          throw FormatException(
            'Invalid ar entry size "$sizeField" for "$name"',
          );
        }
        final bodyOffset = offset + 60;
        if (bodyOffset + size > fileLength) {
          throw FormatException('Truncated ar entry "$name"');
        }
        if (name.startsWith('data.tar')) {
          return _TarRange(bodyOffset, size, _compressionOf(name));
        }
        offset = bodyOffset + size;
        if (offset.isOdd) offset++; // ar padding
      }
      if (offset < fileLength) {
        throw const FormatException('Truncated ar header');
      }
      throw const FormatException('data.tar.* not found in .deb');
    } finally {
      raf.closeSync();
    }
  }

  static _Compression _compressionOf(String name) {
    if (name.contains('.xz')) return _Compression.xz;
    if (name.contains('.gz')) return _Compression.gzip;
    if (name.contains('.zst')) return _Compression.zstd;
    return _Compression.none;
  }
}

enum _Compression { xz, gzip, zstd, none }

class _TarRange {
  const _TarRange(this.offset, this.length, this.compression);

  final int offset;
  final int length;
  final _Compression compression;
}

class _PendingLink {
  const _PendingLink({
    required this.outPath,
    required this.target,
    required this.isHardLink,
    required this.mode,
  });

  final String outPath;
  final String target;
  final bool isHardLink;
  final int mode;
}
