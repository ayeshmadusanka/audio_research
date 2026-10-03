import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class VaultFileStore {
  Future<Uint8List> read(PlatformFile file) async {
    if (file.bytes != null) return file.bytes!;
    if (file.path == null) {
      throw const FileSystemException('File path unavailable');
    }
    return File(file.path!).readAsBytes();
  }

  Future<String?> save(
    Uint8List bytes,
    String fileName, {
    required bool encrypted,
  }) async {
    final isMobile = Platform.isAndroid || Platform.isIOS;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: encrypted ? 'Save encrypted audio' : 'Save decrypted audio',
      fileName: fileName,
      allowedExtensions: encrypted ? <String>['aenc'] : null,
      type: encrypted ? FileType.custom : FileType.any,
      bytes: isMobile ? bytes : null,
    );
    if (path == null) return null;
    if (!isMobile) await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }
}

final vaultFileStore = VaultFileStore();
