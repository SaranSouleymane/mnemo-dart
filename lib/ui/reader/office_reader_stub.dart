import 'dart:typed_data';

import 'package:flutter/material.dart';

const bool officeReaderSupported = false;

/// Le WebView n'existe pas sur le web : l'écran garde la vue texte.
class OfficeReader extends StatelessWidget {
  const OfficeReader({
    super.key,
    required this.asset,
    required this.fileName,
    required this.bytes,
    required this.fallback,
    this.dark = false,
    this.onFlashcard,
  });

  final String asset;
  final String fileName;
  final Uint8List bytes;
  final Widget fallback;
  final bool dark;
  final void Function(String texte)? onFlashcard;

  @override
  Widget build(BuildContext context) => fallback;
}
