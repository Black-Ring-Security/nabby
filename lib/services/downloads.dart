import 'package:flutter/services.dart';

/// Android streams the temp file to Downloads/Nabby, or opens the system
/// document picker when direct access is unavailable. Null means cancelled.
class DownloadsSaver {
  static const _channel = MethodChannel('nabby/downloads');

  static Future<String?> save(String path, String name) => _channel
      .invokeMethod<String>('saveToDownloads', {'path': path, 'name': name});
}
