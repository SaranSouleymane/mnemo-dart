import 'dart:math' as math;

import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';

/// Planning des sessions de révision d'un examen.
///
/// Adapté du scheduler de Memora : les cours sont découpés en blocs, chaque
/// cours est vu [np] fois, et les passages sont répartis sur les jours de
/// révision. Différence principale : au lieu d'un nombre de passages par jour,
/// chaque jour dispose d'un temps d'étude en minutes ([Exam.dailyMinutes])
/// prélevé sur l'objectif quotidien de l'application.
class ExamScheduler {
  static const int tempsMinimumMinutes = 4;
  static const int dureeSessionMax = 60;
  static const int pauseEntreSessions = 10;
  static const int eveilDebut = 6 * 60;
  static const int eveilFin = 23 * 60;
  static const int finJour = 24 * 60;
  static const int seuilLectureFait = 80;
  static const double seuilSousCharge = 0.25;

  /// Environ un minute de révision pour 1 000 caractères, bornée pour rester
  /// raisonnable sur les cours très courts ou très longs.
  static int estimerDureeMinutes(SourceDoc source) {
    final chars = source.characters;
    if (chars <= 0) return 20;
    return (chars / 1000).ceil().clamp(10, 120);
  }

  static int enMinutes(String heure) {
    final morceaux = heure.split(':');
    if (morceaux.length < 2) return 18 * 60;
    final h = int.tryParse(morceaux[0]) ?? 18;
    final m = int.tryParse(morceaux[1]) ?? 0;
    return h * 60 + m;
  }

  static String texteHeure(int minutes) {
    final m = minutes % finJour;
    final h = m ~/ 60;
    final r = m % 60;
    return '${h.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
  }

  static int dureeCours(
    String courseId,
    Map<String, int> dureesCours,
    int dureeBaseMinutes,
  ) {
    final duree = dureesCours[courseId] ?? dureeBaseMinutes;
    return math.max(duree, tempsMinimumMinutes);
  }

  /// Jours réellement planifiables : du début à la veille de l'examen,
  /// sans les jours exclus ni les dates décochées. Les jours passés sont
  /// ignorés quand [aujourdHui] est fourni.
  static List<DateTime> joursDisponibles(Exam exam, {DateTime? aujourdHui}) {
    final debut = dateOnly(exam.debut);
    final dernier = addDays(exam.date, -1);
    final minimum = aujourdHui == null ? null : dateOnly(aujourdHui);
    final exclues = exam.datesExclues.toSet();
    final jours = <DateTime>[];
    var courant = debut;
    while (!courant.isAfter(dernier)) {
      final jour = dateOnly(courant);
      if ((minimum == null || !jour.isBefore(minimum)) &&
          !exam.joursExclus.contains(jour.weekday - 1) &&
          !exclues.contains(dayKey(jour))) {
        jours.add(jour);
      }
      courant = addDays(courant, 1);
    }
    return jours;
  }

  static bool planningActifLeJour(Exam exam, DateTime day) {
    if (!exam.planifie || exam.courseIds.isEmpty) return false;
    final jour = dateOnly(day);
    if (jour.isBefore(dateOnly(exam.debut))) return false;
    if (jour.isAfter(addDays(exam.date, -1))) return false;
    if (exam.joursExclus.contains(jour.weekday - 1)) return false;
    if (exam.datesExclues.contains(dayKey(jour))) return false;
    return true;
  }

  /// Minutes que les plannings d'examen réservent chaque jour ; le reste de
  /// l'objectif quotidien sert aux cartes et aux autres cours.
  static int minutesReservees(List<Exam> exams, DateTime day) {
    var total = 0;
    for (final exam in exams) {
      if (planningActifLeJour(exam, day)) total += exam.dailyMinutes;
    }
    return total;
  }

  static List<int> decouperEnBlocs(int duree, {int maxBloc = dureeSessionMax}) {
    final d = math.max(duree.round(), tempsMinimumMinutes);
    final plafond = math.max(maxBloc, tempsMinimumMinutes);
    if (d <= plafond) return [d];
    final nb = (d / plafond).ceil();
    final base = d ~/ nb;
    final reste = d % nb;
    return [for (var i = 0; i < nb; i++) base + (i < reste ? 1 : 0)];
  }

  static List<int> positionsJours(int nbPassages, int nbJours) {
    if (nbPassages <= 0) return [];
    if (nbJours <= 1 || nbPassages == 1) {
      return List.filled(nbPassages, 0);
    }
    return [
      for (var i = 0; i < nbPassages; i++)
        math.min(
          nbJours - 1,
          (i / (nbPassages + 1) * (nbJours - 1)).round(),
        ),
    ];
  }

