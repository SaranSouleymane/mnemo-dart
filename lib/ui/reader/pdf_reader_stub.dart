import 'package:flutter/material.dart';

class LocalPdfView extends StatelessWidget {
  const LocalPdfView({super.key, required this.path, this.onProgress});

  final String path;
  final void Function(int page, int pages)? onProgress;

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Le lecteur PDF est disponible sur l\'application Android.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
