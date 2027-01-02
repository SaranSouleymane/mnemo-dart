import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import '../services/chunked_generation.dart';
import '../services/generation_parser.dart';
import '../services/local_extraction.dart';
import '../services/source_file_store.dart';
import '../services/source_scope.dart';
import '../state/app_state.dart';
import 'format.dart';
import 'preview_screen.dart';
import 'source_scope_sheet.dart';
import 'widgets/common.dart';

class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key, this.initialSource, this.initialKind});

  final SourceDoc? initialSource;
  final StudyKind? initialKind;

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  final TextEditingController _subject = TextEditingController(text: 'Général');
  final TextEditingController _topic = TextEditingController();
  StudyKind _kind = StudyKind.flashcards;
  String _difficulty = 'moyen';
  int _count = 10;
  final Set<String> _quizTypes = {'unique', 'multiple', 'vrai_faux'};
  bool _fromCourse = true;
  String? _sourceId;
  bool _initialized = false;
  bool _generating = false;
  bool _preparing = false;
  String? _progress;
  String? _error;
  List<SourcePart>? _parts;
  String? _partsSourceId;
  String? _loadingPartsFor;
  Set<int>? _selection;

  @override
  void initState() {
    super.initState();
    if (widget.initialKind != null) _kind = widget.initialKind!;
    final source = widget.initialSource;
    if (source != null) {
      _sourceId = source.id;
      _subject.text = source.subject;
      _fromCourse = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final app = context.read<AppState>();
    if (widget.initialSource == null) {
      if (app.sources.isEmpty) {
        _fromCourse = false;
      } else {
        _sourceId ??= app.sources.first.id;
        if (_subject.text == 'Général') _subject.text = app.sources.first.subject;
      }
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _topic.dispose();
    super.dispose();
  }

  SourceDoc? _selectedSource(AppState app) {
    if (_sourceId == null) return null;
    for (final source in app.sources) {
      if (source.id == _sourceId) return source;
    }
    return null;
  }

  List<SourcePart>? _partsFor(SourceDoc? source) =>
      source != null && _partsSourceId == source.id ? _parts : null;

  Future<void> _loadParts(AppState app, SourceDoc source) async {
    if (_loadingPartsFor == source.id) return;
    setState(() {
      _loadingPartsFor = source.id;
      _parts = null;
      _partsSourceId = null;
    });
    try {
      var current = source;
      var parts = await app.loadParts(current.id);
      if (extractionLocaleSupported &&
          SourceScope.needsRebuild(current, parts) &&
          sourceFileExists(current.filePath)) {
        try {
          final prepared = await app.prepareSource(current);
          current = prepared.source;
          parts = await app.loadParts(current.id);
        } on ApiException catch (error) {
          if (error.isAuthError) {
            if (!mounted) return;
            Navigator.maybeOf(context, rootNavigator: true)?.popUntil((route) => route.isFirst);
            await app.lock();
            return;
          }
        } catch (_) {
          // Fichier d'origine illisible : on garde le cache existant.
        }
      }
      if (!mounted || _sourceId != current.id) return;
      setState(() {
        _loadingPartsFor = null;
        _partsSourceId = current.id;
        _parts = parts;
        _selection = _selectionOf(current);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingPartsFor = null);
    }
  }

  static Set<int>? _selectionOf(SourceDoc source) =>
      source.selectedParts.isEmpty ? null : source.selectedParts.toSet();

  Future<void> _prepare(AppState app, SourceDoc source) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _preparing = true;
      _error = null;
      _progress = null;
    });
    try {
      final prepared = await app.prepareSource(source);
      final parts = await app.loadParts(prepared.source.id);
      if (!mounted) return;
      setState(() {
        _partsSourceId = prepared.source.id;
        _parts = parts;
        _selection = null;
      });
      if (prepared.truncated) {
        showToast(
          context,
          "Cours très long : le texte extrait par le serveur s'arrête à 500 000 caractères.",
        );
      }
      if (SourceScope.isLarge(parts.length) || SourceScope.isVolumineux(parts)) {
        await _openScope(app, prepared.source, parts);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.isAuthError) {
        Navigator.maybeOf(context, rootNavigator: true)?.popUntil((route) => route.isFirst);
        await app.lock();
        return;
      }
      setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'La préparation du cours a échoué. Réessaie dans un instant.');
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _openScope(
    AppState app,
    SourceDoc source,
    List<SourcePart> parts,
  ) async {
    final choice = await showSourceScopeSheet(
      context,
      source: source,
      parts: parts,
      selection: _selection ?? _selectionOf(source),
    );
    if (choice == null || !mounted) return;
    setState(() => _selection = choice.selection);
    await app.saveSourceSelection(source, choice.selection?.toList() ?? const []);
  }

  Widget _boutonGenerer(
    AppState app,
    SourceDoc? source,
    bool needsPreparation,
    bool busy,
  ) {
    return FilledButton.icon(
      onPressed: busy
          ? null
          : needsPreparation
              ? () => _prepare(app, source!)
              : () => _generate(app, source),
      icon: busy
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: MnemoColors.onPrimary,
              ),
            )
          : Icon(
              needsPreparation ? Icons.download_outlined : Icons.auto_awesome_outlined,
              size: 19,
            ),
      label: Text(
        _preparing
            ? 'Extraction en cours…'
            : _generating
                ? 'Génération en cours…'
                : needsPreparation
                    ? 'Préparer le cours'
                    : 'Générer le support',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final source = _selectedSource(app);
    final canPop = Navigator.of(context).canPop();
    final parts = _partsFor(source);
    final needsPreparation = _fromCourse && source != null && source.needsPreparation;
    if (source != null &&
        !source.needsPreparation &&
        _partsSourceId != source.id &&
        _loadingPartsFor != source.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadParts(app, source);
      });
    }
    final busy = _generating || _preparing;
    final bureau = estBureau(context);
    final entete = <Widget>[
      if (!canPop) ...[
        Text(
          'Créer',
          style: bureau
              ? Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 28)
              : Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 3),
        Text(
          'Transforme un cours ou une idée en support de révision',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
        ),
        SizedBox(height: bureau ? 16 : 20),
      ],
    ];
    final sourcePart = _partieSource(app, source, needsPreparation, parts);
    final formatPart = _partieFormat(app, source, needsPreparation, busy);

    return Scaffold(
      appBar: canPop
          ? AppBar(title: const Text('Créer un support'))
          : null,
      bottomNavigationBar: bureau
          ? _barreAction(app, source, needsPreparation, busy)
          : null,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            if (bureau)
              colonneBureau(
                context,
                ListView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  children: [
                    ...entete,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: _Panneau(
                            icon: Icons.menu_book_outlined,
                            titre: 'Source',
                            sousTitre: 'Le cours ou le sujet qui sert de base',
                            children: sourcePart,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 6,
                          child: _Panneau(
                            icon: Icons.auto_awesome_outlined,
                            titre: 'Support',
                            sousTitre: 'Ce que tu veux obtenir',
                            children: formatPart,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              colonneBureau(
                context,
                ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    ...entete,
                    ...sourcePart,
                    const SizedBox(height: 26),
                    ...formatPart,
                  ],
                ),
              ),
            if (busy)
              Positioned.fill(
                child: ColoredBox(
                  color: MnemoColors.background.withValues(alpha: 0.75),
                  child: Center(
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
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
                            _preparing ? 'Extraction du cours' : 'Ton support prend forme',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _preparing
                                ? 'Le texte est enregistré page par page sur ton appareil.'
                                : _progress ?? 'Encore quelques secondes…',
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
    );
  }

  List<Widget> _partieSource(
    AppState app,
    SourceDoc? source,
    bool needsPreparation,
    List<SourcePart>? parts,
  ) {
    return [
      if (app.sources.isNotEmpty) ...[
        _ModeSelector(
          fromCourse: _fromCourse,
          onChanged: (value) => setState(() {
            _fromCourse = value;
            if (value && _sourceId == null && app.sources.isNotEmpty) {
              _sourceId = app.sources.first.id;
            }
          }),
        ),
        const SizedBox(height: 16),
      ],
      if (_fromCourse && app.sources.isNotEmpty) ...[
        DropdownButtonFormField<String>(
          initialValue: _sourceId ?? app.sources.first.id,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Cours source',
            prefixIcon: Icon(Icons.menu_book_outlined, size: 20),
          ),
          items: [
            for (final item in app.sources)
              DropdownMenuItem(
                value: item.id,
                child: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() {
            _sourceId = value;
            final selected = _selectedSource(app);
            if (selected != null) _subject.text = selected.subject;
          }),
        ),
        if (source != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Pill(label: source.subject, background: MnemoColors.primarySoft, foreground: MnemoColors.primary),
              const SizedBox(width: 8),
              Text(charsLabel(source.characters), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          if (needsPreparation) ...[
            const SizedBox(height: 12),
            const _PreparationNote(),
          ] else if (_loadingPartsFor == source.id) ...[
            const SizedBox(height: 12),
            const _ScopeLoading(),
          ] else if (parts != null && parts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ScopeCard(
              source: source,
              parts: parts,
              selection: _selection,
              onChoose: () => _openScope(app, source, parts),
            ),
          ],
        ],
      ] else ...[
        TextField(
          controller: _topic,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Sujet à étudier',
            hintText: 'Ex. : Physiologie rénale — clairance de la créatinine',
            prefixIcon: Icon(Icons.lightbulb_outline_rounded, size: 20),
            alignLabelWithHint: true,
          ),
        ),
      ],
      const SizedBox(height: 14),
      TextField(
        controller: _subject,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Matière',
          hintText: 'Ex. : Néphrologie',
          prefixIcon: Icon(Icons.local_hospital_outlined, size: 20),
        ),
      ),
    ];
  }

  List<Widget> _partieFormat(
    AppState app,
    SourceDoc? source,
    bool needsPreparation,
    bool busy,
  ) {
    final bureau = estBureau(context);
    void choisir(StudyKind kind) {
      setState(() {
        _kind = kind;
        if (kind == StudyKind.flashcards && _count < 6) _count = 10;
      });
    }

    Widget titre(String texte, String? sousTitre) => bureau
        ? Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texte,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (sousTitre != null)
                  Text(
                    sousTitre,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
              ],
            ),
          )
        : SectionHeader(title: texte, subtitle: sousTitre);

    return [
      titre('Format', 'Choisis ce que tu veux obtenir'),
      if (bureau)
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final largeur = (constraints.maxWidth - gap * 2) / 3;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final kind in StudyKind.values)
                  SizedBox(
                    width: largeur,
                    height: 124,
                    child: _KindCard(
                      kind: kind,
                      selected: _kind == kind,
                      width: largeur,
                      onTap: () => choisir(kind),
                    ),
                  ),
              ],
            );
          },
        )
      else
        SizedBox(
          height: 124,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: StudyKind.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final kind = StudyKind.values[index];
              return _KindCard(
                kind: kind,
                selected: _kind == kind,
                onTap: () => choisir(kind),
              );
            },
          ),
        ),
      SizedBox(height: bureau ? 16 : 24),
      titre('Niveau', 'La difficulté des questions et du vocabulaire'),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'facile', label: Text('Facile')),
          ButtonSegment(value: 'moyen', label: Text('Moyen')),
          ButtonSegment(value: 'difficile', label: Text('Difficile')),
        ],
        selected: {_difficulty},
        onSelectionChanged: (value) => setState(() => _difficulty = value.first),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          backgroundColor: MnemoColors.surface,
          selectedBackgroundColor: MnemoColors.primarySoft,
          selectedForegroundColor: MnemoColors.primary,
          side: BorderSide(color: MnemoColors.border),
        ),
      ),
      if (_kind == StudyKind.flashcards || _kind == StudyKind.quiz || _kind == StudyKind.exercises) ...[
        SizedBox(height: bureau ? 14 : 24),
        titre(
          'Quantité',
          _kind == StudyKind.flashcards
              ? '$_count flashcards'
              : _kind == StudyKind.quiz
                  ? '$_count questions'
                  : '$_count exercices',
        ),
        Slider(
          value: _count.toDouble(),
          min: 5,
          max: 30,
          divisions: 25,
          label: '$_count',
          onChanged: (value) => setState(() => _count = value.round()),
        ),
      ],
      if (_kind == StudyKind.quiz) ...[
        SizedBox(height: bureau ? 12 : 20),
        titre('Types de questions', null),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _QuizTypeChip(
              label: 'Choix unique',
              value: 'unique',
              selected: _quizTypes.contains('unique'),
              onChanged: _toggleQuizType,
            ),
            _QuizTypeChip(
              label: 'Choix multiple',
              value: 'multiple',
              selected: _quizTypes.contains('multiple'),
              onChanged: _toggleQuizType,
            ),
            _QuizTypeChip(
              label: 'Vrai / Faux',
              value: 'vrai_faux',
              selected: _quizTypes.contains('vrai_faux'),
              onChanged: _toggleQuizType,
            ),
          ],
        ),
      ],
      if (!bureau) ...[
        if (_error != null) ...[
          const SizedBox(height: 20),
          InlineError(message: _error!),
        ],
        const SizedBox(height: 26),
        SizedBox(
          width: double.infinity,
          child: _boutonGenerer(app, source, needsPreparation, busy),
        ),
        const SizedBox(height: 10),
        Text(
          _texteAide(needsPreparation),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
        if (app.sources.isNotEmpty && !_fromCourse) ...[
          const SizedBox(height: 10),
          Text(
            'Astuce : rattache le sujet à un cours existant pour ancrer les réponses dans ton programme.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
        ],
      ],
    ];
  }

  String _texteAide(bool needsPreparation) {
    if (needsPreparation) {
      return 'Le texte sera extrait sur ton appareil, sans envoyer le fichier. '
          'Ensuite, tout reste sur ton appareil.';
    }
    if (_generating) {
      return _progress != null
          ? 'Cours long : chaque partie est traitée l\'une après l\'autre.'
          : 'L\'IA lit le contenu et rédige ton support. Cela prend souvent 20 à 60 secondes.';
    }
    return 'Les contenus générés sont des supports d\'étude, pas des avis médicaux.';
  }

  Widget _barreAction(
    AppState app,
    SourceDoc? source,
    bool needsPreparation,
    bool busy,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: MnemoColors.surface,
        border: Border(top: BorderSide(color: MnemoColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
              child: Row(
                children: [
                  Expanded(
                    child: _error != null
                        ? Row(
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 16,
                                color: MnemoColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: MnemoColors.danger,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            _texteAide(needsPreparation),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                          ),
                  ),
                  const SizedBox(width: 16),
                  _boutonGenerer(app, source, needsPreparation, busy),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _toggleQuizType(String value) {
    setState(() {
      if (_quizTypes.contains(value)) {
        if (_quizTypes.length > 1) _quizTypes.remove(value);
      } else {
        _quizTypes.add(value);
      }
    });
  }

  Future<void> _generate(AppState app, SourceDoc? source) async {
    FocusScope.of(context).unfocus();
    final api = app.api;
    if (api == null) {
      setState(() => _error = 'Session expirée. Saisis à nouveau ton code d\'accès.');
      await app.lock();
      return;
    }
    final subject = _subject.text.trim().isEmpty ? 'Général' : _subject.text.trim();
    final topic = _topic.text.trim();
    final fromCourse = _fromCourse && source != null;
    String? sourceText;
    String? title;
    final figures = <Map<String, Object?>>[];
    final figuresLocales = <int, FigureRef>{};
    if (fromCourse) {
      if (source.needsPreparation) {
        setState(() => _error = 'Prépare d\'abord le cours : son texte n\'est pas encore extrait.');
        return;
      }
      final parts = _partsFor(source);
      sourceText = parts != null && parts.isNotEmpty
          ? SourceScope.composeText(parts, _selection)
          : source.text;
      if (sourceText.trim().isEmpty) {
        setState(() => _error = 'Aucune partie sélectionnée ne contient du texte.');
        return;
      }
      if (sourceText.length > SourceScope.maxCaracteres) {
        setState(
          () => _error =
              'Ce cours dépasse ${charsLabel(SourceScope.maxCaracteres)} : choisis les parties à '
              'générer, puis génère le reste dans une autre passe.',
        );
        return;
      }
      title = source.title;
      for (final figure in source.figures) {
        if (_selection != null && !_selection!.contains(figure.page)) continue;
        figures.add({'page': figure.page, 'caption': figure.caption});
        figuresLocales[figure.page] = figure;
      }
    } else {
      if (topic.length < 5) {
        setState(() => _error = 'Décris le sujet en quelques mots avant de générer.');
        return;
      }
      if (_kind == StudyKind.quiz && _quizTypes.isEmpty) {
        setState(() => _error = 'Choisis au moins un type de question.');
        return;
      }
    }

    setState(() {
      _generating = true;
      _progress = null;
      _error = null;
    });
    try {
      final result = fromCourse && ChunkedGeneration.necessaire(sourceText!)
          ? await ChunkedGeneration.lancer(
              api: api,
              kind: _kind,
              title: title ?? topic,
              sourceText: sourceText,
              difficulty: _difficulty,
              count: _count,
              quizTypes: _quizTypes.toList(),
              figures: figures,
              surProgres: (fait, total) {
                if (mounted) {
                  setState(() => _progress = 'Partie ${fait < total ? fait + 1 : total} sur $total');
                }
              },
            )
          : await api.generate(
              kind: _kind,
              title: title,
              topic: sourceText == null ? topic : null,
              sourceText: sourceText,
              difficulty: _difficulty,
              count: _count,
              quizTypes: _quizTypes.toList(),
              figures: figures,
            );
      app.noteQuota(result.quota);
      final set = GenerationParser.parse(
        result: result,
        subject: subject,
        difficulty: _difficulty,
        // Un sujet libre ne doit jamais être rattaché au cours sélectionné.
        sourceId: fromCourse ? source.id : null,
        fallbackTitle: sourceText == null ? topic : title,
        figures: figuresLocales,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            set: set,
            note: result.redactions > 0
                ? '${result.redactions} information${result.redactions > 1 ? 's' : ''} personnelle'
                    '${result.redactions > 1 ? 's ont' : ' a'} été retirée'
                    '${result.redactions > 1 ? 's' : ''} avant l\'analyse.'
                : null,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.isAuthError) {
        Navigator.maybeOf(context, rootNavigator: true)?.popUntil((route) => route.isFirst);
        await app.lock();
        return;
      }
      setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'La génération a échoué. Réessaie dans un instant.');
    } finally {
      if (mounted) {
        setState(() {
          _generating = false;
          _progress = null;
        });
      }
    }
  }
}

class _Panneau extends StatelessWidget {
  const _Panneau({
    required this.icon,
    required this.titre,
    required this.sousTitre,
    required this.children,
  });

  final IconData icon;
  final String titre;
  final String sousTitre;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: MnemoColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MnemoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: MnemoColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      sousTitre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.fromCourse, required this.onChanged});

  final bool fromCourse;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    if (!bureau) {
      // Mobile Material 3 : bouton segmenté tonal pleine largeur.
      return SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: true,
              icon: Icon(Icons.menu_book_outlined, size: 18),
              label: Text('Depuis un cours'),
            ),
            ButtonSegment(
              value: false,
              icon: Icon(Icons.lightbulb_outline_rounded, size: 18),
              label: Text('Sujet libre'),
            ),
          ],
          selected: {fromCourse},
          onSelectionChanged: (value) => onChanged(value.first),
          showSelectedIcon: false,
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MnemoColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MnemoColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeButton(
              label: 'Depuis un cours',
              icon: Icons.menu_book_outlined,
              selected: fromCourse,
              onTap: () => onChanged(true),
            ),
          ),
          Expanded(
            child: _ModeButton(
              label: 'Sujet libre',
              icon: Icons.lightbulb_outline_rounded,
              selected: !fromCourse,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final radius = BorderRadius.circular(bureau ? 6 : 12);
    return Material(
      color: selected ? MnemoColors.primarySoft : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: bureau ? 8 : 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: selected ? MnemoColors.primary : MnemoColors.textMuted),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? MnemoColors.primary : MnemoColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.kind,
    required this.selected,
    required this.onTap,
    this.width = 118,
  });

  final StudyKind kind;
  final bool selected;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final rayon = bureau ? 8.0 : 16.0;
    final fond = selected
        ? (bureau ? MnemoColors.primary : MnemoColors.primaryContainer)
        : (bureau ? MnemoColors.surface : MnemoColors.surfaceContainer);
    final encre = selected
        ? (bureau ? MnemoColors.onPrimary : MnemoColors.onPrimaryContainer)
        : MnemoColors.text;
    final encreIcone = selected
        ? encre
        : (bureau ? MnemoColors.primary : MnemoColors.onSecondaryContainer);
    return SizedBox(
      width: width,
      child: Material(
        color: fond,
        borderRadius: BorderRadius.circular(rayon),
        child: InkWell(
          borderRadius: BorderRadius.circular(rayon),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(bureau ? 13 : 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(rayon),
              border: bureau
                  ? Border.all(
                      color: selected ? MnemoColors.primary : MnemoColors.border,
                    )
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  kindIcon(kind),
                  size: bureau ? 20 : 22,
                  color: encreIcone,
                ),
                const Spacer(),
                Text(
                  kindLabel(kind),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: encre,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kindDescription(kind),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.3,
                    color: selected
                        ? encre.withValues(alpha: 0.75)
                        : MnemoColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuizTypeChip extends StatelessWidget {
  const _QuizTypeChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final String value;
  final bool selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onChanged(value),
      showCheckmark: false,
      selectedColor: MnemoColors.primarySoft,
      checkmarkColor: MnemoColors.primary,
    );
  }
}

class _PreparationNote extends StatelessWidget {
  const _PreparationNote();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      color: MnemoColors.primarySoft,
      borderColor: estBureau(context)
          ? MnemoColors.primary.withValues(alpha: 0.25)
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.download_done_rounded, size: 18, color: MnemoColors.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Le fichier est enregistré sur ton appareil. Son texte sera extrait '
              'une seule fois sur ton appareil, sans envoyer le fichier, puis réutilisé '
              'pour toutes les générations.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                fontWeight: FontWeight.w500,
                color: MnemoColors.primaryDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeLoading extends StatelessWidget {
  const _ScopeLoading();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(
            'Préparation des parties du cours…',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ScopeCard extends StatelessWidget {
  const _ScopeCard({
    required this.source,
    required this.parts,
    required this.selection,
    required this.onChoose,
  });

  final SourceDoc source;
  final List<SourcePart> parts;
  final Set<int>? selection;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final kind = source.partsKind.isEmpty ? 'part' : source.partsKind;
    final chars = SourceScope.charCount(parts, selection);
    final trop = SourceScope.isVolumineux(parts);
    final budget = charsLabel(SourceScope.maxCaracteres);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          Icon(Icons.checklist_rounded, size: 18, color: MnemoColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  SourceScope.describe(parts: parts, selection: selection, kind: kind),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: MnemoColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  selection == null && trop
                      ? 'Cours très volumineux : choisis les parties à envoyer ($budget max par génération)'
                      : selection == null
                          ? 'Tout le texte sera envoyé à l\'IA · ${charsLabel(chars)}'
                          : trop
                              ? 'Seules ces parties seront envoyées à l\'IA · ${charsLabel(chars)} sur $budget'
                              : 'Seules ces parties seront envoyées à l\'IA · ${charsLabel(chars)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onChoose, child: const Text('Choisir')),
        ],
      ),
    );
  }
}
