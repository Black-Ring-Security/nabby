import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Android streams the temp file to Downloads/Nabby, or opens the system
/// document picker when direct access is unavailable. Null means cancelled.
/// Desktop platforms have no Android downloads bridge: the file is copied
/// into the user's Downloads folder (or saved via a save dialog when that
/// folder is unavailable).
class DownloadsSaver {
  static const _channel = MethodChannel('nabby/downloads');

  static Future<String?> save(String path, String name) async {
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', {
        'path': path,
        'name': name,
      });
    } on MissingPluginException {
      Directory? downloads;
      try {
        downloads = await getDownloadsDirectory();
      } catch (_) {
        // path_provider may have no downloads folder on some Linux setups.
      }
      downloads ??= _fallbackDownloadsDir();
      if (downloads != null) {
        await downloads.create(recursive: true);
        final dest = File('${downloads.path}/$name');
        await File(path).copy(dest.path);
        return dest.path;
      }
      final uri = await FilePicker.saveFile(
        fileName: name,
        bytes: await File(path).readAsBytes(),
      );
      return uri?.toFilePath();
    }
  }

  static Directory? _fallbackDownloadsDir() {
    final xdg = Platform.environment['XDG_DOWNLOAD_DIR'];
    if (xdg != null && xdg.isNotEmpty) return Directory(xdg);
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) return Directory('$home/Downloads');
    return null;
  }
}
