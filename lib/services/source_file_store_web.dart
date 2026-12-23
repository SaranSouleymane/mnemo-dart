import 'dart:typed_data';

const bool sourceFileStorageSupported = false;

Future<String?> saveSourceFile({
  required String sourceId,
  required String fileName,
  String? sourcePath,
  Uint8List? bytes,
}) async {
  return null;
}

Future<void> deleteSourceFile(String sourceId) async {}

Future<void> deleteAllSourceFiles() async {}

bool sourceFileExists(String? path) => false;

Future<Uint8List?> readSourceFile(String? path) async => null;
