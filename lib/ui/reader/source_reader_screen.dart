import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/source.dart';
import '../../models/study_set.dart';
import '../../services/chunked_generation.dart';
import '../../services/document_parser.dart';
import '../../services/generation_parser.dart';
import '../../services/minuteur_etude.dart';
import '../../services/source_file_store.dart';
import '../../state/app_state.dart';
import '../lecture_prompt.dart';
import '../preview_screen.dart';
import '../widgets/common.dart';
import 'office_reader.dart';
import 'pdf_reader.dart';
import 'pdf_reader_controller.dart';

class SourceReaderScreen extends StatefulWidget {
  const SourceReaderScreen({super.key, required this.sourceId});

  final String sourceId;

  @override
  State<SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends State<SourceReaderScreen> {
  Future<ParsedDocument>? _document;
  bool _fromFile = false;
  bool _minuteurDemarre = false;
  MinuteurEtude? _minuteur;

  final PdfReaderController _pdf = PdfReaderController();
  bool _fermetureAutorisee = false;
  bool _dialogueSortieOuvert = false;
  bool _generationEnCours = false;

  /// Intention de marquage « lu » non encore enregistrée (null = aucune).
  /// Elle est enregistrée avec le document (bouton Enregistrer ou sortie).
  bool? _marqueLocale;

  @override
  void initState() {
    super.initState();
    _pdf.addListener(_rafraichir);
    _pdf.attacherApresEnregistrement(_apresEnregistrement);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_minuteurDemarre) return;
    _minuteurDemarre = true;
    final app = context.read<AppState>();
    _minuteur = MinuteurEtude(app, widget.sourceId, onSeuil: _surSeuil)
      ..demarrer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) verifierPropositionLecture(context, widget.sourceId);
    });
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pdf.removeListener(_rafraichir);
    _pdf.attacherApresEnregistrement(null);
    _pdf.dispose();
    final minuteur = _minuteur;
    _minuteur = null;
    if (minuteur != null) unawaited(minuteur.arreter());
    super.dispose();
  }

  void _surSeuil() {
    if (!mounted) return;
    unawaited(_proposerSuite());
  }

  bool _luPersiste(AppState app) =>
      (app.readingFor(widget.sourceId)?.fraction ?? 0) >= 0.99;

  bool _marqueModifiee(AppState app) {
    final locale = _marqueLocale;
    return locale != null && locale != _luPersiste(app);
  }

  void _definirMarque(bool? valeur) {
    if (!mounted) return;
    setState(() => _marqueLocale = valeur);
    _pdf.signalerMarqueEnAttente(valeur == true);
  }

  /// Bascule le marquage « lu » (non enregistré) : un second appui retire la
  /// marque. Un marquage déjà enregistré ne se retire plus.
  void _basculerMarque() {
    final app = context.read<AppState>();
    if (_luPersiste(app)) {
      showToast(context, 'Ce cours est déjà marqué comme lu.');
      return;
    }
    final cible = !(_marqueLocale ?? false);
    _definirMarque(cible ? true : null);
    if (!cible) {
      showToast(context, 'Marque « lu » retirée.');
      return;
    }
    showToast(context, 'Marqué comme lu : enregistre pour confirmer.');
    final lecture = app.readingFor(widget.sourceId);
    if (lecture == null || !lecture.prompted) {
      unawaited(_proposerSuite());
    }
  }

  /// Appelé par le lecteur PDF après une sauvegarde réussie : le marquage
  /// « lu » en attente fait partie de l'état du document enregistré.
  Future<void> _apresEnregistrement(bool annotationsEnregistrees) =>
      _enregistrerMarque(avecAnnotations: annotationsEnregistrees);

  Future<void> _enregistrerMarque({required bool avecAnnotations}) async {
    final marque = _marqueLocale;
    if (marque == null || !mounted) return;
    final app = context.read<AppState>();
    _definirMarque(null);
    if (marque) {
      await app.marquerCoursLu(widget.sourceId);
    }
    if (!mounted) return;
    if (avecAnnotations) {
      showToast(context, 'Modifications enregistrées.');
    } else if (marque) {
      showToast(context, 'Cours marqué comme lu.');
    }
  }

  Future<void> _proposerSuite() async {
    if (!mounted) return;
    await proposerSuiteApresLecture(context, widget.sourceId);
  }

  Future<void> _demanderSortie() async {
    if (_dialogueSortieOuvert) return;
    _dialogueSortieOuvert = true;
    try {
      final app = context.read<AppState>();
      final modifsPdf = _pdf.modifsNonEnregistrees;
      final marque = _marqueModifiee(app);
      final message = modifsPdf && marque
          ? 'Ce document contient des surlignages ou des soulignements et un '
              'marquage « lu » qui n\'ont pas encore été enregistrés.'
          : marque
              ? 'Le marquage « lu » de ce cours n\'a pas encore été enregistré.'
              : 'Ce document contient des surlignages ou des soulignements qui '
                  'n\'ont pas encore été enregistrés.';
      final choix = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Enregistrer les modifications ?'),
          content: Text(message, style: const TextStyle(height: 1.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'rester'),
              child: const Text('Rester'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'ignorer'),
              child: const Text('Ne pas enregistrer'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'enregistrer'),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      );
      if (!mounted || choix == null || choix == 'rester') return;
      if (choix == 'enregistrer') {
        final ok = await _pdf.enregistrer();
        if (!mounted || !ok) return;
      } else {
        _definirMarque(null);
      }
      await _quitter();
    } finally {
      _dialogueSortieOuvert = false;
    }
  }

  Future<void> _quitter() async {
    setState(() => _fermetureAutorisee = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  /// Envoie le passage sélectionné au serveur pour générer des flashcards.
  Future<void> _flashcardsDepuisSelection(
    SourceDoc source,
    String extrait,
  ) async {
    if (_generationEnCours) return;
    final texte = extrait.trim();
    if (texte.length < 30) {
      showToast(
        context,
        'Sélectionne un passage un peu plus long (30 caractères minimum).',
      );
      return;
    }
    if (texte.length > ChunkedGeneration.maxCaracteres) {
      showToast(
        context,
        "Passage trop long : 500 000 caractères maximum par génération. Sélectionne un passage plus court.",
      );
      return;
    }
    final app = context.read<AppState>();
    final api = app.api;
    if (api == null) {
      showToast(context, 'Session expirée. Saisis à nouveau ton code d\'accès.');
      await app.lock();
      return;
    }
    final nombre = (texte.length / 300).ceil().clamp(3, 10);
    setState(() => _generationEnCours = true);
    try {
      final result = ChunkedGeneration.necessaire(texte)
          ? await ChunkedGeneration.lancer(
              api: api,
              kind: StudyKind.flashcards,
              title: source.title,
              sourceText: texte,
              difficulty: 'moyen',
              count: nombre,
              quizTypes: const ['unique', 'multiple', 'vrai_faux'],
            )
          : await api.generate(
              kind: StudyKind.flashcards,
              title: source.title,
              sourceText: texte,
              difficulty: 'moyen',
              count: nombre,
            );
      app.noteQuota(result.quota);
      final sujet =
          source.subject.trim().isEmpty ? 'Général' : source.subject.trim();
      final set = GenerationParser.parse(
        result: result,
        subject: sujet,
        difficulty: 'moyen',
        sourceId: source.id,
        fallbackTitle: source.title,
      );
      if (!mounted) return;
      setState(() => _generationEnCours = false);
      final note = result.redactions > 0
          ? '${result.redactions} information${result.redactions > 1 ? "s" : ""} personnelle'
              '${result.redactions > 1 ? "s ont" : " a"} été retirée'
              '${result.redactions > 1 ? "s" : ""} avant l\'analyse.'
          : null;
      await _enregistrerFlashcards(app, source, set, note);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _generationEnCours = false);
      if (error.isAuthError) {
        Navigator.maybeOf(context, rootNavigator: true)
            ?.popUntil((route) => route.isFirst);
        await app.lock();
        return;
      }
      await _afficherErreurFlashcards(error.message);
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() => _generationEnCours = false);
      await _afficherErreurFlashcards(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _generationEnCours = false);
      await _afficherErreurFlashcards(
        'La génération a échoué. Réessaie dans un instant.',
      );
    }
  }

  /// Après une génération depuis une sélection : propose d'ajouter les cartes
  /// à un paquet existant du cours ou de créer un nouveau paquet.
  Future<void> _enregistrerFlashcards(
    AppState app,
    SourceDoc source,
    StudySet set,
    String? note,
  ) async {
    final paquets = app
        .setsForSource(source.id)
        .where((item) => item.kind == StudyKind.flashcards)
        .toList();
    if (paquets.isEmpty) {
      await _ouvrirApercu(set, note);
      return;
    }
    if (!mounted) return;
    final nombre = set.cards.length;
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final bureau = estBureau(ctx);
        return AlertDialog(
        title: const Text('Paquet de flashcards existant'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ce cours a déjà ${paquets.length == 1 ? "un paquet" : "${paquets.length} paquets"} de flashcards. '
                '$nombre nouvelle${nombre > 1 ? "s" : ""} carte${nombre > 1 ? "s" : ""} '
                'générée${nombre > 1 ? "s" : ""} : ajoute-les à un paquet existant '
                'ou crée un nouveau paquet.',
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 14),
              for (final paquet in paquets) ...[
                OutlinedButton(
                  onPressed: paquet.cards.length >= maxCartesParPaquet
                      ? null
                      : () => Navigator.pop(ctx, paquet.id),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    minimumSize: Size(bureau ? 0 : double.infinity, bureau ? 36 : 48),
                  ),
                  child: Text(
                    '${paquet.title} · ${paquet.cards.length} / $maxCartesParPaquet cartes'
                    '${paquet.cards.length >= maxCartesParPaquet ? " (plein)" : ""}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'nouveau'),
            child: const Text('Créer un nouveau paquet'),
          ),
        ],
      );
      },
    );
    if (!mounted || choix == null) return;
    if (choix == 'nouveau') {
      await _ouvrirApercu(set, note);
      return;
    }
    StudySet? cible;
    for (final paquet in paquets) {
      if (paquet.id == choix) cible = paquet;
    }
    if (cible == null) return;
    final ajoutees = await app.ajouterCartesAuPaquet(cible.id, set.cards);
    if (!mounted) return;
    final restantes = set.cards.length - ajoutees;
    final accord = ajoutees > 1 ? "s" : "";
    if (ajoutees == 0) {
      showToast(
        context,
        "Ce paquet est plein ($maxCartesParPaquet cartes maximum). Crée un nouveau paquet.",
      );
    } else if (restantes > 0) {
      showToast(
        context,
        "$ajoutees carte$accord ajoutée$accord à « ${cible.title} » · "
        'paquet plein ($maxCartesParPaquet maximum), '
        "$restantes non ajoutée${restantes > 1 ? "s" : ""}.",
      );
    } else {
      showToast(
        context,
        "$ajoutees carte$accord ajoutée$accord à « ${cible.title} ».",
      );
    }
  }

  Future<void> _ouvrirApercu(StudySet set, String? note) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PreviewScreen(set: set, note: note)),
    );
  }

  Future<void> _afficherErreurFlashcards(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Flashcards non générées'),
        content: Text(message, style: const TextStyle(height: 1.5)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final source = app.sourceById(widget.sourceId);
    if (source == null) {
      return const Scaffold(
        body: Center(child: Text('Ce cours n\'existe plus.')),
      );
    }
    final hasFile = sourceFileExists(source.filePath);
    if (source.origin == 'pdf' && hasFile) {
      return _scaffold(
        source,
        LocalPdfView(
          path: source.filePath!,
          controller: _pdf,
          onFlashcard: (texte) => _flashcardsDepuisSelection(source, texte),
        ),
      );
    }
    if (officeReaderSupported &&
        hasFile &&
        (source.origin == 'docx' || source.origin == 'pptx')) {
      return _scaffold(
        source,
        _OfficeFileView(
          source: source,
          onFlashcard: (texte) => _flashcardsDepuisSelection(source, texte),
        ),
      );
    }
    _document ??= _load(source, hasFile);
    return _scaffold(
      source,
      FutureBuilder<ParsedDocument>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final document = snapshot.data ?? parsePlainText(source.text);
          final notice = _fromFile
              ? null
              : 'Le fichier d\'origine n\'est plus disponible : voici le texte extrait du cours.';
          if (document.isPresentation) {
            return _SlideDeckView(slides: document.slides!, notice: notice);
          }
          return _TextDocumentView(document: document, notice: notice);
        },
      ),
    );
  }

  Widget _scaffold(SourceDoc source, Widget body) {
    final app = context.watch<AppState>();
    final luPersiste = _luPersiste(app);
    final lu = _marqueLocale ?? luPersiste;
    final marqueModifiee = _marqueModifiee(app);
    final lecteurPdf =
        source.origin == 'pdf' && sourceFileExists(source.filePath);
    final modifsPdf = lecteurPdf && _pdf.modifsNonEnregistrees;
    final modifs = modifsPdf || marqueModifiee;
    return PopScope(
      canPop: (!modifs || _fermetureAutorisee) && !_generationEnCours,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _fermetureAutorisee) return;
        if (_generationEnCours) {
          showToast(context, 'Génération en cours : patiente un instant.');
          return;
        }
        if (modifs) unawaited(_demanderSortie());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(source.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (source.fileName != null)
                Text(
                  source.fileName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: MnemoColors.textMuted,
                  ),
                ),
            ],
          ),
          actions: [
            if (lecteurPdf)
              IconButton(
                onPressed: _pdf.basculerOutils,
                tooltip: _pdf.outilsVisibles
                    ? 'Masquer la barre d\'outils'
                    : 'Afficher la barre d\'outils',
                icon: Badge(
                  isLabelVisible: modifs && !_pdf.outilsVisibles,
                  backgroundColor: MnemoColors.sand,
                  smallSize: 8,
                  child: Icon(
                    _pdf.outilsVisibles
                        ? Icons.brush_rounded
                        : Icons.brush_outlined,
                    color: _pdf.outilsVisibles
                        ? MnemoColors.primary
                        : MnemoColors.textMuted,
                  ),
                ),
              ),
            if (!lecteurPdf && marqueModifiee)
              IconButton(
                onPressed: _generationEnCours ? null : () => _pdf.enregistrer(),
                tooltip: "Enregistrer les modifications",
                icon: Icon(
                  Icons.save_rounded,
                  color: _generationEnCours
                      ? MnemoColors.textMuted.withValues(alpha: 0.4)
                      : MnemoColors.sandIcon,
                ),
              ),
            IconButton(
              onPressed: _generationEnCours ? null : _basculerMarque,
              tooltip: luPersiste
                  ? "Cours déjà marqué comme lu"
                  : lu
                      ? "Retirer la marque « lu »"
                      : "Marquer comme lu",
              icon: Icon(
                lu
                    ? Icons.check_circle_rounded
                    : Icons.check_circle_outline_rounded,
                color: _generationEnCours
                    ? MnemoColors.textMuted.withValues(alpha: 0.4)
                    : lu
                        ? (luPersiste
                            ? MnemoColors.success
                            : MnemoColors.sandIcon)
                        : MnemoColors.textMuted,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: body),
              if (_generationEnCours)
                Positioned.fill(
                  child: AbsorbPointer(
                    child: ColoredBox(
                      color: MnemoColors.background.withValues(alpha: 0.9),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 30,
                              height: 30,
                              child: CircularProgressIndicator(strokeWidth: 2.6),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Création des flashcards…',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Le passage sélectionné est envoyé à l\'IA.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<ParsedDocument> _load(SourceDoc source, bool hasFile) async {
    if (hasFile) {
      final bytes = await readSourceFile(source.filePath);
      if (bytes != null) {
        try {
          final parsed = parseOfficeDocument(source.origin, bytes);
          _fromFile = true;
          return parsed;
        } catch (_) {
          // On retombe sur le texte extrait à l'import.
        }
      }
    }
    return parsePlainText(source.text);
  }
}

class _OfficeFileView extends StatefulWidget {
  const _OfficeFileView({
    required this.source,
    required this.onFlashcard,
  });

  final SourceDoc source;
  final void Function(String texte) onFlashcard;

  @override
  State<_OfficeFileView> createState() => _OfficeFileViewState();
}

class _OfficeFileViewState extends State<_OfficeFileView> {
  late final Future<Uint8List?> _bytes = readSourceFile(widget.source.filePath);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final bytes = snapshot.data;
        if (bytes == null) return _textFallback(widget.source);
        return OfficeReader(
          asset: widget.source.origin == 'pptx'
              ? 'assets/readers/pptx.html'
              : 'assets/readers/docx.html',
          fileName: widget.source.fileName ?? widget.source.title,
          bytes: bytes,
          dark: Theme.of(context).brightness == Brightness.dark,
          onFlashcard: widget.onFlashcard,
          fallback: _textFallback(widget.source),
        );
      },
    );
  }

  Widget _textFallback(SourceDoc source) {
    if (source.text.trim().isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.description_outlined, size: 34, color: MnemoColors.textMuted),
              const SizedBox(height: 12),
              Text(
                'Le document reste sur ton appareil. Son texte sera extrait à la '
                'première génération de support.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      );
    }
    return _TextDocumentView(
      document: parsePlainText(source.text),
      notice: 'Le lecteur du document n\'est pas disponible : voici le texte extrait du cours.',
    );
  }
}

