import '../models/common.dart';
import '../models/planning.dart';
import '../models/study_log.dart';

/// Coche les tâches du jour qu'une activité vient d'accomplir.
///
/// Une tâche "cards" est terminée quand le nombre de cartes travaillées
/// aujourd'hui pour la matière atteint son objectif. Une tâche de révision
/// liée à un examen est terminée par un QCM complet ou une session de cartes
/// menée à son terme. La tâche du jour d'examen reste manuelle.
class TaskCompletion {
  static List<PlanTask> forActivity({
    required List<PlanTask> tasks,
    required String subject,
    required DateTime now,
    required int cardsReviewedToday,
    required bool cardSessionFinished,
    required bool quizCompleted,
  }) {
    final today = dateOnly(now);
    return [
      for (final task in tasks)
        if (!task.done &&
            task.subject == subject &&
            isSameDay(task.date, today) &&
            _isAccomplished(
              task,
              cardsReviewedToday: cardsReviewedToday,
              cardSessionFinished: cardSessionFinished,
              quizCompleted: quizCompleted,
            ))
          task.copyWith(done: true)
        else
          task,
    ];
  }

  static int reviewedCards({
    required List<StudyLog> logs,
    required String subject,
    required DateTime now,
  }) {
    var total = 0;
    for (final log in logs) {
      if (log.type != 'card') continue;
      if (log.subject != subject) continue;
      if (!isSameDay(log.date, now)) continue;
      total += log.total;
    }
    return total;
  }

  static bool _isAccomplished(
    PlanTask task, {
    required int cardsReviewedToday,
    required bool cardSessionFinished,
    required bool quizCompleted,
  }) {
    switch (task.kind) {
      case 'cards':
        if (task.target > 0) return cardsReviewedToday >= task.target;
        return cardSessionFinished;
      case 'revision':
        return quizCompleted || cardSessionFinished;
      default:
        return false;
    }
  }
}
