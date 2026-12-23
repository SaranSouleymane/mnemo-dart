import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// La copie du fichier d'origine n'existe que sur les plateformes à disque.
const bool sourceFileStorageSupported = true;

/// Copie le fichier importé dans le dossier privé de l'application pour
/// pouvoir le rouvrir ensuite sans dépendre de son emplacement d'origine.
Future<String?> saveSourceFile({
  required String sourceId,
  required String fileName,
  String? sourcePath,
  Uint8List? bytes,
}) async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'sources', sourceId));
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, _safeName(fileName)));
    if (sourcePath != null && File(sourcePath).existsSync()) {
      await File(sourcePath).copy(file.path);
    } else if (bytes != null) {
      await file.writeAsBytes(bytes, flush: true);
    } else {
      return null;
    }
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> deleteSourceFile(String sourceId) async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'sources', sourceId));
    if (directory.existsSync()) await directory.delete(recursive: true);
  } catch (_) {
    // Un fichier orphelin ne doit jamais empêcher la suppression du cours.
  }
}

Future<void> deleteAllSourceFiles() async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'sources'));
    if (directory.existsSync()) await directory.delete(recursive: true);
  } catch (_) {}
}

bool sourceFileExists(String? path) {
  if (path == null || path.isEmpty) return false;
  try {
    return File(path).existsSync();
  } catch (_) {
    return false;
  }
}

Future<Uint8List?> readSourceFile(String? path) async {
  if (path == null || path.isEmpty) return null;
  try {
    final file = File(path);
    if (!file.existsSync()) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

String _safeName(String name) {
  final base = p.basename(name);
  final clean = base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  return clean.isEmpty ? 'document' : clean;
}