class _TextDocumentView extends StatefulWidget {
  const _TextDocumentView({required this.document, this.notice});

  final ParsedDocument document;
  final String? notice;

  @override
  State<_TextDocumentView> createState() => _TextDocumentViewState();
}

class _TextDocumentViewState extends State<_TextDocumentView> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final notice = widget.notice;
    final bureau = estBureau(context);
    return colonneBureau(
      context,
      ListView(
      controller: _controller,
      padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, bureau ? 16 : 8, bureau ? 24 : 20, 32),
      children: [
        if (notice != null) _Notice(text: notice),
        for (final block in document.blocks) _BlockView(block: block),
        if (document.images.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            'IMAGES DU DOCUMENT',
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.3,
              fontWeight: FontWeight.w700,
              color: MnemoColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          for (final image in document.images)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ColoredBox(
                  color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
                  child: Image.memory(
                    image,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    cacheWidth: 900,
                  ),
                ),
              ),
            ),
        ],
      ],
      ),
    );
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({required this.block});

  final DocumentBlock block;

  @override
  Widget build(BuildContext context) {
    switch (block.kind) {
      case DocumentBlockKind.heading:
        final size = switch (block.level) {
          1 => 23.0,
          2 => 18.5,
          _ => 15.5,
        };
        return Padding(
          padding: EdgeInsets.only(top: block.level == 1 ? 22 : 16, bottom: 6),
          child: Text(
            block.text,
            style: TextStyle(
              fontSize: size,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: MnemoColors.text,
            ),
          ),
        );
      case DocumentBlockKind.bullet:
        return Padding(
          padding: const EdgeInsets.only(left: 4, top: 3, bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 7, right: 9),
                child: SizedBox(
                  width: 5,
                  height: 5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: MnemoColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SelectableText(
                  block.text,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: MnemoColors.text,
                  ),
                ),
              ),
            ],
          ),
        );
      case DocumentBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(top: 5, bottom: 5),
          child: SelectableText(
            block.text,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.65,
              color: MnemoColors.text,
            ),
          ),
        );
    }
  }
}

