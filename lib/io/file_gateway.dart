import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedFile {
  const PickedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Batas ke sistem berkas Android (Storage Access Framework). Tes memakai tiruan.
abstract class FileGateway {
  /// Meminta pengguna memilih lokasi lalu menulis [bytes]. False bila dibatalkan.
  Future<bool> save({required String fileName, required Uint8List bytes, required String mimeType});

  /// Meminta pengguna memilih satu berkas; null bila dibatalkan.
  Future<PickedFile?> pick();
}

class SystemFileGateway implements FileGateway {
  const SystemFileGateway();

  @override
  Future<bool> save({required String fileName, required Uint8List bytes, required String mimeType}) async {
    final uri = await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: mimeType);
    return uri != null;
  }

  @override
  Future<PickedFile?> pick() async {
    // Filter ekstensi tidak andal di Android (bergantung tipe MIME), jadi
    // semua berkas boleh dipilih dan isinya divalidasi setelahnya.
    final f = await FilePicker.pickFile();
    if (f == null) return null;
    return PickedFile(f.name, await f.readAsBytes());
  }
}
