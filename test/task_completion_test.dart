import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/planning.dart';
import 'package:mnemo_app/models/study_log.dart';
import 'package:mnemo_app/services/task_completion.dart';

void main() {
  final today = DateTime(2026, 11, 21, 18, 30);

  test('une tâche de cartes reste ouverte tant que l\'objectif n\'est pas atteint', () {
    final tasks = [_task(target: 20)];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 12,
      cardSessionFinished: true,
      quizCompleted: false,
    );
    expect(updated.single.done, isFalse);
  });

  test('une tâche de cartes se coche à l\'objectif atteint', () {
    final tasks = [_task(target: 20)];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 20,
      cardSessionFinished: false,
      quizCompleted: false,
    );
    expect(updated.single.done, isTrue);
  });

  test('une ancienne tâche sans objectif se coche en fin de session', () {
    final tasks = [_task(target: 0)];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 3,
      cardSessionFinished: true,
      quizCompleted: false,
    );
    expect(updated.single.done, isTrue);
  });

  test('une tâche de révision se coche après un QCM complet', () {
    final tasks = [_task(kind: 'revision', target: 0, examId: 'e1')];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 0,
      cardSessionFinished: false,
      quizCompleted: true,
    );
    expect(updated.single.done, isTrue);
  });

  test('la tâche du jour d\'examen reste manuelle', () {
    final tasks = [_task(kind: 'exam', target: 0, examId: 'e1')];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 50,
      cardSessionFinished: true,
      quizCompleted: true,
    );
    expect(updated.single.done, isFalse);
  });

  test('les tâches des autres jours ou matières ne bougent pas', () {
    final tasks = [
      _task(target: 20, date: DateTime(2026, 11, 22)),
      _task(target: 20, date: DateTime(2026, 11, 20)),
      _task(target: 20, subject: 'Physiologie'),
      _task(target: 20, done: true),
    ];
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: 'Anatomie',
      now: today,
      cardsReviewedToday: 30,
      cardSessionFinished: true,
      quizCompleted: true,
    );
    expect(updated.map((task) => task.done), [false, false, false, true]);
  });

  test('le compteur de cartes ne retient que le jour et la matière', () {
    final logs = [
      _log(DateTime(2026, 11, 21, 9), subject: 'Anatomie', total: 7),
      _log(DateTime(2026, 11, 21, 16), subject: 'Anatomie', total: 5),
      _log(DateTime(2026, 11, 20, 16), subject: 'Anatomie', total: 40),
      _log(DateTime(2026, 11, 21, 16), subject: 'Physiologie', total: 9),
      _log(DateTime(2026, 11, 21, 16), subject: 'Anatomie', type: 'quiz', total: 20),
    ];
    expect(
      TaskCompletion.reviewedCards(logs: logs, subject: 'Anatomie', now: today),
      12,
    );
  });

  test('l\'objectif d\'une tâche survit à la sauvegarde', () {
    final task = _task(target: 18);
    final restored = PlanTask.fromMap(task.toMap());
    expect(restored.target, 18);
  });
}

PlanTask _task({
  String kind = 'cards',
  String subject = 'Anatomie',
  int target = 20,
  DateTime? date,
  bool done = false,
  String? examId,
}) {
  final day = date ?? DateTime(2026, 11, 21);
  return PlanTask(
    id: 't-$kind-$subject-${day.day}-${day.month}-$done',
    date: day,
    title: 'Tâche',
    kind: kind,
    subject: subject,
    minutes: 10,
    done: done,
    target: target,
    examId: examId,
  );
}

StudyLog _log(
  DateTime date, {
  String subject = 'Anatomie',
  int total = 1,
  String type = 'card',
}) {
  return StudyLog(
    id: 'log-${date.millisecondsSinceEpoch}-$subject-$type',
    type: type,
    date: date,
    total: total,
    correct: total,
    subject: subject,
  );
}
