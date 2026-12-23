import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String?> saveFigure({
  required String sourceId,
  required int page,
  required Uint8List bytes,
}) async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'figures', sourceId));
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, 'p$page.jpg'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> deleteFigures(String sourceId) async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'figures', sourceId));
    if (directory.existsSync()) await directory.delete(recursive: true);
  } catch (_) {
    // Un schéma orphelin ne doit jamais empêcher la suppression du cours.
  }
}

Future<void> deleteAllFigures() async {
  try {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(base.path, 'figures'));
    if (directory.existsSync()) await directory.delete(recursive: true);
  } catch (_) {}
}