  static _Besoin _besoin(List<int> durees, int np, int nbJours, int budget) {
    final somme = durees.fold<int>(0, (total, d) => total + d);
    final base = somme * np.toDouble();
    final revision = base * 0.10;
    final total = base + revision;
    final jours = math.max(nbJours, 1);
    return _Besoin(
      besoinBase: base,
      revisionGenerale: revision,
      besoinTotal: total,
      moyenne: total / jours,
    );
  }

  static EstimationExamen estimer({
    required List<String> courseIds,
    required Map<String, int> dureesCours,
    required int dureeBaseMinutes,
    required int dailyMinutes,
    required int nbJours,
  }) {
    final budget = math.max(dailyMinutes, tempsMinimumMinutes);
    final durees = [
      for (final id in courseIds)
        dureeCours(id, dureesCours, dureeBaseMinutes),
    ];
    final nbRev = nbJours >= 3 ? math.max(1, (nbJours * 0.10).floor()) : 0;
    if (durees.isEmpty) {
      return EstimationExamen(
        mode: 'normal',
        np: 2,
        espacement: false,
        besoinBase: 0,
        besoinTotal: 0,
        tempsParSession: 0,
        moyenne: 0,
        nbJours: nbJours,
        nbJoursRevision: nbRev,
        budget: budget,
        nbCours: 0,
        durees: const [],
      );
    }
    final b2 = _besoin(durees, 2, nbJours, budget);
    var mode = 'normal';
    var np = 2;
    const espacement = false;
    var choix = b2;
    if (nbJours > 0) {
      if (b2.moyenne > budget) {
        final b1 = _besoin(durees, 1, nbJours, budget);
        choix = b1;
        np = 1;
        if (b1.moyenne > budget) mode = 'intensif';
      } else if (b2.moyenne < budget * seuilSousCharge) {
        // Sous-charge : un troisième passage tient toujours dans le budget
        // (1,5 fois la charge de deux passages, encore sous 40 % du budget).
        final b3 = _besoin(durees, 3, nbJours, budget);
        choix = b3;
        np = 3;
      }
    }
    return EstimationExamen(
      mode: mode,
      np: np,
      espacement: espacement,
      besoinBase: choix.besoinBase,
      besoinTotal: choix.besoinTotal,
      tempsParSession: choix.moyenne,
      moyenne: choix.moyenne,
      nbJours: nbJours,
      nbJoursRevision: nbRev,
      budget: budget,
      nbCours: durees.length,
      durees: durees,
    );
  }

  /// Estimation sans générer les sessions (aperçu du formulaire).
  static EstimationExamen estimerPour(
    Exam exam,
    Map<String, int> dureesCours, {
    DateTime? maintenant,
  }) {
    final jours = joursDisponibles(
      exam,
      aujourdHui: maintenant ?? DateTime.now(),
    );
    return estimer(
      courseIds: exam.courseIds,
      dureesCours: dureesCours,
      dureeBaseMinutes: exam.dureeBaseMinutes,
      dailyMinutes: exam.dailyMinutes,
      nbJours: jours.length,
    );
  }

  static PrevisionExamen prevoir(
    Exam exam,
    Map<String, int> dureesCours, {
    DateTime? maintenant,
  }) {
    final estimation = estimerPour(exam, dureesCours, maintenant: maintenant);
    final plan = genererPlan(
      exam,
      dureesCours: dureesCours,
      maintenant: maintenant,
      conserverHistorique: false,
    );
    var sessions = 0;
    var apprentissage = 0;
    for (final s in plan.sessions) {
      sessions += 1;
      if (!s.estRevisionGenerale) apprentissage += s.dureeTotaleMinutes;
    }
    final nonPlanifiees = math.max(
      0,
      estimation.besoinBase.round() - apprentissage,
    );
    return PrevisionExamen(
      estimation: estimation,
      nbSessions: sessions,
      minutesPlanifiees: apprentissage,
      minutesNonPlanifiees: nonPlanifiees,
    );
  }

