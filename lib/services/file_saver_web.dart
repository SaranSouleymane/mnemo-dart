import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';

Future<XFile> prepareShareFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
}) async {
  return XFile.fromData(bytes, name: name, mimeType: mimeType);
}
