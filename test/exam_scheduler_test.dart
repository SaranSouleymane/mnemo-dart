import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/common.dart';
import 'package:mnemo_app/models/planning.dart';
import 'package:mnemo_app/models/source.dart';
import 'package:mnemo_app/services/exam_scheduler.dart';

SourceDoc course(String id, {String subject = 'Cardiologie', int chars = 5000}) =>
    SourceDoc(
      id: id,
      title: 'Cours $id',
      subject: subject,
      text: 'x' * chars,
      origin: 'pdf',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Exam exam({
  String id = 'e1',
  required DateTime start,
  required DateTime date,
  List<String> courseIds = const ['a'],
  int dailyMinutes = 30,
  List<String> heures = const ['18:00'],
  List<String> datesExclues = const [],
  List<SessionRevision> sessions = const [],
  int dureeBaseMinutes = 20,
}) =>
    Exam(
      id: id,
      title: 'Partiel',
      subject: 'Cardiologie',
      date: date,
      startDate: start,
      courseIds: courseIds,
      dailyMinutes: dailyMinutes,
      heures: heures,
      datesExclues: datesExclues,
      dureeBaseMinutes: dureeBaseMinutes,
      sessions: sessions,
      planifie: true,
    );

void main() {
  final today = DateTime(2026, 3, 10);

  test('estimerDureeMinutes borne la durée selon la taille du cours', () {
    expect(ExamScheduler.estimerDureeMinutes(course('a', chars: 0)), 20);
    expect(ExamScheduler.estimerDureeMinutes(course('a', chars: 1500)), 10);
    expect(ExamScheduler.estimerDureeMinutes(course('a', chars: 25000)), 25);
    expect(ExamScheduler.estimerDureeMinutes(course('a', chars: 400000)), 120);
  });

  test('le plan respecte le budget quotidien, les heures et les jours exclus', () {
    final target = exam(
      start: DateTime(2026, 3, 10),
      date: DateTime(2026, 3, 17),
      datesExclues: const ['2026-03-11'],
    );
    final plan = ExamScheduler.genererPlan(
      target,
      dureesCours: const {'a': 30},
      maintenant: today,
    );
    expect(plan.mode, 'normal');
    expect(plan.np, 2);
    expect(plan.sessions, hasLength(3));

    final parJour = <String, int>{};
    for (final session in plan.sessions) {
      expect(session.date == '2026-03-11', isFalse);
      final total = session.coursActifs.fold<int>(
        0,
        (sum, c) => sum + c.dureeMinutes,
      );
      parJour[session.date] = (parJour[session.date] ?? 0) + total;
      final intervalles = session.intervalleMinutes!;
      expect(intervalles.$1, greaterThanOrEqualTo(18 * 60));
      expect(intervalles.$2, lessThanOrEqualTo(24 * 60));
    }
    expect(parJour.values.every((minutes) => minutes <= 30), isTrue);

    final revision = plan.sessions.where((s) => s.estRevisionGenerale).toList();
    expect(revision, hasLength(1));
    expect(revision.first.date, '2026-03-16');
    expect(revision.first.nom, 'Révision générale 1');
    expect(revision.first.dureeTotaleMinutes, lessThanOrEqualTo(30));
  });

  test('plusieurs heures de session répartissent les groupes dans la journée', () {
    final target = exam(
      start: today,
      date: DateTime(2026, 3, 11),
      courseIds: const ['a', 'b', 'c'],
      dailyMinutes: 90,
      heures: const ['09:00', '14:00'],
    );
    final plan = ExamScheduler.genererPlan(
      target,
      dureesCours: const {'a': 25, 'b': 25, 'c': 25},
      maintenant: today,
    );
    expect(plan.mode, 'normal');
    expect(plan.np, 1);
    expect(plan.sessions, hasLength(2));
    final premieres = plan.sessions.first;
    expect(premieres.date, '2026-03-10');
    expect(premieres.intervalle, '09:00 – 09:50');
    expect(premieres.coursActifs.map((c) => c.courseId), ['a', 'b']);
    expect(plan.sessions.last.intervalle, '14:00 – 14:25');
    expect(plan.sessions.last.coursActifs.single.courseId, 'c');
  });

  test('un planning sous-chargé passe à trois passages', () {
    final estimation = ExamScheduler.estimer(
      courseIds: const ['a'],
      dureesCours: const {'a': 10},
      dureeBaseMinutes: 20,
      dailyMinutes: 30,
      nbJours: 10,
    );
    expect(estimation.mode, 'normal');
    expect(estimation.np, 3);
    expect(estimation.nbJoursRevision, 1);
  });

  test('les minutes qui ne tiennent pas sont signalées comme non planifiées', () {
    final target = exam(
      start: today,
      date: DateTime(2026, 3, 11),
      dailyMinutes: 30,
    );
    final prevision = ExamScheduler.prevoir(
      target,
      const {'a': 120},
      maintenant: today,
    );
    expect(prevision.estimation.np, 1);
    expect(prevision.nbSessions, 1);
    expect(prevision.minutesPlanifiees, 30);
    expect(prevision.minutesNonPlanifiees, 90);
    expect(prevision.complet, isFalse);

    final plan = ExamScheduler.genererPlan(
      target,
      dureesCours: const {'a': 120},
      maintenant: today,
    );
    final total = plan.sessions.fold<int>(
      0,
      (sum, s) => sum + s.dureeTotaleMinutes,
    );
    expect(total, lessThanOrEqualTo(30));
  });

  test('les sessions passées sont conservées telles quelles', () {
    final passe = SessionRevision(
      date: '2026-03-09',
      numero: 1,
      statut: 'faite',
      cours: const [
        SessionCours(
          courseId: 'a',
          heureDebut: '18:00',
          heureFin: '18:30',
          dureeMinutes: 30,
          ordre: 1,
          statut: 'lu',
          tempsLuMinutes: 30,
        ),
      ],
    );
    final target = exam(
      start: DateTime(2026, 3, 9),
      date: DateTime(2026, 3, 14),
      sessions: [passe],
    );
    final plan = ExamScheduler.genererPlan(
      target,
      dureesCours: const {'a': 30},
      maintenant: today,
    );
    final conservee = plan.sessions.firstWhere((s) => s.date == '2026-03-09');
    expect(conservee.statut, 'faite');
    expect(plan.sessions.skip(1).every((s) => s.numero > 1), isTrue);
    expect(plan.sessions.skip(1).every((s) => s.date.compareTo('2026-03-10') >= 0), isTrue);
  });

  test('une session du jour entamée n\'est pas replanifiée', () {
    final engagee = SessionRevision(
      date: '2026-03-10',
      numero: 1,
      statut: 'partielle',
      cours: const [
        SessionCours(
          courseId: 'a',
          heureDebut: '18:00',
          heureFin: '18:30',
          dureeMinutes: 30,
          ordre: 1,
          statut: 'lu',
          tempsLuMinutes: 30,
        ),
        SessionCours(
          courseId: 'b',
          heureDebut: '18:30',
          heureFin: '19:00',
          dureeMinutes: 30,
          ordre: 2,
        ),
      ],
    );
    final target = exam(
      start: DateTime(2026, 3, 10),
      date: DateTime(2026, 3, 13),
      courseIds: const ['a', 'b'],
      sessions: [engagee],
    );
    final plan = ExamScheduler.genererPlan(
      target,
      dureesCours: const {'a': 30, 'b': 30},
      maintenant: today,
    );
    final duJour = plan.sessions.where((s) => s.date == '2026-03-10').toList();
    expect(duJour, hasLength(1));
    expect(duJour.single.id, engagee.id);
    expect(duJour.single.statut, 'partielle');
  });

  test('la lecture à 80 % coche les blocs du cours et met à jour la session', () {
    final base = exam(
      start: today,
      date: DateTime(2026, 3, 12),
      courseIds: const ['a', 'b'],
      sessions: [
        SessionRevision(
          date: '2026-03-10',
          numero: 1,
          cours: const [
            SessionCours(
              courseId: 'a',
              heureDebut: '18:00',
              heureFin: '18:20',
              dureeMinutes: 20,
              ordre: 1,
            ),
            SessionCours(
              courseId: 'b',
              heureDebut: '18:20',
              heureFin: '18:40',
              dureeMinutes: 20,
              ordre: 2,
            ),
          ],
        ),
        SessionRevision(
          date: '2026-03-11',
          numero: 2,
          cours: const [
            SessionCours(
              courseId: 'b',
              heureDebut: '18:00',
              heureFin: '18:20',
              dureeMinutes: 20,
              ordre: 1,
            ),
          ],
        ),
      ],
    );

    final sousSeuil = ExamScheduler.appliquerProgressionLecture(base, 'a', 0.5);
    expect(identical(sousSeuil, base), isTrue);

    final apresA = ExamScheduler.appliquerProgressionLecture(base, 'a', 0.85);
    expect(apresA.sessions.first.statut, 'partielle');
    expect(apresA.sessions.first.cours.first.statut, 'lu');
    expect(apresA.sessions.first.cours.first.tempsLuMinutes, 20);
    expect(apresA.sessions.last.statut, 'a_faire');

    final apresB = ExamScheduler.appliquerProgressionLecture(apresA, 'b', 0.8);
    expect(apresB.sessions.first.statut, 'faite');
    expect(apresB.sessions.first.estTerminee, isTrue);
    expect(apresB.sessions.last.statut, 'faite');

    final horsCours = ExamScheduler.appliquerProgressionLecture(apresB, 'z', 1);
    expect(identical(horsCours, apresB), isTrue);
  });

  test('le budget réservé suit les jours réellement planifiés', () {
    final target = exam(
      start: DateTime(2026, 3, 10),
      date: DateTime(2026, 3, 13),
      dailyMinutes: 40,
      datesExclues: const ['2026-03-11'],
    );
    expect(ExamScheduler.minutesReservees([target], DateTime(2026, 3, 10)), 40);
    expect(ExamScheduler.minutesReservees([target], DateTime(2026, 3, 11)), 0);
    expect(ExamScheduler.minutesReservees([target], DateTime(2026, 3, 13)), 0);
    final jours = ExamScheduler.joursDisponibles(target, aujourdHui: today);
    expect(jours.map(dayKey).toList(), ['2026-03-10', '2026-03-12']);
  });
}
