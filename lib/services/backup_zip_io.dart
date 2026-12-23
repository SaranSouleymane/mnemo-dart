import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const bool backupZipSupported = true;

/// Écrit l'archive sur disque au fur et à mesure : les fichiers des cours
/// ne sont jamais chargés en mémoire en même temps. Renvoie le chemin du
/// ZIP, ou null en cas d'échec.
Future<String?> buildShareZip({
  required String zipName,
  required String manifestName,
  required Uint8List manifest,
  required Map<String, String> files,
}) async {
  final directory = await getTemporaryDirectory();
  final path = p.join(directory.path, zipName);
  final encoder = ZipFileEncoder();
  try {
    // Niveau 0 : les PDF et Office sont déjà compressés, autant copier vite.
    encoder.create(path, level: 0);
    encoder.addArchiveFile(ArchiveFile(manifestName, manifest.length, manifest));
    for (final entry in files.entries) {
      final file = File(entry.value);
      if (!file.existsSync()) continue;
      await encoder.addFile(file, entry.key);
    }
    await encoder.close();
    return path;
  } catch (_) {
    try {
      encoder.closeSync();
    } catch (_) {}
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
    return null;
  }
}

Future<({int count, int bytes})> localSourceFilesSize(List<String?> paths) async {
  var count = 0;
  var bytes = 0;
  for (final path in paths) {
    if (path == null || path.isEmpty) continue;
    try {
      final file = File(path);
      if (!file.existsSync()) continue;
      count++;
      bytes += file.lengthSync();
    } catch (_) {}
  }
  return (count: count, bytes: bytes);
}