class _SlideDeckView extends StatefulWidget {
  const _SlideDeckView({required this.slides, this.notice});

  final List<SlidePage> slides;
  final String? notice;

  @override
  State<_SlideDeckView> createState() => _SlideDeckViewState();
}

class _SlideDeckViewState extends State<_SlideDeckView> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= widget.slides.length) return;
    _controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.notice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: _Notice(text: widget.notice!),
          ),
        Expanded(
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.slides.length,
            onPageChanged: (index) {
              setState(() => _index = index);
            },
            itemBuilder: (context, index) => _SlideCard(
              slide: widget.slides[index],
              number: index + 1,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          decoration: BoxDecoration(
            color: estBureau(context)
                ? MnemoColors.surface
                : MnemoColors.surfaceContainer,
            border: estBureau(context)
                ? Border(top: BorderSide(color: MnemoColors.border))
                : null,
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: _index == 0 ? null : () => _go(-1),
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: 'Diapositive précédente',
              ),
              Expanded(
                child: Text(
                  'Diapositive ${_index + 1} / ${widget.slides.length}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              IconButton(
                onPressed: _index >= widget.slides.length - 1
                    ? null
                    : () => _go(1),
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: 'Diapositive suivante',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SlideCard extends StatelessWidget {
  const _SlideCard({required this.slide, required this.number});

  final SlidePage slide;
  final int number;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    return colonneBureau(
      context,
      ListView(
      padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 10, bureau ? 24 : 20, 20),
      children: [
        Container(
          padding: EdgeInsets.all(bureau ? 16 : 20),
          decoration: BoxDecoration(
            color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
            borderRadius: BorderRadius.circular(bureau ? 12 : 16),
            border: bureau ? Border.all(color: MnemoColors.border) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DIAPOSITIVE $number',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w700,
                  color: MnemoColors.textMuted,
                ),
              ),
              if (slide.title.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  slide.title,
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: MnemoColors.text,
                  ),
                ),
              ],
              if (slide.lines.isNotEmpty) const SizedBox(height: 12),
              for (final line in slide.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: 7, right: 9),
                        child: SizedBox(
                          width: 5,
                          height: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: MnemoColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: SelectableText(
                          line,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: MnemoColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              for (final image in slide.images) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    image,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: 180,
                    cacheWidth: 900,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MnemoColors.sandSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.5,
          color: MnemoColors.sandInk,
        ),
      ),
    );
  }
}
