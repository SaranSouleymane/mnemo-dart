import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../models/common.dart';
import '../models/planning.dart';
import '../models/settings.dart';
import '../models/source.dart';
import '../models/study_set.dart';

/// Génère un planning simple, sans IA et sans coût :
/// - une tâche par matière et par jour s'il y a des cartes à revoir ;
/// - jusqu'à 6 sessions de cours réparties avant chaque examen ;
/// - une tâche le jour de l'examen ;
/// - une session d'étude des autres cours sur le temps restant.
///
/// Les sessions d'examen visent un vrai cours de la matière : l'utilisateur
/// ne peut programmer un examen que sur une matière déjà présente dans ses
/// cours, et le planning suit ce cours jusqu'au jour J.
class PlanGenerator {
  static const Uuid _uuid = Uuid();
  static const int _minSessionMinutes = 15;

  static List<PlanTask> build({
    required List<StudySet> sets,
    required List<SourceDoc> sources,
    required List<Exam> exams,
    required AppSettings settings,
    DateTime? now,
  }) {
    final today = dateOnly(now ?? DateTime.now());
    final tasks = <PlanTask>[];
    final used = <DateTime, int>{};

    for (var offset = 0; offset < settings.planDays; offset++) {
      final day = addDays(today, offset);
      final counts = _dueBySubject(sets, day, includeOverdue: offset == 0);
      counts.forEach((subject, count) {
        if (count <= 0) return;
        final minutes = (count * 0.7).round().clamp(8, 45);
        tasks.add(PlanTask(
          id: _uuid.v4(),
          date: day,
          title: 'Réviser $count carte${count > 1 ? 's' : ''}',
          kind: 'cards',
          subject: subject,
          minutes: minutes,
          target: count,
        ));
        used[day] = (used[day] ?? 0) + minutes;
      });
    }

    final coursesBySubject = <String, List<SourceDoc>>{};
    for (final source in sources) {
      final subject = source.subject.trim();
      if (subject.isEmpty) continue;
      coursesBySubject.putIfAbsent(subject, () => <SourceDoc>[]).add(source);
    }
    for (final courses in coursesBySubject.values) {
      courses.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    final upcoming = exams
        .where((exam) => !dateOnly(exam.date).isBefore(today))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    for (final exam in upcoming) {
      final daysLeft = daysBetween(today, exam.date);
      if (daysLeft > settings.planDays) continue;

      final subject = exam.subject.trim().isEmpty ? exam.subject : exam.subject.trim();
      final courses = coursesBySubject[subject] ?? const <SourceDoc>[];

      if (daysLeft == 0) {
        tasks.add(PlanTask(
          id: _uuid.v4(),
          date: today,
          title: 'Examen : ${exam.title}',
          kind: 'exam',
          subject: subject,
          minutes: 0,
          examId: exam.id,
        ));
        continue;
      }

      final sessions = math.min(daysLeft, 6);
      final requested = upcoming.length <= 1
          ? 40
          : (settings.dailyMinutes / upcoming.length).round().clamp(20, 40);
      for (var index = 0; index < sessions; index++) {
        final offset = (index * daysLeft / sessions).floor().clamp(0, daysLeft - 1);
        final day = addDays(today, offset);
        final minutes = _fitMinutes(used, day, requested, settings.dailyMinutes);
        if (minutes == 0) continue;
        final course = courses.isEmpty ? null : courses[index % courses.length];
        final isLast = index == sessions - 1;
        tasks.add(PlanTask(
          id: _uuid.v4(),
          date: day,
          title: isLast
              ? 'Dernier passage : ${exam.title}'
              : course != null
                  ? 'Réviser ${course.title}'
                  : 'Préparer ${exam.title}',
          kind: 'revision',
          subject: subject,
          minutes: minutes,
          sourceId: course?.id,
          examId: exam.id,
        ));
        used[day] = (used[day] ?? 0) + minutes;
      }
    }

    final studySubjects = coursesBySubject.keys.toList()..sort();

    for (var offset = 0; studySubjects.isNotEmpty && offset < settings.planDays; offset++) {
      final day = addDays(today, offset);
      final candidates = studySubjects
          .where((subject) => !tasks.any((task) => isSameDay(task.date, day) && task.subject == subject))
          .toList();
      if (candidates.isEmpty) continue;
      final subject = candidates[offset % candidates.length];
      final courses = coursesBySubject[subject]!;
      final minutes = _fitMinutes(used, day, 30, settings.dailyMinutes);
      if (minutes == 0) continue;
      final course = courses[offset % courses.length];
      tasks.add(PlanTask(
        id: _uuid.v4(),
        date: day,
        title: 'Étudier ${course.title}',
        kind: 'revision',
        subject: subject,
        minutes: minutes,
        sourceId: course.id,
      ));
      used[day] = (used[day] ?? 0) + minutes;
    }

    tasks.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.minutes.compareTo(b.minutes);
    });
    return tasks;
  }

  /// Raccourcit une session pour tenir dans le temps disponible du jour.
  /// Retourne 0 s'il ne reste pas assez de place pour une session utile.
  static int _fitMinutes(
    Map<DateTime, int> used,
    DateTime day,
    int requested,
    int dailyMinutes,
  ) {
    final remaining = dailyMinutes - (used[day] ?? 0);
    if (remaining < _minSessionMinutes) return 0;
    return math.min(requested, remaining);
  }

  static Map<String, int> _dueBySubject(
    List<StudySet> sets,
    DateTime day, {
    required bool includeOverdue,
  }) {
    final start = dateOnly(day);
    final end = start.add(const Duration(days: 1));
    final counts = <String, int>{};
    for (final set in sets.where((set) => set.kind == StudyKind.flashcards)) {
      for (final card in set.cards) {
        if (card.suspended) continue;
        final due = card.due.toLocal();
        final matches = includeOverdue ? due.isBefore(end) : (!due.isBefore(start) && due.isBefore(end));
        if (matches) {
          counts[set.subject] = (counts[set.subject] ?? 0) + 1;
        }
      }
    }
    return counts;
  }

  static List<PlanTask> forDay(List<PlanTask> tasks, DateTime day) {
    return tasks.where((task) => isSameDay(task.date, day)).toList()
      ..sort((a, b) {
        if (a.done != b.done) return a.done ? 1 : -1;
        return a.minutes.compareTo(b.minutes);
      });
  }

  static int minutesForDay(List<PlanTask> tasks, DateTime day) {
    return tasks
        .where((task) => isSameDay(task.date, day) && !task.done)
        .fold(0, (total, task) => total + task.minutes);
  }
}
