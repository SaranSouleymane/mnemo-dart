import 'dart:typed_data';

const bool backupZipSupported = false;

Future<String?> buildShareZip({
  required String zipName,
  required String manifestName,
  required Uint8List manifest,
  required Map<String, String> files,
}) async {
  return null;
}

Future<({int count, int bytes})> localSourceFilesSize(List<String?> paths) async {
  return (count: 0, bytes: 0);
}
