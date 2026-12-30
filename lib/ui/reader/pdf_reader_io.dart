import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/theme.dart';

/// Deux dispositions de lecture : une page à la fois (glissement horizontal)
/// ou défilement continu (pages empilées, sans espace).
enum PdfLayout { page, continuous }

class LocalPdfView extends StatefulWidget {
  const LocalPdfView({super.key, required this.path, this.onProgress});

  final String path;
  final void Function(int page, int pages)? onProgress;

  @override
  State<LocalPdfView> createState() => _LocalPdfViewState();
}

class _LocalPdfViewState extends State<LocalPdfView> {
  PdfLayout _layout = PdfLayout.page;
  int _page = 1;
  int _pages = 0;
  String? _error;

  void _toggleLayout() {
    setState(() {
      _layout = _layout == PdfLayout.page
          ? PdfLayout.continuous
          : PdfLayout.page;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1800),
          content: Text(
            _layout == PdfLayout.page
                ? 'Lecture page par page : glisse à gauche ou à droite.'
                : 'Lecture continue : fais défiler de haut en bas.',
          ),
        ),
      );
  }

  /// Rendu bureau (Windows/macOS/Linux) via pdfrx : PDFium est embarqué
  /// par le paquet, contrairement à flutter_pdfview réservé au mobile.
  Widget _vueBureau({required bool dark, required bool continuous}) {
    return PdfViewer.file(
      widget.path,
      key: ValueKey('bureau-${_layout.name}-$dark'),
      initialPageNumber: _page.clamp(1, 1 << 20),
      params: PdfViewerParams(
        backgroundColor: MnemoColors.background,
        margin: 12,
        layoutPages: continuous ? null : _dispositionHorizontale,
        onViewerReady: (document, _) {
          if (!mounted) return;
          setState(() {
            _pages = document.pages.length;
            if (_page > _pages) _page = _pages;
          });
          widget.onProgress?.call(_page, _pages);
        },
        onPageChanged: (page) {
          if (!mounted || page == null) return;
          setState(() => _page = page);
          widget.onProgress?.call(_page, _pages);
        },
        onDocumentLoadFinished: (_, succes) {
          if (!succes && mounted) {
            setState(() => _error = 'fichier illisible ou protégé');
          }
        },
      ),
    );
  }

  static PdfPageLayout _dispositionHorizontale(
    List<PdfPage> pages,
    PdfViewerParams params,
  ) {
    final hauteur =
        pages.fold(0.0, (m, page) => math.max(m, page.height)) +
        params.margin * 2;
    final emplacements = <Rect>[];
    var x = params.margin;
    for (final page in pages) {
      emplacements.add(
        Rect.fromLTWH(x, (hauteur - page.height) / 2, page.width, page.height),
      );
      x += page.width + params.margin;
    }
    return PdfPageLayout(
      pageLayouts: emplacements,
      documentSize: Size(x, hauteur),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final continuous = _layout == PdfLayout.continuous;
    final bureau = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Stack(
      children: [
        Positioned.fill(
          child: bureau
              ? _vueBureau(dark: dark, continuous: continuous)
              : PDFView(
                  // swipeHorizontal et autoSpacing ne peuvent pas être modifiés à
                  // chaud : la clé recrée la vue native quand la disposition change.
                  key: ValueKey('${_layout.name}-$dark'),
                  filePath: widget.path,
                  enableSwipe: true,
                  swipeHorizontal: !continuous,
                  autoSpacing: !continuous,
                  pageFling: !continuous,
                  pageSnap: !continuous,
                  showScrollIndicators: continuous,
                  defaultPage: (_page - 1).clamp(0, 1 << 20),
                  nightMode: dark,
                  backgroundColor: MnemoColors.background,
                  fitPolicy: FitPolicy.WIDTH,
                  onRender: (pages) {
                    if (pages != null) {
                      setState(() {
                        _pages = pages;
                        if (_page > pages) _page = pages;
                      });
                      widget.onProgress?.call(_page, _pages);
                    }
                  },
                  onPageChanged: (page, total) {
                    setState(() {
                      _page = (page ?? 0) + 1;
                      if (total != null) _pages = total;
                    });
                    widget.onProgress?.call(_page, _pages);
                  },
                  onError: (error) {
                    setState(() => _error = error.toString());
                  },
                ),
        ),
        if (_error != null)
          Positioned.fill(
            child: ColoredBox(
              color: MnemoColors.background,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Impossible d\'afficher ce PDF : $_error',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 12,
          right: 12,
          child: Material(
            color: MnemoColors.surface,
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: MnemoColors.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _toggleLayout,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      continuous
                          ? Icons.swap_horiz_rounded
                          : Icons.view_day_rounded,
                      size: 17,
                      color: MnemoColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      continuous ? 'Page' : 'Continu',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: MnemoColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_pages > 0)
          Positioned(
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: MnemoColors.surface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: MnemoColors.border),
              ),
              child: Text(
                '$_page / $_pages',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: MnemoColors.text,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
