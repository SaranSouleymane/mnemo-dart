import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<XFile> prepareShareFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final directory = await getTemporaryDirectory();
  final file = File(p.join(directory.path, name));
  await file.writeAsBytes(bytes, flush: true);
  return XFile(file.path, mimeType: mimeType);
}
