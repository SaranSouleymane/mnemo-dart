import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/planning.dart';
import 'package:mnemo_app/models/settings.dart';
import 'package:mnemo_app/models/source.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/planner.dart';

StudySet flashcardSet({required String subject, required DateTime due}) => StudySet(
      id: 'set1',
      kind: StudyKind.flashcards,
      title: 'Cardio',
      subject: subject,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      cards: [
        FlashcardItem(id: 'c1', front: 'Question', back: 'Réponse', due: due),
        FlashcardItem(id: 'c2', front: 'Question 2', back: 'Réponse 2', due: due),
      ],
    );

SourceDoc course({required String id, required String subject, required String title}) => SourceDoc(
      id: id,
      title: title,
      subject: subject,
      text: 'Contenu du cours',
      origin: 'pdf',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  final now = DateTime(2026, 3, 10, 9);

  test('une carte due crée une tâche le jour même par matière', () {
    final tasks = PlanGenerator.build(
      sets: [flashcardSet(subject: 'Cardiologie', due: now.subtract(const Duration(days: 2)))],
      sources: const [],
      exams: const [],
      settings: const AppSettings(planDays: 7),
      now: now,
    );
    final today = tasks.where((task) => task.kind == 'cards').toList();
    expect(today, hasLength(1));
    expect(today.first.subject, 'Cardiologie');
    expect(today.first.title, contains('2 cartes'));
    expect(today.first.minutes, greaterThan(0));
  });

  test('le jour de l\'examen reçoit une tâche dédiée, sans session générée par le planner', () {
    final examDate = DateTime(2026, 3, 15);
    final tasks = PlanGenerator.build(
      sets: const [],
      sources: const [],
      exams: [
        Exam(id: 'e1', title: 'Partiel', subject: 'Cardiologie', date: examDate),
      ],
      settings: const AppSettings(planDays: 14),
      now: now,
    );
    final examTasks = tasks.where((task) => task.examId == 'e1').toList();
    expect(examTasks, hasLength(1));
    expect(examTasks.first.kind, 'exam');
    expect(examTasks.first.date, examDate);
    expect(tasks.every((task) => !task.date.isBefore(DateTime(2026, 3, 10))), isTrue);

    final examToday = PlanGenerator.build(
      sets: const [],
      sources: const [],
      exams: [
        Exam(id: 'e2', title: 'Partiel', subject: 'Cardiologie', date: DateTime(2026, 3, 10)),
      ],
      settings: const AppSettings(planDays: 14),
      now: now,
    );
    expect(examToday.any((task) => task.kind == 'exam' && task.examId == 'e2'), isTrue);
  });

  test('le temps réservé au planning d\'examen réduit celui des autres cours', () {
    final tasks = PlanGenerator.build(
      sets: const [],
      sources: [
        course(id: 's1', subject: 'Cardiologie', title: 'Cours 1'),
        course(id: 's2', subject: 'Anatomie', title: 'Membre supérieur'),
      ],
      exams: [
        Exam(
          id: 'e1',
          title: 'Partiel',
          subject: 'Cardiologie',
          date: DateTime(2026, 3, 15),
          startDate: DateTime(2026, 3, 10),
          courseIds: const ['s1'],
          dailyMinutes: 40,
          planifie: true,
        ),
      ],
      settings: const AppSettings(planDays: 3, dailyMinutes: 60),
      now: now,
    );
    final studies = tasks.where((task) => task.title.startsWith('Étudier')).toList();
    expect(studies, isNotEmpty);
    expect(studies.every((task) => task.sourceId == 's2'), isTrue);
    expect(studies.first.minutes, 20);
    final todayStudies = studies.where((task) => task.date == DateTime(2026, 3, 10));
    expect(todayStudies.every((task) => task.minutes == 20), isTrue);
  });

  test('le planning respecte le temps disponible par jour', () {
    final tasks = PlanGenerator.build(
      sets: [flashcardSet(subject: 'Cardiologie', due: now.subtract(const Duration(days: 2)))],
      sources: [course(id: 's1', subject: 'Cardiologie', title: 'Cours 1')],
      exams: [
        Exam(id: 'e1', title: 'Partiel', subject: 'Cardiologie', date: DateTime(2026, 3, 14)),
      ],
      settings: const AppSettings(planDays: 7, dailyMinutes: 50),
      now: now,
    );
    for (var offset = 0; offset < 7; offset++) {
      final day = DateTime(2026, 3, 10).add(Duration(days: offset));
      expect(PlanGenerator.minutesForDay(tasks, day), lessThanOrEqualTo(50));
    }
  });

  test('les cours sans examen reçoivent une session d\'étude sur le temps restant', () {
    final tasks = PlanGenerator.build(
      sets: const [],
      sources: [
        course(id: 's1', subject: 'Anatomie', title: 'Membre supérieur'),
        course(id: 's2', subject: 'Physiologie', title: 'Homéostasie'),
      ],
      exams: const [],
      settings: const AppSettings(planDays: 3, dailyMinutes: 60),
      now: now,
    );
    final studies = tasks.where((task) => task.title.startsWith('Étudier')).toList();
    expect(studies, hasLength(3));
    expect(studies.every((task) => task.sourceId != null), isTrue);
    expect(studies.map((task) => task.subject).toSet(), {'Anatomie', 'Physiologie'});
  });

  test('aucune tâche fantôme sans cours ni examen', () {
    final tasks = PlanGenerator.build(
      sets: const [],
      sources: const [],
      exams: const [],
      settings: const AppSettings(planDays: 7),
      now: now,
    );
    expect(tasks, isEmpty);
  });

  test('les tâches terminées passent en fin de journée', () {
    final day = DateTime(2026, 3, 10);
    final tasks = [
      PlanTask(id: 'a', date: day, title: 'B', kind: 'cards', subject: 'X', minutes: 20, done: true),
      PlanTask(id: 'b', date: day, title: 'A', kind: 'cards', subject: 'X', minutes: 10),
    ];
    final sorted = PlanGenerator.forDay(tasks, day);
    expect(sorted.first.id, 'b');
    expect(PlanGenerator.minutesForDay(tasks, day), 10);
  });
}
