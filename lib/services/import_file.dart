import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class ImportTooLarge implements Exception {
  const ImportTooLarge(this.maxBytes);
  final int maxBytes;
}

/// Some document providers don't know the length. Enforce the same limit
/// while streaming, before allocating a buffer for the complete file.
Future<Uint8List> readImportFile(
  PlatformFile file, {
  int maxBytes = 16 * 1024 * 1024,
}) async {
  final length = await file.length();
  if (length != null && length > maxBytes) throw ImportTooLarge(maxBytes);
  return readBounded(file.readAsByteStream(), maxBytes);
}

Future<Uint8List> readBounded(Stream<List<int>> stream, int maxBytes) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > maxBytes) throw ImportTooLarge(maxBytes);
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}
