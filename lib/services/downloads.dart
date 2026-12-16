import 'package:flutter/services.dart';

/// Saves files into the phone's public Downloads folder through the Android
/// side, so downloading does not pop a save dialog every time.
class DownloadsSaver {
  static const _channel = MethodChannel('nabby/downloads');

  /// Copies [path] into `Downloads/Nabby` as [name] and returns a human
  /// readable location. Returns null when the platform cannot do it (for
  /// example an Android version that still needs the system file picker), so
  /// the caller can fall back to a save dialog.
  static Future<String?> save(String path, String name) async {
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', {
        'path': path,
        'name': name,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      if (e.code == 'unsupported' || e.code == 'permission') return null;
      rethrow;
    }
  }

  /// Copies [path] into the document identified by [uri] (a content:// or
  /// file:// location picked by the user) and returns a human readable
  /// location. Returns null when the platform cannot do it, so the caller can
  /// fall back to reading the file into memory.
  static Future<String?> saveToUri(
    String path,
    String uri,
    String name,
  ) async {
    try {
      return await _channel.invokeMethod<String>('saveToUri', {
        'path': path,
        'uri': uri,
        'name': name,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      if (e.code == 'unsupported' || e.code == 'permission') return null;
      rethrow;
    }
  }
}
