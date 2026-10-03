import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:web/web.dart' as web;

class VaultFileStore {
  Future<Uint8List> read(PlatformFile file) async {
    if (file.bytes == null) throw StateError('File data unavailable');
    return file.bytes!;
  }

  Future<String?> save(
    Uint8List bytes,
    String fileName, {
    required bool encrypted,
  }) async {
    final blob = web.Blob(<JSUint8Array>[bytes.toJS].toJS);
    final url = web.URL.createObjectURL(blob);
    final anchor =
        web.document.createElement('a') as web.HTMLAnchorElement
          ..href = url
          ..download = fileName
          ..click();
    web.URL.revokeObjectURL(url);
    return anchor.download;
  }
}

final vaultFileStore = VaultFileStore();
