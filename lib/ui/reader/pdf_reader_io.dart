import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart' hide PdfAnnotation;

import '../../core/theme.dart';
import '../../models/pdf_annotation.dart';
import '../../services/pdf_annotation_store_io.dart';
import '../widgets/common.dart';
import 'pdf_reader_controller.dart';

/// Deux dispositions de lecture : une page à la fois (glissement horizontal)
/// ou défilement continu (pages empilées).
enum PdfLayout { page, continuous }

/// Lecteur PDF (pdfrx sur toutes les plateformes) : sélection de texte,
/// surlignage, soulignage et création de flashcards par l'IA.
class LocalPdfView extends StatefulWidget {
  const LocalPdfView({
    super.key,
    required this.path,
    required this.controller,
    this.onFlashcard,
    this.onProgress,
  });

  final String path;
  final PdfReaderController controller;

  /// Reçoit le passage sélectionné pour générer des flashcards avec l'IA.
  final void Function(String texte)? onFlashcard;

  final void Function(int page, int pages)? onProgress;

  @override
  State<LocalPdfView> createState() => _LocalPdfViewState();
}

class _LocalPdfViewState extends State<LocalPdfView> {
  final PdfViewerController _vue = PdfViewerController();
  PdfLayout _layout = PdfLayout.page;
  int _page = 1;
  int _pages = 0;
  String? _error;

  Map<int, List<PdfAnnotation>> _annotations = {};
  Map<int, List<PdfAnnotation>> _sauvegarde = {};
  final List<Map<int, List<PdfAnnotation>>> _undo = [];
  final List<Map<int, List<PdfAnnotation>>> _redo = [];
  String _couleurSurbrillance = pdfCouleurSurbrillanceDefaut;
  String _couleurSoulignement = pdfCouleurSoulignementDefaut;
  String _surbrillanceSauvee = pdfCouleurSurbrillanceDefaut;
  String _soulignementSauve = pdfCouleurSoulignementDefaut;

  PdfTextSelection? _selection;
  String _texteSelection = '';

  bool get _modifs => widget.controller.modifsNonEnregistrees;

  @override
  void initState() {
    super.initState();
    final etat = PdfAnnotationStore.charger(widget.path);
    _annotations = etat.annotations;
    _couleurSurbrillance = etat.surbrillance;
    _couleurSoulignement = etat.soulignement;
    _sauvegarde = _copieAnnotations();
    _surbrillanceSauvee = _couleurSurbrillance;
    _soulignementSauve = _couleurSoulignement;
    widget.controller.attacher(_enregistrerAnnotations);
  }

