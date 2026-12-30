import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../models/common.dart';
import '../models/planning.dart';
import '../models/settings.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import 'exam_scheduler.dart';

/// Génère le planning quotidien, sans IA et sans coût :
/// - une tâche par matière et par jour s'il y a des cartes à revoir ;
/// - une tâche le jour de l'examen ;
/// - une session d'étude des cours hors plannings d'examen sur le temps
///   restant de l'objectif quotidien.
///
/// Les sessions de révision des examens sont générées à part par
/// [ExamScheduler] et réservent chaque jour leur temps d'étude
/// (`Exam.dailyMinutes`) avant que les autres cours ne soient programmés.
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

    // Le temps d'étude des plannings d'examen est réservé avant les autres
    // cours : le reste de l'objectif quotidien programme les cours libres.
    for (var offset = 0; offset < settings.planDays; offset++) {
      final day = addDays(today, offset);
      final reserve = ExamScheduler.minutesReservees(exams, day);
      if (reserve > 0) used[day] = (used[day] ?? 0) + reserve;
    }

    for (final exam in exams) {
      final examDay = dateOnly(exam.date);
      if (examDay.isBefore(today)) continue;
      final daysLeft = daysBetween(today, examDay);
      if (daysLeft > settings.planDays) continue;
      final subject =
          exam.subject.trim().isEmpty ? exam.subject : exam.subject.trim();
      tasks.add(PlanTask(
        id: _uuid.v4(),
        date: examDay,
        title: 'Examen : ${exam.title}',
        kind: 'exam',
        subject: subject,
        minutes: 0,
        examId: exam.id,
      ));
    }

    final plannedCourseIds = <String>{};
    for (final exam in exams) {
      if (exam.planifie) {
        if (!dateOnly(exam.date).isBefore(today)) {
          plannedCourseIds.addAll(exam.courseIds);
        }
      } else {
        for (final source in sources) {
          if (source.subject.trim() == exam.subject.trim()) {
            plannedCourseIds.add(source.id);
          }
        }
      }
    }

    final coursesBySubject = <String, List<SourceDoc>>{};
    for (final source in sources) {
      if (plannedCourseIds.contains(source.id)) continue;
      final subject = source.subject.trim();
      if (subject.isEmpty) continue;
      coursesBySubject.putIfAbsent(subject, () => <SourceDoc>[]).add(source);
    }
    for (final courses in coursesBySubject.values) {
      courses.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }

    final studySubjects = coursesBySubject.keys.toList()..sort();

    for (var offset = 0;
        studySubjects.isNotEmpty && offset < settings.planDays;
        offset++) {
      final day = addDays(today, offset);
      final candidates = studySubjects
          .where(
            (subject) => !tasks.any(
              (task) => isSameDay(task.date, day) && task.subject == subject,
            ),
          )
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
        final matches = includeOverdue
            ? due.isBefore(end)
            : (!due.isBefore(start) && due.isBefore(end));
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
