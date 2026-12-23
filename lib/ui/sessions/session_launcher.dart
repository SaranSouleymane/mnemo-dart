import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/session_progress.dart';
import '../../models/study_set.dart';
import '../../services/session_resume.dart';
import '../../state/app_state.dart';
import 'flashcard_session.dart';
import 'quiz_session.dart';

/// Ouvre une session de flashcards en proposant de reprendre celle laissée
/// en cours, s'il y en a une.
Future<void> openFlashcardsSession(
  BuildContext context,
  StudySet set, {
  required bool allCards,
}) async {
  final app = context.read<AppState>();
  SessionProgress? resume;
  final saved = app.progressFor(set.id);
  if (saved != null) {
    final restored = restoreFlashQueue(set, saved);
    if (restored.usable) {
      final choice = await _askResume(
        context,
        title: 'Reprendre la session ?',
        message:
            'Tu as déjà travaillé ${restored.position} '
            'carte${restored.position > 1 ? 's' : ''} sur ${restored.cardIds.length}. '
            'Tu peux reprendre là où tu t\'es arrêté ou recommencer depuis le début.',
      );
      if (choice == null || !context.mounted) return;
      if (choice) {
        resume = saved;
      } else {
        await app.clearProgress(set.id);
      }
    } else {
      await app.clearProgress(set.id);
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FlashcardSessionScreen(
        setId: set.id,
        allCards: allCards,
        resume: resume,
      ),
    ),
  );
}

/// Ouvre un QCM en proposant de reprendre la tentative interrompue.
Future<void> openQuizSession(BuildContext context, StudySet set) async {
  final app = context.read<AppState>();
  SessionProgress? resume;
  final saved = app.progressFor(set.id);
  if (saved != null) {
    final state = restoreQuizState(saved, set.questions);
    if (state.usable && set.questions.isNotEmpty) {
      final answered = state.index + (state.validated ? 1 : 0);
      final choice = await _askResume(
        context,
        title: 'Reprendre le QCM ?',
        message:
            'Tu as répondu à $answered question${answered > 1 ? 's' : ''} '
            'sur ${set.questions.length}. Tu peux reprendre à la question '
            '${state.index + 1} ou recommencer depuis le début.',
      );
      if (choice == null || !context.mounted) return;
      if (choice) {
        resume = saved;
      } else {
        await app.clearProgress(set.id);
      }
    } else {
      await app.clearProgress(set.id);
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => QuizSessionScreen(setId: set.id, resume: resume),
    ),
  );
}

Future<bool?> _askResume(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message, style: const TextStyle(height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Recommencer'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reprendre'),
        ),
      ],
    ),
  );
}