  static Exam genererPlan(
    Exam exam, {
    required Map<String, int> dureesCours,
    DateTime? maintenant,
    bool conserverHistorique = true,
  }) {
    final aujourdHui = dateOnly(maintenant ?? DateTime.now());
    final cleAujourdHui = dayKey(aujourdHui);
    final engageeAujourdHui = exam.sessions.any(
      (s) => s.date == cleAujourdHui && _sessionEngagee(s),
    );
    final joursTous = joursDisponibles(exam, aujourdHui: aujourdHui);
    // Une session du jour déjà entamée est conservée : la replanifier
    // effacerait la progression de lecture qu'elle contient.
    final jours = engageeAujourdHui
        ? joursTous.where((j) => dayKey(j).compareTo(cleAujourdHui) > 0).toList()
        : joursTous;
    final estimation = estimer(
      courseIds: exam.courseIds,
      dureesCours: dureesCours,
      dureeBaseMinutes: exam.dureeBaseMinutes,
      dailyMinutes: exam.dailyMinutes,
      nbJours: jours.length,
    );
    final budget = estimation.budget;
    final conservees = conserverHistorique
        ? exam.sessions
            .where(
              (s) =>
                  s.date.compareTo(cleAujourdHui) < 0 ||
                  (s.date == cleAujourdHui && engageeAujourdHui),
            )
            .toList()
        : <SessionRevision>[];

    final sessions = <SessionRevision>[];
    var numero = 1;
    for (final s in conservees) {
      if (s.numero >= numero) numero = s.numero + 1;
    }

    final nbJours = jours.length;
    final nbRev = estimation.nbJoursRevision;
    final joursApprentissage = nbRev > 0
        ? jours.sublist(0, nbJours - nbRev)
        : jours;
    final joursRevision = nbRev > 0 ? jours.sublist(nbJours - nbRev) : <DateTime>[];

    if (exam.courseIds.isNotEmpty && jours.isNotEmpty) {
      final maxBloc = math.min(dureeSessionMax, budget);
      final maxSession = math.min(dureeSessionMax, budget);
      final bruts = <_Passage>[];
      for (var ordre = 0; ordre < exam.courseIds.length; ordre++) {
        final id = exam.courseIds[ordre];
        final duree = estimation.durees[ordre];
        final blocs = decouperEnBlocs(duree, maxBloc: maxBloc);
        final total = estimation.np * blocs.length;
        final positions = positionsJours(total, joursApprentissage.length);
        for (var i = 0; i < positions.length; i++) {
          bruts.add(_Passage(
            courseId: id,
            duree: blocs[i % blocs.length],
            jour: positions[i],
            ordreCours: ordre,
            passage: i,
          ));
        }
      }
      bruts.sort((a, b) {
        final parJour = a.jour.compareTo(b.jour);
        if (parJour != 0) return parJour;
        final parCours = a.ordreCours.compareTo(b.ordreCours);
        if (parCours != 0) return parCours;
        return a.passage.compareTo(b.passage);
      });
      final charge = <int, List<_Passage>>{
        for (var i = 0; i < joursApprentissage.length; i++) i: <_Passage>[],
      };
      final utilise = List<int>.filled(joursApprentissage.length, 0);
      final dernier = joursApprentissage.length - 1;
      for (final passage in bruts) {
        var index = math.min(passage.jour, dernier);
        while (index <= dernier && utilise[index] + passage.duree > budget) {
          index += 1;
        }
        if (index > dernier) {
          index = -1;
          for (var i = 0; i <= dernier; i++) {
            if (utilise[i] + passage.duree <= budget) {
              index = i;
              break;
            }
          }
        }
        if (index < 0) continue;
        charge[index]!.add(passage);
        utilise[index] += passage.duree;
      }
      for (var index = 0; index < joursApprentissage.length; index++) {
        final passages = charge[index]!;
        if (passages.isEmpty) continue;
        final faites = _construireSessionsDuJour(
          exam: exam,
          jour: joursApprentissage[index],
          passages: passages,
          numeroDepart: numero,
          maxSession: maxSession,
          budget: budget,
        );
        for (final s in faites) {
          sessions.add(s);
          numero += 1;
        }
      }
    }

    if (joursRevision.isNotEmpty && exam.courseIds.isNotEmpty) {
      final part = math.max(
        tempsMinimumMinutes,
        math.min(
          (exam.dureeBaseMinutes * 0.5).round(),
          math.max(tempsMinimumMinutes, budget ~/ exam.courseIds.length),
        ),
      );
      var curseur = 0;
      var numeroRevision = 1;
      for (final s in conservees) {
        if (s.estRevisionGenerale && s.numeroRevision >= numeroRevision) {
          numeroRevision = s.numeroRevision + 1;
        }
      }
      for (final jour in joursRevision) {
        final passages = <_Passage>[];
        var utilise = 0;
        var essais = 0;
        while (essais < exam.courseIds.length &&
            utilise + part <= budget &&
            passages.length < exam.courseIds.length) {
          final id = exam.courseIds[curseur % exam.courseIds.length];
          curseur += 1;
          essais += 1;
          if (passages.any((p) => p.courseId == id)) continue;
          passages.add(_Passage(
            courseId: id,
            duree: part,
            jour: 0,
            ordreCours: passages.length,
            passage: 0,
          ));
          utilise += part;
        }
        if (passages.isEmpty) {
          passages.add(_Passage(
            courseId: exam.courseIds[curseur % exam.courseIds.length],
            duree: part,
            jour: 0,
            ordreCours: 0,
            passage: 0,
          ));
        }
        final faites = _construireSessionsDuJour(
          exam: exam,
          jour: jour,
          passages: passages,
          numeroDepart: numero,
          maxSession: math.min(dureeSessionMax, budget),
          budget: budget,
        );
        for (final s in faites) {
          sessions.add(SessionRevision(
            id: s.id,
            date: s.date,
            numero: s.numero,
            cours: s.cours,
            statut: s.statut,
            estRevisionGenerale: true,
            numeroRevision: numeroRevision,
          ));
          numero += 1;
          numeroRevision += 1;
        }
      }
    }

    final toutes = [...conservees, ...sessions]
      ..sort((a, b) {
        final parDate = a.date.compareTo(b.date);
        if (parDate != 0) return parDate;
        return a.numero.compareTo(b.numero);
      });
    return exam.copyWith(
      mode: estimation.mode,
      np: estimation.np,
      espacement: estimation.espacement,
      besoinReel: estimation.besoinTotal,
      tempsParSession: estimation.tempsParSession,
      sessions: toutes,
    );
  }