  @override
  void didUpdateWidget(covariant LocalPdfView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.detacher();
      widget.controller.attacher(_enregistrerAnnotations);
    }
  }

  @override
  void dispose() {
    widget.controller.detacher();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Annotations
  // ------------------------------------------------------------------
  void _notifierModifs() {
    widget.controller.signalerModifs(!_etatEnregistre());
  }

  bool _etatEnregistre() {
    if (_couleurSurbrillance != _surbrillanceSauvee ||
        _couleurSoulignement != _soulignementSauve) {
      return false;
    }
    if (_annotations.length != _sauvegarde.length) return false;
    for (final entree in _annotations.entries) {
      final autre = _sauvegarde[entree.key];
      if (autre == null || autre.length != entree.value.length) return false;
      for (var i = 0; i < entree.value.length; i++) {
        final a = entree.value[i];
        final b = autre[i];
        if (a.type != b.type || a.couleur != b.couleur) return false;
        if (a.rects.length != b.rects.length) return false;
        for (var j = 0; j < a.rects.length; j++) {
          if (a.rects[j] != b.rects[j]) return false;
        }
      }
    }
    return true;
  }

  Future<bool> _enregistrerAnnotations() async {
    final ok = await PdfAnnotationStore.enregistrer(
      widget.path,
      PdfAnnotationsEtat(
        annotations: _annotations,
        surbrillance: _couleurSurbrillance,
        soulignement: _couleurSoulignement,
      ),
    );
    if (!mounted) return ok;
    if (ok) {
      _sauvegarde = _copieAnnotations();
      _surbrillanceSauvee = _couleurSurbrillance;
      _soulignementSauve = _couleurSoulignement;
      widget.controller.signalerModifs(false);
      setState(() {});
      // Avec un marquage « lu » en attente, c'est le message global de
      // l'écran qui confirme l'enregistrement des deux à la fois.
      if (!widget.controller.marqueEnAttente) {
        showToast(context, 'Annotations enregistrées.');
      }
    } else {
      showToast(context, 'Impossible d\'enregistrer les annotations.');
    }
    return ok;
  }

  Map<int, List<PdfAnnotation>> _copieAnnotations() => {
        for (final entree in _annotations.entries)
          entree.key: [for (final a in entree.value) a.copie()],
      };

  void _surSelection(PdfTextSelection selection) {
    if (!selection.hasSelectedText) {
      if (mounted && (_texteSelection.isNotEmpty || _selection != null)) {
        setState(() {
          _selection = null;
          _texteSelection = '';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _selection = selection);
    selection.getSelectedText().then((texte) {
      if (!mounted || !identical(selection, _selection)) return;
      setState(() => _texteSelection = texte.trim());
    });
  }

  /// Boîtes d'une sélection, une par ligne : `PdfPageTextRange.bounds` est le
  /// rectangle englobant, qui ferait un seul trait sur toute la largeur d'une
  /// sélection de plusieurs lignes. On regroupe donc les caractères par ligne.
  List<PdfRect> _rectsParLigne(PdfPageTextRange plage, PdfPage page) {
    final texte = plage.pageText;
    final lignes = <PdfRect>[];
    for (var i = plage.start; i < plage.end; i++) {
      if (i < 0 || i >= texte.charRects.length) continue;
      final brut = texte.charRects[i];
      if (brut.isEmpty) continue;
      final r = brut.rotate(page.rotation.index, page);
      if (lignes.isEmpty) {
        lignes.add(r);
        continue;
      }
      final courante = lignes.last;
      final chevauchement =
          math.min(courante.top, r.top) - math.max(courante.bottom, r.bottom);
      final hauteur = math.min(courante.height, r.height);
      final ecart = math.max(courante.left - r.right, r.left - courante.right);
      if (chevauchement >= hauteur * 0.5 && ecart <= hauteur * 3) {
        lignes[lignes.length - 1] = courante.merge(r);
      } else {
        lignes.add(r);
      }
    }
    return lignes;
  }

  Future<void> _appliquerAnnotation(String type) async {
    final selection = _selection;
    if (selection == null) return;
    final ranges = await selection.getSelectedTextRanges();
    if (ranges.isEmpty) return;
    final pages = _vue.pages;
    final copie = _copieAnnotations();
    final couleur =
        type == 'highlight' ? _couleurSurbrillance : _couleurSoulignement;
    for (final plage in ranges) {
      final index = plage.pageNumber - 1;
      if (index < 0 || index >= pages.length) continue;
      final page = pages[index];
      // Les bounds pdfrx sont en coordonnées PDF d'origine : on applique la
      // rotation de la page avant de normaliser, sinon la ligne ne suit pas
      // le texte sur les pages pivotées.
      final rects = <Rect>[
        for (final b in _rectsParLigne(plage, page))
          Rect.fromLTWH(
            (b.left / page.width).clamp(0.0, 1.0),
            ((page.height - b.top) / page.height).clamp(0.0, 1.0),
            (b.width / page.width).clamp(0.0, 1.0),
            (b.height / page.height).clamp(0.0, 1.0),
          ),
      ];
      if (rects.isEmpty) continue;
      final liste = copie.putIfAbsent(plage.pageNumber, () => []);
      final existante = liste
          .where((a) => a.type == type && a.couleur == couleur)
          .toList();
      if (existante.isNotEmpty) {
        existante.first.rects.addAll(rects);
      } else {
        liste.add(PdfAnnotation(type: type, couleur: couleur, rects: rects));
      }
    }
    _undo.add(_annotations);
    _redo.clear();
    setState(() {
      _annotations = copie;
    });
    _notifierModifs();
    await _effacerSelection();
  }

  void _annuler() {
    if (_undo.isEmpty) return;
    _redo.add(_annotations);
    setState(() {
      _annotations = _undo.removeLast();
    });
    _notifierModifs();
  }

  void _refaire() {
    if (_redo.isEmpty) return;
    _undo.add(_annotations);
    setState(() {
      _annotations = _redo.removeLast();
    });
    _notifierModifs();
  }

  Future<void> _effacerSelection() async {
    try {
      await _vue.textSelectionDelegate.clearTextSelection();
    } catch (_) {}
    if (!mounted) return;
    if (_selection != null || _texteSelection.isNotEmpty) {
      setState(() {
        _selection = null;
        _texteSelection = '';
      });
    }
  }

  Future<void> _copierSelection() async {
    try {
      await _vue.textSelectionDelegate.copyTextSelection();
      if (!mounted) return;
      showToast(context, 'Passage copié.');
    } catch (_) {}
  }

  Future<void> _flashcardSelection() async {
    final texte = _texteSelection.trim();
    if (texte.isEmpty) return;
    final callback = widget.onFlashcard;
    await _effacerSelection();
    callback?.call(texte);
  }

  Future<void> _choisirCouleur(String type) async {
    final actuelle =
        type == 'highlight' ? _couleurSurbrillance : _couleurSoulignement;
    final choix = await ouvrirFeuille<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Couleur de ${type == 'highlight' ? 'surlignage' : 'soulignage'}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: MnemoColors.text,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final hexa in pdfCouleursAnnotations)
                    GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(hexa),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: couleurDepuisHex(hexa),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: hexa == actuelle
                                ? MnemoColors.text
                                : MnemoColors.border,
                            width: hexa == actuelle ? 2.4 : 1.4,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choix == null || !mounted) return;
    setState(() {
      if (type == 'highlight') {
        _couleurSurbrillance = choix;
      } else {
        _couleurSoulignement = choix;
      }
    });
    _notifierModifs();
  }

  void _peindreAnnotations(Canvas canvas, Rect pageRect, PdfPage page) {
    final liste = _annotations[page.pageNumber];
    if (liste == null || liste.isEmpty) return;
    for (final annotation in liste) {
      final couleur = couleurDepuisHex(annotation.couleur);
      for (final r in annotation.rects) {
        final rect = Rect.fromLTWH(
          pageRect.left + r.left * pageRect.width,
          pageRect.top + r.top * pageRect.height,
          r.width * pageRect.width,
          r.height * pageRect.height,
        );
        if (annotation.type == 'underline') {
          final epaisseur = math.min(3.5, math.max(1.2, rect.height * 0.08));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                rect.left,
                rect.bottom - epaisseur,
                rect.width,
                epaisseur,
              ),
              const Radius.circular(1),
            ),
            Paint()..color = couleur,
          );
        } else {
          canvas.drawRect(
            rect,
            Paint()..color = couleur.withValues(alpha: 0.35),
          );
        }
      }
    }
  }

  // ------------------------------------------------------------------
  // Disposition et page
  // ------------------------------------------------------------------
  void _toggleLayout() {
    setState(() {
      _layout =
          _layout == PdfLayout.page ? PdfLayout.continuous : PdfLayout.page;
      _selection = null;
      _texteSelection = '';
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

  Widget _vuePdf({required bool dark, required bool continuous}) {
    return PdfViewer.file(
      widget.path,
      key: ValueKey('pdf-${_layout.name}-$dark'),
      controller: _vue,
      initialPageNumber: _page.clamp(1, 1 << 20),
      params: PdfViewerParams(
        backgroundColor: estBureau(context)
            ? MnemoColors.background
            : MnemoColors.surfaceLow,
        margin: 12,
        layoutPages: continuous ? null : _dispositionHorizontale,
        // Sans cela, pdfrx garde l'inertie de l'InteractiveViewer (très courte) :
        // le glissement s'arrête après quelques pages même avec un geste rapide.
        scrollPhysics: PdfViewerParams.getScrollPhysics(context),
        pagePaintCallbacks: [_peindreAnnotations],
        textSelectionParams: PdfTextSelectionParams(
          enabled: true,
          onTextSelectionChange: _surSelection,
        ),
        onViewerReady: (document, _) {
          if (!mounted) return;
          setState(() {
            _pages = document.pages.length;
            if (_page > _pages) _page = _pages < 1 ? 1 : _pages;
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
        errorBannerBuilder: (context, error, stackTrace, documentRef) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Impossible d\'afficher ce PDF.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // Barre d'outils et barre de sélection
  // ------------------------------------------------------------------
  Widget _boutil(
    IconData icone,
    String tooltip,
    VoidCallback? onTap, {
    Color? couleur,
    Color? fond,
  }) =>
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color:
              fond ??
              (estBureau(context)
                  ? MnemoColors.surface
                  : MnemoColors.surfaceContainer),
          borderRadius: BorderRadius.circular(12),
          border: estBureau(context)
              ? Border.all(color: MnemoColors.border)
              : null,
        ),
        child: IconButton(
          padding: EdgeInsets.zero,
          iconSize: 20,
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icone, color: couleur ?? MnemoColors.text),
        ),
      );

  Widget _barreOutils() {
    final occupe = widget.controller.sauvegardeEnCours;
    final marqueEnAttente = widget.controller.marqueEnAttente;
    final enAttente = _modifs || marqueEnAttente;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: estBureau(context)
            ? MnemoColors.background
            : MnemoColors.surfaceContainer,
        border: estBureau(context)
            ? Border(bottom: BorderSide(color: MnemoColors.border))
            : null,
      ),
      child: Row(
        children: [
          _boutil(
            Icons.highlight_rounded,
            'Couleur de surlignage',
            occupe ? null : () => _choisirCouleur('highlight'),
            couleur: couleurDepuisHex(_couleurSurbrillance),
          ),
          const SizedBox(width: 6),
          _boutil(
            Icons.format_underlined_rounded,
            'Couleur de soulignage',
            occupe ? null : () => _choisirCouleur('underline'),
            couleur: couleurDepuisHex(_couleurSoulignement),
          ),
          const SizedBox(width: 6),
          _boutil(
            Icons.undo_rounded,
            'Annuler',
            _undo.isEmpty || occupe ? null : _annuler,
          ),
          const SizedBox(width: 6),
          _boutil(
            Icons.redo_rounded,
            'Rétablir',
            _redo.isEmpty || occupe ? null : _refaire,
          ),
          const Spacer(),
          _boutil(
            Icons.save_rounded,
            marqueEnAttente
                ? 'Enregistrer les modifications'
                : 'Enregistrer les annotations',
            occupe ? null : () => widget.controller.enregistrer(),
            couleur: enAttente ? MnemoColors.sandIcon : null,
            fond: enAttente
                ? MnemoColors.sand.withValues(alpha: 0.22)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _barreSelection() => Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: estBureau(context) ? 560 : double.infinity,
          ),
          child: Container(
        margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: estBureau(context)
              ? MnemoColors.surface
              : MnemoColors.surfaceContainer,
          borderRadius: BorderRadius.circular(estBureau(context) ? 16 : 20),
          border: estBureau(context)
              ? Border.all(color: MnemoColors.border)
              : null,
          boxShadow: estBureau(context)
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _texteSelection.length > 110
                        ? '${_texteSelection.substring(0, 110)}…'
                        : _texteSelection,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: MnemoColors.textMuted,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _effacerSelection,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Fermer la sélection',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Row(
              children: [
                _actionSelection(
                  Icons.highlight_rounded,
                  'Surligner',
                  () => _appliquerAnnotation('highlight'),
                ),
                _actionSelection(
                  Icons.format_underlined_rounded,
                  'Souligner',
                  () => _appliquerAnnotation('underline'),
                ),
                _actionSelection(
                  Icons.content_copy_rounded,
                  'Copier',
                  _copierSelection,
                ),
                _actionSelection(
                  Icons.auto_awesome_outlined,
                  'Flashcard IA',
                  _flashcardSelection,
                ),
              ],
            ),
          ],
        ),
          ),
        ),
      );

  Widget _actionSelection(IconData icone, String texte, VoidCallback onTap) =>
      Expanded(
        child: TextButton(
          onPressed: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 20, color: MnemoColors.primary),
              Text(
                texte,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: MnemoColors.primary,
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final continuous = _layout == PdfLayout.continuous;
    final outils = widget.controller.outilsVisibles;
    return Column(
      children: [
        if (outils) _barreOutils(),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: _vuePdf(dark: dark, continuous: continuous),
              ),
              if (_error != null)
                Positioned.fill(
                  child: ColoredBox(
                    color: estBureau(context)
                        ? MnemoColors.background
                        : MnemoColors.surfaceLow,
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
                  color: estBureau(context)
                      ? MnemoColors.surface
                      : MnemoColors.secondaryContainer,
                  elevation: estBureau(context) ? 1 : 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: estBureau(context)
                        ? BorderSide(color: MnemoColors.border)
                        : BorderSide.none,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: estBureau(context)
                          ? MnemoColors.surface.withValues(alpha: 0.92)
                          : MnemoColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(20),
                      border: estBureau(context)
                          ? Border.all(color: MnemoColors.border)
                          : null,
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
          ),
        ),
        if (_texteSelection.isNotEmpty) _barreSelection(),
      ],
    );
  }
}
