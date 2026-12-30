import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/reading_progress.dart';
import '../../models/source.dart';
import '../../models/study_set.dart';
import '../../services/document_parser.dart';
import '../../services/source_file_store.dart';
import '../../state/app_state.dart';
import '../create_screen.dart';
import '../sessions/exercise_session.dart';
import '../sessions/session_launcher.dart';
import '../widgets/common.dart';
import 'office_reader.dart';
import 'pdf_reader.dart';

class SourceReaderScreen extends StatefulWidget {
  const SourceReaderScreen({super.key, required this.sourceId});

  final String sourceId;

  @override
  State<SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends State<SourceReaderScreen> {
  Future<ParsedDocument>? _document;
  bool _fromFile = false;
  bool _promptEnCours = false;

  /// Enregistre l'avancement de lecture sans saturer la base : seuls les
  /// paliers utiles (2 %, seuil de 80 %, fin de lecture) sont écrits.
  Future<void> _signaler(double fraction, {int? page}) async {
    if (!mounted) return;
    final app = context.read<AppState>();
    final actuel = app.readingFor(widget.sourceId)?.fraction ?? 0.0;
    final borne = fraction.clamp(0.0, 1.0).toDouble();
    if (borne <= actuel + 0.005) return;
    final franchitSeuil =
        actuel < ReadingProgress.seuil && borne >= ReadingProgress.seuil;
    if (borne - actuel < 0.02 && !franchitSeuil && borne < 1.0) return;
    final aProposer = await app.enregistrerLecture(
      widget.sourceId,
      borne,
      page: page,
    );
    if (aProposer) await _proposerSuite();
  }

  Future<void> _marquerLu() async {
    final app = context.read<AppState>();
    final dejaLu = (app.readingFor(widget.sourceId)?.fraction ?? 0) >= 0.99;
    if (dejaLu) {
      showToast(context, 'Ce cours est déjà marqué comme lu.');
      return;
    }
    final aProposer = await app.marquerCoursLu(widget.sourceId);
    if (!mounted) return;
    if (aProposer) {
      await _proposerSuite();
    } else {
      showToast(context, 'Cours marqué comme lu.');
    }
  }

  /// Proposé une seule fois, au franchissement de 80 % de lecture : QCM ou
  /// exercices déjà générés pour ce cours, sinon génération d'un QCM.
  Future<void> _proposerSuite() async {
    if (_promptEnCours || !mounted) return;
    final app = context.read<AppState>();
    final source = app.sourceById(widget.sourceId);
    if (source == null) return;
    _promptEnCours = true;
    await app.marquerLectureProposee(widget.sourceId);
    if (!mounted) {
      _promptEnCours = false;
      return;
    }
    final sets = app.setsForSource(widget.sourceId);
    final quiz = sets
        .where((set) => set.kind == StudyKind.quiz && set.questions.isNotEmpty)
        .toList();
    final exercices = sets
        .where(
          (set) =>
              set.kind == StudyKind.exercises && set.exercises.isNotEmpty,
        )
        .toList();
    final pourcent = ((app.readingFor(widget.sourceId)?.fraction ?? 0) * 100)
        .round()
        .clamp(80, 100);
    final choix = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cours lu à $pourcent %'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tu as bien avancé sur « ${source.title} ». Comment veux-tu '
              'vérifier que c\'est acquis ?',
              style: const TextStyle(height: 1.5),
            ),
            const SizedBox(height: 16),
            if (quiz.isNotEmpty) ...[
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, 'quiz'),
                icon: const Icon(Icons.quiz_rounded, size: 18),
                label: const Text('Faire un QCM'),
              ),
              const SizedBox(height: 8),
            ],
            if (exercices.isNotEmpty) ...[
              if (quiz.isEmpty)
                FilledButton.icon(
                  onPressed: () => Navigator.pop(dialogContext, 'exercices'),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Faire des exercices'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(dialogContext, 'exercices'),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Faire des exercices'),
                ),
              const SizedBox(height: 8),
            ],
            if (quiz.isEmpty)
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, 'generer'),
                icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('Générer un QCM'),
              )
            else
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(dialogContext, 'generer'),
                icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('Générer un autre QCM'),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Plus tard'),
            ),
          ],
        ),
      ),
    );
    _promptEnCours = false;
    if (choix == null || !mounted) return;
    switch (choix) {
      case 'quiz':
        if (quiz.isNotEmpty) await openQuizSession(context, quiz.first);
        break;
      case 'exercices':
        if (exercices.isNotEmpty) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ExerciseSessionScreen(setId: exercices.first.id),
            ),
          );
        }
        break;
      case 'generer':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CreateScreen(
              initialSource: source,
              initialKind: StudyKind.quiz,
            ),
          ),
        );
        break;
    }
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
          onProgress: (page, pages) {
            if (pages <= 0) return;
            _signaler(page / pages, page: page);
          },
        ),
      );
    }
    if (officeReaderSupported && hasFile && (source.origin == 'docx' || source.origin == 'pptx')) {
      return _scaffold(source, _OfficeFileView(source: source));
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
            return _SlideDeckView(
              slides: document.slides!,
              notice: notice,
              onProgress: (index, total) {
                if (total <= 0) return;
                _signaler((index + 1) / total);
              },
            );
          }
          return _TextDocumentView(
            document: document,
            notice: notice,
            onProgress: (fraction) => _signaler(fraction),
          );
        },
      ),
    );
  }

  Widget _scaffold(SourceDoc source, Widget body) {
    final app = context.watch<AppState>();
    final lu = (app.readingFor(source.id)?.fraction ?? 0) >= 0.99;
    return Scaffold(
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
          IconButton(
            onPressed: _marquerLu,
            tooltip: lu ? 'Cours lu' : 'Marquer comme lu',
            icon: Icon(
              lu ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
              color: lu ? MnemoColors.success : MnemoColors.textMuted,
            ),
          ),
        ],
      ),
      body: SafeArea(child: body),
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
  const _OfficeFileView({required this.source});

  final SourceDoc source;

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
  const _TextDocumentView({required this.document, this.notice, this.onProgress});

  final ParsedDocument document;
  final String? notice;
  final ValueChanged<double>? onProgress;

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

  bool _onScroll(ScrollNotification notification) {
    final callbacks = widget.onProgress;
    if (callbacks == null) return false;
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (metrics.maxScrollExtent <= 0) {
      callbacks(1);
      return false;
    }
    callbacks(
      (metrics.pixels / metrics.maxScrollExtent).clamp(0.0, 1.0),
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final notice = widget.notice;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView(
        controller: _controller,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
                    color: MnemoColors.surface,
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
  const _SlideDeckView({required this.slides, this.notice, this.onProgress});

  final List<SlidePage> slides;
  final String? notice;
  final void Function(int index, int total)? onProgress;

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
              widget.onProgress?.call(index, widget.slides.length);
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
            color: MnemoColors.surface,
            border: Border(top: BorderSide(color: MnemoColors.border)),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: MnemoColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: MnemoColors.border),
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