  static List<SessionRevision> _construireSessionsDuJour({
    required Exam exam,
    required DateTime jour,
    required List<_Passage> passages,
    required int numeroDepart,
    required int maxSession,
    required int budget,
  }) {
    final heures = [...exam.heures]
      ..sort((a, b) => enMinutes(a).compareTo(enMinutes(b)));
    if (heures.isEmpty) heures.add('18:00');
    final groupes = _grouper(passages, maxSession);
    final placees = <_Placee>[];
    int? finPrecedente;
    var restants = groupes.length;
    for (var index = 0; index < groupes.length; index++) {
      final groupe = groupes[index];
      final duree = _dureeGroupe(groupe);
      final configure = index < heures.length;
      int debut;
      if (configure) {
        debut = enMinutes(heures[index]);
        if (finPrecedente != null) debut = math.max(debut, finPrecedente);
      } else if (finPrecedente != null) {
        debut = finPrecedente + pauseEntreSessions;
      } else {
        debut = enMinutes(heures[0]);
      }
      final fin = debut + duree;
      if (fin >= finJour || (!configure && fin > eveilFin)) {
        restants = index;
        break;
      }
      placees.add(_Placee(debut, groupe));
      finPrecedente = fin;
    }
    for (var index = restants; index < groupes.length; index++) {
      final groupe = groupes[index];
      final duree = _dureeGroupe(groupe);
      final debut = _premierePlageLibre(placees, duree);
      if (debut == null) continue;
      placees.add(_Placee(debut, groupe));
    }
    placees.sort((a, b) => a.debut.compareTo(b.debut));
    final sessions = <SessionRevision>[];
    var numero = numeroDepart;
    for (final placee in placees) {
      final session = SessionRevision(
        date: dayKey(jour),
        numero: numero,
      );
      var heure = placee.debut;
      final cours = <SessionCours>[];
      for (final passage in placee.groupe) {
        final fin = heure + passage.duree;
        cours.add(SessionCours(
          courseId: passage.courseId,
          heureDebut: texteHeure(heure),
          heureFin: texteHeure(fin),
          dureeMinutes: passage.duree,
          ordre: cours.length + 1,
        ));
        heure = fin;
      }
      sessions.add(SessionRevision(
        id: session.id,
        date: session.date,
        numero: session.numero,
        cours: cours,
      ));
      numero += 1;
    }
    return sessions;
  }

  static List<List<_Passage>> _grouper(List<_Passage> passages, int maxSession) {
    final groupes = <List<_Passage>>[];
    var courant = <_Passage>[];
    var total = 0;
    for (final passage in passages) {
      if (courant.isNotEmpty && total + passage.duree > maxSession) {
        groupes.add(courant);
        courant = <_Passage>[];
        total = 0;
      }
      courant.add(passage);
      total += passage.duree;
    }
    if (courant.isNotEmpty) groupes.add(courant);
    return groupes;
  }

