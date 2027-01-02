import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/reading_progress.dart';
import '../models/study_set.dart';
import '../state/app_state.dart';
import 'create_screen.dart';
import 'sessions/exercise_session.dart';
import 'sessions/session_launcher.dart';
import 'widgets/common.dart';

bool _dialogueOuvert = false;

/// Proposé une seule fois, au franchissement de 80 % d'étude : QCM ou
/// exercices déjà générés pour ce cours, sinon génération d'un QCM.
Future<void> proposerSuiteApresLecture(
  BuildContext context,
  String sourceId,
) async {
  if (_dialogueOuvert) return;
  final app = context.read<AppState>();
  final source = app.sourceById(sourceId);
  if (source == null) return;
  _dialogueOuvert = true;
  try {
    await app.marquerLectureProposee(sourceId);
    if (!context.mounted) return;
    final sets = app.setsForSource(sourceId);
    final quiz = sets
        .where((set) => set.kind == StudyKind.quiz && set.questions.isNotEmpty)
        .toList();
    final exercices = sets
        .where(
          (set) => set.kind == StudyKind.exercises && set.exercises.isNotEmpty,
        )
        .toList();
    final fraction = app.readingFor(sourceId)?.fraction ?? 0;
    final termine = fraction >= ReadingProgress.seuil;
    final pourcent = (fraction * 100).round().clamp(80, 100);
    final choix = await ouvrirFeuille<String>(
      context: context,
      builder: (dialogContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                termine ? 'Cours lu à $pourcent %' : 'Cours marqué comme lu',
                style: Theme.of(dialogContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
              termine
                  ? 'Tu as bien avancé sur « ${source.title} ». Comment veux-tu '
                      'vérifier que c\'est acquis ?'
                  : 'Tu as marqué « ${source.title} » comme lu. Comment veux-tu '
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
      ),
    );
    if (choix == null || !context.mounted) return;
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
  } finally {
    _dialogueOuvert = false;
  }
}

/// À appeler quand un écran s'ouvre ou revient au premier plan : si le cours
/// a atteint 80 % sans que la proposition ait été faite, elle s'affiche.
Future<void> verifierPropositionLecture(
  BuildContext context,
  String sourceId,
) async {
  final app = context.read<AppState>();
  final lecture = app.readingFor(sourceId);
  if (lecture == null || lecture.prompted || !lecture.termine) return;
  await proposerSuiteApresLecture(context, sourceId);
}
