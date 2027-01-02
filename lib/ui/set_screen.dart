import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/study_set.dart';
import '../services/export_service.dart';
import '../services/minuteur_etude.dart';
import '../services/session_resume.dart';
import '../state/app_state.dart';
import 'export_dialogs.dart';
import 'format.dart';
import 'lecture_prompt.dart';
import 'sessions/exercise_session.dart';
import 'sessions/session_launcher.dart';
import 'source_detail_screen.dart';
import 'widgets/common.dart';
import 'widgets/set_content.dart';

class SetScreen extends StatefulWidget {
  const SetScreen({super.key, required this.setId});

  final String setId;

  @override
  State<SetScreen> createState() => _SetScreenState();
}

class _SetScreenState extends State<SetScreen> {
  bool _initialise = false;
  MinuteurEtude? _minuteur;

  StudySet? _set(AppState app) {
    for (final set in app.sets) {
      if (set.id == widget.setId) return set;
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialise) return;
    _initialise = true;
    final app = context.read<AppState>();
    final set = _set(app);
    final sourceId = set?.sourceId;
    if (set == null || sourceId == null) return;
    if (set.kind == StudyKind.summary || set.kind == StudyKind.fiche) {
      // Seule la lecture d'un résumé ou d'une fiche compte ici : les sessions
      // cartes, QCM et exercices ont leur propre minuteur.
      _minuteur = MinuteurEtude(app, sourceId, onSeuil: _surSeuil)..demarrer();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_verifierProposition());
    });
  }

  @override
  void dispose() {
    final minuteur = _minuteur;
    _minuteur = null;
    if (minuteur != null) unawaited(minuteur.arreter());
    super.dispose();
  }

  void _surSeuil() {
    if (!mounted) return;
    unawaited(_proposerSuite());
  }

  Future<void> _proposerSuite() async {
    if (!mounted) return;
    final sourceId = _set(context.read<AppState>())?.sourceId;
    if (sourceId == null) return;
    await proposerSuiteApresLecture(context, sourceId);
  }

  Future<void> _verifierProposition() async {
    if (!mounted) return;
    final sourceId = _set(context.read<AppState>())?.sourceId;
    if (sourceId == null) return;
    await verifierPropositionLecture(context, sourceId);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final set = _set(app);
    if (set == null) {
      return const Scaffold(
        body: Center(child: Text('Ce support n\'existe plus.')),
      );
    }
    final source = app.sourceById(set.sourceId);

    return Scaffold(
      appBar: AppBar(
        title: Text(kindLabel(set.kind)),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (value) async {
              switch (value) {
                case 'rename':
                  await _rename(context, app, set);
                  break;
                case 'pdf':
                  try {
                    await ExportService.shareStudySetPdf(set);
                  } catch (_) {
                    if (context.mounted) {
                      showToast(context, 'Export PDF impossible.');
                    }
                  }
                  break;
                case 'share':
                  try {
                    var withFile = false;
                    if (source != null &&
                        ExportService.canShareSourceFile(source)) {
                      final info = await ExportService.sourceFilesInfo([source]);
                      if (!context.mounted) break;
                      final choix = await demanderPartageAvecFichier(
                        context,
                        titre: set.title,
                        fileName: source.fileName?.trim().isNotEmpty == true
                            ? source.fileName!
                            : source.title,
                        bytes: info.bytes,
                      );
                      if (choix == null) break;
                      withFile = choix;
                    }
                    await ExportService.shareStudySet(
                      set,
                      source: source,
                      withFile: withFile,
                    );
                  } catch (_) {
                    if (context.mounted) {
                      showToast(context, 'Export impossible.');
                    }
                  }
                  break;
                case 'delete':
                  final confirmed = await _confirmDelete(context);
                  if (confirmed && context.mounted) {
                    await app.deleteSet(set.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('Renommer')),
              PopupMenuItem(value: 'pdf', child: Text('Exporter en PDF')),
              PopupMenuItem(value: 'share', child: Text('Partager')),
              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
            ],
          ),
        ],
      ),
      body: colonneBureau(
        context,
        ListView(
        padding: EdgeInsets.fromLTRB(estBureau(context) ? 24 : 20, 4, estBureau(context) ? 24 : 20, 28),
        children: [
          if (set.demo)
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: DemoBanner(),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Pill(
                label: kindLabel(set.kind),
                background: MnemoColors.primarySoft,
                foreground: MnemoColors.primary,
                icon: kindIcon(set.kind),
              ),
              Pill(label: set.subject),
              Pill(label: difficultyLabel(set.difficulty)),
              if (set.kind == StudyKind.flashcards)
                Pill(
                  label: '${set.masteredCards}/${set.cards.length} acquises',
                  background: MnemoColors.sandSoft,
                  foreground: MnemoColors.sandIcon,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            set.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontSize: estBureau(context) ? 28 : 25,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 16),
          if (set.kind == StudyKind.quiz && set.attempts.isNotEmpty) ...[
            const SectionHeader(
              title: 'Tes notes',
              subtitle: 'Dernières tentatives du QCM',
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (
                    var index = 0;
                    index < set.attempts.length && index < 4;
                    index++
                  ) ...[
                    _AttemptRow(
                      attempt: set.attempts[set.attempts.length - 1 - index],
                    ),
                    if (index != set.attempts.length - 1 && index != 3)
                      const Padding(
                        padding: EdgeInsets.only(left: 18, right: 18),
                        child: Divider(),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (set.kind == StudyKind.flashcards) _FlashcardProgress(set: set),
          _SetActions(set: set, onRetour: _verifierProposition),
          if (source != null) ...[
            const SizedBox(height: 12),
            AppCard(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SourceDetailScreen(sourceId: source.id),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    size: 18,
                    color: MnemoColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Extrait de « ${source.title} »',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: MnemoColors.textMuted,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 26),
          SetContent(set: set),
        ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, AppState app, StudySet set) async {
    final controller = TextEditingController(text: set.title);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Renommer le support'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Titre'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (saved == true && controller.text.trim().isNotEmpty) {
      await app.renameSet(set.id, controller.text.trim());
    }
    controller.dispose();
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce support ?'),
        content: const Text(_deleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: MnemoColors.danger),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static const _deleteMessage =
      'Le support et sa progression de révision seront définitivement supprimés.';
}

class _FlashcardProgress extends StatelessWidget {
  const _FlashcardProgress({required this.set});

  final StudySet set;

  @override
  Widget build(BuildContext context) {
    final total = set.cards.length;
    final mastered = set.masteredCards;
    final ratio = total == 0 ? 0.0 : mastered / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        padding: EdgeInsets.all(estBureau(context) ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Progression',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '$mastered / $total cartes acquises',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                backgroundColor: MnemoColors.primarySoft,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${set.dueCardsAtNow} carte${set.dueCardsAtNow > 1 ? 's' : ''} à revoir aujourd\'hui',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetActions extends StatelessWidget {
  const _SetActions({required this.set, this.onRetour});

  final StudySet set;
  final VoidCallback? onRetour;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final due = set.dueCardsAtNow;
    final progress = app.progressFor(set.id);
    final flashRestored = progress == null
        ? null
        : restoreFlashQueue(set, progress);
    final flashResume = flashRestored != null && flashRestored.usable;
    final quizState = progress == null
        ? null
        : restoreQuizState(progress, set.questions);
    final quizResume = quizState != null && quizState.usable;
    final bureau = estBureau(context);
    final boutonCartes = FilledButton.icon(
      onPressed: () async {
        await openFlashcardsSession(context, set, allCards: due == 0);
        onRetour?.call();
      },
      icon: const Icon(Icons.play_arrow_rounded, size: 20),
      label: Text(
        flashResume
            ? 'Reprendre (${flashRestored.position}/${flashRestored.cardIds.length})'
            : due > 0
            ? 'Réviser $due carte${due > 1 ? 's' : ''}'
            : 'Réviser les ${set.cards.length} cartes',
      ),
    );
    final boutonQcm = FilledButton.icon(
      onPressed: () async {
        await openQuizSession(context, set);
        onRetour?.call();
      },
      icon: const Icon(Icons.play_arrow_rounded, size: 20),
      label: Text(
        quizResume
            ? 'Reprendre le QCM · question ${quizState.index + 1}'
            : 'Commencer le QCM · ${set.questions.length} questions',
      ),
    );
    final boutonExercices = FilledButton.icon(
      onPressed: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExerciseSessionScreen(setId: set.id),
          ),
        );
        onRetour?.call();
      },
      icon: const Icon(Icons.play_arrow_rounded, size: 20),
      label: Text('Faire les ${set.exercises.length} exercices'),
    );
    final boutonPdf = OutlinedButton.icon(
      onPressed: () async {
        try {
          await ExportService.shareStudySetPdf(set);
        } catch (_) {
          if (context.mounted) showToast(context, 'Export PDF impossible.');
        }
      },
      icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
      label: const Text('Exporter en PDF'),
    );
    Widget compact(Widget bouton) => bureau
        ? Align(alignment: Alignment.centerLeft, child: bouton)
        : SizedBox(width: double.infinity, child: bouton);
    return switch (set.kind) {
      StudyKind.flashcards => Row(
        children: [
          if (bureau) boutonCartes else Expanded(child: boutonCartes),
          if (due > 0 && due < set.cards.length) ...[
            const SizedBox(width: 10),
            OutlinedButton(
              onPressed: () async {
                await openFlashcardsSession(context, set, allCards: true);
                onRetour?.call();
              },
              style: OutlinedButton.styleFrom(
                minimumSize: bureau ? const Size(40, 40) : const Size(52, 54),
              ),
              child: const Icon(Icons.all_inclusive_rounded, size: 20),
            ),
          ],
        ],
      ),
      StudyKind.quiz => compact(boutonQcm),
      StudyKind.exercises => compact(boutonExercices),
      _ => compact(boutonPdf),
    };
  }
}

class _AttemptRow extends StatelessWidget {
  const _AttemptRow({required this.attempt});

  final QuizAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final percent = (attempt.correctness * 100).round();
    final good = percent >= 70;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Text(
            shortDate(attempt.date),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontSize: 12),
          ),
          const Spacer(),
          Text(
            attempt.completed
                ? '${attempt.score} / ${attempt.total}'
                : '${attempt.score} / ${attempt.answered}',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 8),
          Pill(
            label: attempt.completed
                ? '$percent %'
                : 'incomplet · ${attempt.answered}/${attempt.total}',
            background: attempt.completed
                ? (good ? MnemoColors.primarySoft : MnemoColors.dangerSoft)
                : MnemoColors.sandSoft,
            foreground: attempt.completed
                ? (good ? MnemoColors.primary : MnemoColors.danger)
                : MnemoColors.sandIcon,
          ),
        ],
      ),
    );
  }
}