  static int _dureeGroupe(List<_Passage> groupe) =>
      groupe.fold(0, (total, p) => total + p.duree);

  static int? _premierePlageLibre(List<_Placee> placees, int duree) {
    var curseur = eveilDebut;
    final triees = [...placees]..sort((a, b) => a.debut.compareTo(b.debut));
    for (final placee in triees) {
      if (curseur + duree <= placee.debut) return curseur;
      curseur = math.max(
        curseur,
        placee.debut + _dureeGroupe(placee.groupe) + pauseEntreSessions,
      );
    }
    if (curseur + duree <= finJour) return curseur;
    return null;
  }

  static bool _sessionEngagee(SessionRevision session) =>
      session.statut != 'a_faire' ||
      session.cours.any((c) => c.statut == 'lu' || c.tempsLuMinutes > 0);

  /// Marque les blocs d'un cours comme lus quand sa lecture atteint 80 %,
  /// puis met à jour le statut des sessions concernées.
  static Exam appliquerProgressionLecture(
    Exam exam,
    String courseId,
    double fraction,
  ) {
    if (fraction < seuilLectureFait / 100) return exam;
    if (!exam.courseIds.contains(courseId)) return exam;
    var change = false;
    final sessions = <SessionRevision>[];
    for (final session in exam.sessions) {
      if (sessionsAnnulees.contains(session.statut)) {
        sessions.add(session);
        continue;
      }
      var modifie = false;
      final cours = <SessionCours>[];
      for (final c in session.cours) {
        if (c.courseId == courseId && c.statut != 'annule' && c.statut != 'lu') {
          cours.add(c.copyWith(statut: 'lu', tempsLuMinutes: c.dureeMinutes));
          modifie = true;
        } else {
          cours.add(c);
        }
      }
      if (!modifie) {
        sessions.add(session);
        continue;
      }
      change = true;
      final actifs = cours.where((c) => c.statut != 'annule').toList();
      final tousLus = actifs.isNotEmpty && actifs.every((c) => c.statut == 'lu');
      final certainsLus = actifs.any(
        (c) => c.statut == 'lu' || c.tempsLuMinutes > 0,
      );
      String statut = session.statut;
      if (tousLus) {
        statut = 'faite';
      } else if (certainsLus) {
        statut = 'partielle';
      }
      sessions.add(session.copyWith(cours: cours, statut: statut));
    }
    return change ? exam.copyWith(sessions: sessions) : exam;
  }
}

class _Besoin {
  const _Besoin({
    required this.besoinBase,
    required this.revisionGenerale,
    required this.besoinTotal,
    required this.moyenne,
  });

  final double besoinBase;
  final double revisionGenerale;
  final double besoinTotal;
  final double moyenne;
}

class _Passage {
  const _Passage({
    required this.courseId,
    required this.duree,
    required this.jour,
    required this.ordreCours,
    required this.passage,
  });

  final String courseId;
  final int duree;
  final int jour;
  final int ordreCours;
  final int passage;
}

class _Placee {
  _Placee(this.debut, this.groupe);

  final int debut;
  final List<_Passage> groupe;
}

class EstimationExamen {
  const EstimationExamen({
    required this.mode,
    required this.np,
    required this.espacement,
    required this.besoinBase,
    required this.besoinTotal,
    required this.tempsParSession,
    required this.moyenne,
    required this.nbJours,
    required this.nbJoursRevision,
    required this.budget,
    required this.nbCours,
    required this.durees,
  });

  final String mode;
  final int np;
  final bool espacement;
  final double besoinBase;
  final double besoinTotal;
  final double tempsParSession;
  final double moyenne;
  final int nbJours;
  final int nbJoursRevision;
  final int budget;
  final int nbCours;
  final List<int> durees;

  bool get intensif => mode == 'intensif';

  /// Le besoin dépasse le temps disponible sur les jours cochés.
  bool get surcharge => nbJours == 0 || moyenne > budget + 0.01;
}

class PrevisionExamen {
  const PrevisionExamen({
    required this.estimation,
    required this.nbSessions,
    required this.minutesPlanifiees,
    required this.minutesNonPlanifiees,
  });

  final EstimationExamen estimation;
  final int nbSessions;
  final int minutesPlanifiees;
  final int minutesNonPlanifiees;

  bool get complet => minutesNonPlanifiees == 0;
}
