import '../models/session_progress.dart';
import '../models/study_set.dart';

/// File de cartes reconstruite depuis une session sauvegardée.
class FlashResume {
  const FlashResume({required this.cardIds, required this.position});

  final List<String> cardIds;
  final int position;

  /// Une reprise n'a de sens que si au moins une carte a déjà été notée et
  /// qu'il reste des cartes à voir.
  bool get usable => position > 0 && position < cardIds.length;
}

/// Reconstruit la file d'une session de flashcards à partir des cartes encore
/// présentes dans le support. Les cartes supprimées depuis la sauvegarde sont
/// ignorées et la position est ajustée en conséquence.
FlashResume restoreFlashQueue(StudySet set, SessionProgress progress) {
  final cardIds = {for (final card in set.cards) card.id};
  final restored = <String>[];
  var position = 0;
  for (var index = 0; index < progress.queue.length; index++) {
    final id = progress.queue[index];
    if (!cardIds.contains(id)) continue;
    restored.add(id);
    if (index < progress.position) position += 1;
  }
  return FlashResume(cardIds: restored, position: position);
}

/// État restaurable d'un QCM. Les valeurs hors bornes sont ramenées à un
/// démarrage propre : un support regénéré entre-temps ne doit pas planter.
class QuizResume {
  const QuizResume({
    required this.index,
    required this.score,
    required this.selected,
    required this.validated,
  });

  final int index;
  final int score;
  final Set<int> selected;
  final bool validated;

  bool get usable => index > 0 || validated;
}

QuizResume restoreQuizState(
  SessionProgress progress,
  List<QuizItem> questions,
) {
  if (questions.isEmpty) {
    return const QuizResume(index: 0, score: 0, selected: {}, validated: false);
  }
  final index = progress.position.clamp(0, questions.length - 1);
  final optionCount = questions[index].options.length;
  final selected = {
    for (final option in progress.selected)
      if (option >= 0 && option < optionCount) option,
  };
  final answered = index + (progress.validated ? 1 : 0);
  return QuizResume(
    index: index,
    score: progress.score.clamp(0, answered),
    selected: selected,
    validated: progress.validated,
  );
}
