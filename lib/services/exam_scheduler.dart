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
    // Les passes déjà planifiées gardent leur identifiant ; les nouvelles
    // reçoivent des numéros à la suite pour ne jamais fusionner avec elles.
    var passageSuivant = 0;
    for (final s in conservees) {
      for (final c in s.cours) {
        if (c.passage >= passageSuivant) passageSuivant = c.passage + 1;
      }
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
            passage: passageSuivant + (i ~/ blocs.length),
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
            passage: passageSuivant + 100000 + numeroRevision,
          ));
          utilise += part;
        }
        if (passages.isEmpty) {
          passages.add(_Passage(
            courseId: exam.courseIds[curseur % exam.courseIds.length],
            duree: part,
            jour: 0,
            ordreCours: 0,
            passage: passageSuivant + 100000 + numeroRevision,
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
          passage: passage.passage,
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

  /// Crédite [minutes] d'étude du cours aux blocs des sessions du planning.
  ///
  /// Seule la passe en cours (la plus ancienne passe non terminée dont la
  /// première séance est arrivée) reçoit du temps : les répétitions prévues
  /// les jours suivants restent « à faire » tant que leur jour n'est pas venu.
  /// Un bloc est marqué lu à [seuilLectureFait] % de sa durée ; l'excédent
  /// passe aux blocs suivants de la même passe, puis à la passe suivante si
  /// elle est déjà due.
  static Exam crediterEtude(
    Exam exam, {
    required String courseId,
    required double minutes,
    required int dureeCours,
    required DateTime aujourdHui,
  }) {
    if (minutes <= 0) return exam;
    final passes = _passesDuCours(exam, courseId, dureeCours);
    if (passes.isEmpty) return exam;
    final jour = dayKey(aujourdHui);
    final sessions = [
      for (final s in exam.sessions) s.copyWith(cours: [...s.cours]),
    ];
    SessionCours lire(_BlocRef ref) =>
        sessions[ref.sessionIndex].cours[ref.blocIndex];
    final touchees = <int>{};
    void ecrire(_BlocRef ref, SessionCours bloc) {
      sessions[ref.sessionIndex].cours[ref.blocIndex] = bloc;
      touchees.add(ref.sessionIndex);
    }

    var restant = minutes;
    while (restant > 1e-9) {
      _PasseCours? cible;
      for (final passe in passes) {
        if (passe.terminee(lire)) continue;
        // Les passes sont ordonnées dans le temps : si celle-ci n'est pas
        // encore arrivée, les suivantes non plus.
        if (passe.debut.compareTo(jour) > 0) break;
        cible = passe;
        break;
      }
      if (cible == null) break;
      for (final ref in cible.blocs) {
        final bloc = lire(ref);
        if (bloc.statut == 'lu') continue;
        final objectif = bloc.dureeMinutes * seuilLectureFait / 100;
        final manque = objectif - bloc.tempsLuMinutes;
        if (manque <= 1e-9) {
          ecrire(
            ref,
            bloc.copyWith(
              statut: 'lu',
              tempsLuMinutes: bloc.dureeMinutes.toDouble(),
            ),
          );
          continue;
        }
        final prendre = math.min(restant, manque);
        final temps = bloc.tempsLuMinutes + prendre;
        restant -= prendre;
        if (temps + 1e-6 >= objectif) {
          ecrire(
            ref,
            bloc.copyWith(
              statut: 'lu',
              tempsLuMinutes: bloc.dureeMinutes.toDouble(),
            ),
          );
        } else {
          ecrire(ref, bloc.copyWith(tempsLuMinutes: temps));
        }
        if (restant <= 1e-9) break;
      }
      if (!cible.terminee(lire)) break;
    }
    if (touchees.isEmpty) return exam;
    _recalculerStatuts(sessions, touchees);
    return exam.copyWith(sessions: sessions);
  }

  /// Termine d'un coup la passe en cours du cours (bouton « Marquer comme
  /// lu ») : ses blocs deviennent lus, les répétitions suivantes restent à
  /// faire.
  static Exam terminerPasseDue(
    Exam exam, {
    required String courseId,
    required int dureeCours,
    required DateTime aujourdHui,
  }) {
    final passes = _passesDuCours(exam, courseId, dureeCours);
    if (passes.isEmpty) return exam;
    final jour = dayKey(aujourdHui);
    final sessions = [
      for (final s in exam.sessions) s.copyWith(cours: [...s.cours]),
    ];
    SessionCours lire(_BlocRef ref) =>
        sessions[ref.sessionIndex].cours[ref.blocIndex];
    final touchees = <int>{};
    for (final passe in passes) {
      if (passe.terminee(lire)) continue;
      if (passe.debut.compareTo(jour) > 0) break;
      for (final ref in passe.blocs) {
        final bloc = lire(ref);
        if (bloc.statut == 'lu') continue;
        sessions[ref.sessionIndex].cours[ref.blocIndex] = bloc.copyWith(
          statut: 'lu',
          tempsLuMinutes: bloc.dureeMinutes.toDouble(),
        );
        touchees.add(ref.sessionIndex);
      }
      break;
    }
    if (touchees.isEmpty) return exam;
    _recalculerStatuts(sessions, touchees);
    return exam.copyWith(sessions: sessions);
  }

  /// Remet « à faire » les blocs des sessions à venir. Corrige les plannings
  /// où la lecture d'un cours cochait d'avance toutes ses répétitions.
  static Exam reinitialiserFutur(Exam exam, {required DateTime aujourdHui}) {
    final jour = dayKey(aujourdHui);
    var modifie = false;
    final sessions = <SessionRevision>[];
    for (final session in exam.sessions) {
      if (sessionsAnnulees.contains(session.statut) ||
          session.date.compareTo(jour) <= 0) {
        sessions.add(session);
        continue;
      }
      var change = false;
      final cours = <SessionCours>[];
      for (final c in session.cours) {
        if (c.statut == 'lu' || c.tempsLuMinutes > 0) {
          cours.add(c.copyWith(statut: 'a_faire', tempsLuMinutes: 0));
          change = true;
        } else {
          cours.add(c);
        }
      }
      if (!change) {
        sessions.add(session);
        continue;
      }
      modifie = true;
      sessions.add(session.copyWith(cours: cours, statut: 'a_faire'));
    }
    return modifie ? exam.copyWith(sessions: sessions) : exam;
  }

  static void _recalculerStatuts(
    List<SessionRevision> sessions,
    Set<int> touchees,
  ) {
    for (final index in touchees) {
      final session = sessions[index];
      final actifs = session.cours.where((c) => c.statut != 'annule').toList();
      if (actifs.isEmpty) continue;
      final tousLus = actifs.every((c) => c.statut == 'lu');
      final certains = actifs.any(
        (c) => c.statut == 'lu' || c.tempsLuMinutes > 0,
      );
      final statut = tousLus
          ? 'faite'
          : certains
              ? 'partielle'
              : 'a_faire';
      if (statut != session.statut) {
        sessions[index] = session.copyWith(statut: statut);
      }
    }
  }

  /// Regroupe les blocs du cours en passes (une lecture complète du cours),
  /// dans l'ordre chronologique. Les plannings récents portent l'identifiant
  /// de passe ; les anciens sont regroupés par durée cumulée.
  static List<_PasseCours> _passesDuCours(
    Exam exam,
    String courseId,
    int dureeCours,
  ) {
    final refs = <_BlocRef>[];
    for (var s = 0; s < exam.sessions.length; s++) {
      final session = exam.sessions[s];
      if (sessionsAnnulees.contains(session.statut)) continue;
      for (var b = 0; b < session.cours.length; b++) {
        final bloc = session.cours[b];
        if (bloc.courseId != courseId || bloc.statut == 'annule') continue;
        refs.add(_BlocRef(s, b, session));
      }
    }
    if (refs.isEmpty) return const [];
    refs.sort((a, b) {
      final parDate = a.session.date.compareTo(b.session.date);
      if (parDate != 0) return parDate;
      final blocA = a.session.cours[a.blocIndex];
      final blocB = b.session.cours[b.blocIndex];
      final parHeure = blocA.heureDebut.compareTo(blocB.heureDebut);
      if (parHeure != 0) return parHeure;
      final parNumero = a.session.numero.compareTo(b.session.numero);
      if (parNumero != 0) return parNumero;
      return blocA.ordre.compareTo(blocB.ordre);
    });
    final passes = <_PasseCours>[];
    final parPassage = <int, _PasseCours>{};
    var legacy = <_BlocRef>[];
    var legacyDuree = 0;
    void fermerLegacy() {
      if (legacy.isEmpty) return;
      passes.add(_PasseCours(legacy));
      legacy = [];
      legacyDuree = 0;
    }

    for (final ref in refs) {
      final bloc = ref.session.cours[ref.blocIndex];
      if (bloc.passage >= 0) {
        fermerLegacy();
        final existante = parPassage[bloc.passage];
        if (existante != null) {
          existante.blocs.add(ref);
        } else {
          final passe = _PasseCours([ref]);
          parPassage[bloc.passage] = passe;
          passes.add(passe);
        }
      } else if (ref.session.estRevisionGenerale) {
        fermerLegacy();
        passes.add(_PasseCours([ref]));
      } else {
        legacy.add(ref);
        legacyDuree += bloc.dureeMinutes;
        if (legacyDuree >= math.max(dureeCours, 1)) fermerLegacy();
      }
    }
    fermerLegacy();
    return passes;
  }
}

class _BlocRef {
  const _BlocRef(this.sessionIndex, this.blocIndex, this.session);

  final int sessionIndex;
  final int blocIndex;
  final SessionRevision session;
}

class _PasseCours {
  _PasseCours(this.blocs);

  final List<_BlocRef> blocs;

  String get debut => blocs.first.session.date;

  bool terminee(SessionCours Function(_BlocRef) lire) =>
      blocs.every((ref) => lire(ref).statut == 'lu');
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

  /// Identifiant de la passe : tous les blocs d'une même lecture complète du
  /// cours partagent le même.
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
