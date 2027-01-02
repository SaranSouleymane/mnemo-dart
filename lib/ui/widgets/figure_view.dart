import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'common.dart';
import 'figure_image.dart';

/// Vignette d'un schéma du cours, agrandissable d'un geste.
class FigureView extends StatelessWidget {
  const FigureView({super.key, required this.path, this.caption, this.height = 180});

  final String path;
  final String? caption;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _open(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: height,
              width: double.infinity,
              color: estBureau(context)
                  ? MnemoColors.background
                  : MnemoColors.surfaceLow,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  buildFigureImage(path),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.zoom_out_map_rounded, size: 15, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(Icons.image_outlined, size: 12, color: MnemoColors.textMuted),
            const SizedBox(width: 5),
            Text(
              caption?.trim().isNotEmpty == true ? caption!.trim() : 'Schéma du cours',
              style: TextStyle(fontSize: 11, color: MnemoColors.textMuted),
            ),
          ],
        ),
      ],
    );
  }

  void _open(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(
            caption?.trim().isNotEmpty == true ? caption!.trim() : 'Schéma du cours',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: Colors.white),
          ),
        ),
        body: InteractiveViewer(
          minScale: 0.8,
          maxScale: 6,
          child: Center(child: buildFigureImage(path, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
