import 'dart:math' as math;

import 'common.dart';

const List<String> joursSemaine = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

String _idSession() {
  const caracteres = '0123456789abcdef';
  final aleatoire = math.Random.secure();
  return List.generate(12, (_) => caracteres[aleatoire.nextInt(16)]).join();
}

/// Un créneau d'étude d'un cours à l'intérieur d'une session de révision.
class SessionCours {
  const SessionCours({
    required this.courseId,
    required this.heureDebut,
    required this.heureFin,
    required this.dureeMinutes,
    required this.ordre,
    this.statut = 'a_faire',
    this.tempsLuMinutes = 0,
    this.dejaRepousse = false,
    this.passage = -1,
  });

  final String courseId;
  final String heureDebut;
  final String heureFin;
  final int dureeMinutes;
  final int ordre;
  final String statut; // a_faire, lu, annule
  final double tempsLuMinutes;
  final bool dejaRepousse;

  /// Passe (lecture complète du cours) à laquelle appartient ce bloc ;
  /// -1 pour un planning créé avant ce champ.
  final int passage;

  bool get estLu => statut == 'lu';

  SessionCours copyWith({
    String? heureDebut,
    String? heureFin,
    int? dureeMinutes,
    int? ordre,
    String? statut,
    double? tempsLuMinutes,
    bool? dejaRepousse,
  }) {
    return SessionCours(
      courseId: courseId,
      heureDebut: heureDebut ?? this.heureDebut,
      heureFin: heureFin ?? this.heureFin,
      dureeMinutes: dureeMinutes ?? this.dureeMinutes,
      ordre: ordre ?? this.ordre,
      statut: statut ?? this.statut,
      tempsLuMinutes: tempsLuMinutes ?? this.tempsLuMinutes,
      dejaRepousse: dejaRepousse ?? this.dejaRepousse,
      passage: passage,
    );
  }

  Map<String, Object?> toMap() => {
        'courseId': courseId,
        'heureDebut': heureDebut,
        'heureFin': heureFin,
        'dureeMinutes': dureeMinutes,
        'ordre': ordre,
        'statut': statut,
        'tempsLuMinutes': tempsLuMinutes,
        'dejaRepousse': dejaRepousse,
        'passage': passage,
      };

  factory SessionCours.fromMap(Map<String, Object?> map) => SessionCours(
        courseId: (map['courseId'] ?? '').toString(),
        heureDebut: (map['heureDebut'] ?? '18:00').toString(),
        heureFin: (map['heureFin'] ?? '18:20').toString(),
        dureeMinutes: asInt(map['dureeMinutes']),
        ordre: asInt(map['ordre']),
        statut: (map['statut'] ?? 'a_faire').toString(),
        tempsLuMinutes: asDouble(map['tempsLuMinutes']),
        dejaRepousse: asBool(map['dejaRepousse']),
        passage: asInt(map['passage'], -1),
      );
}

/// Une session de révision placée sur un jour du planning d'examen.
class SessionRevision {
  SessionRevision({
    String? id,
    required this.date,
    required this.numero,
    this.cours = const [],
    this.statut = 'a_faire',
    this.estRevisionGenerale = false,
    this.numeroRevision = 0,
    this.dateCreation,
  }) : id = id ?? _idSession();

  final String id;

  /// Jour de la session au format `yyyy-MM-dd`.
  final String date;
  final int numero;
  final List<SessionCours> cours;
  final String statut; // a_faire, partielle, faite, ratee, annulee
  final bool estRevisionGenerale;
  final int numeroRevision;
  final String? dateCreation;

  DateTime get jour => DateTime.parse(date);

  List<SessionCours> get coursActifs {
    final actifs = cours.where((c) => c.statut != 'annule').toList()
      ..sort((a, b) {
        final parHeure = a.heureDebut.compareTo(b.heureDebut);
        if (parHeure != 0) return parHeure;
        return a.ordre.compareTo(b.ordre);
      });
    return actifs;
  }

  int get dureeTotaleMinutes =>
      coursActifs.fold(0, (total, c) => total + c.dureeMinutes);

  bool get estTerminee {
    final actifs = coursActifs;
    return actifs.isNotEmpty && actifs.every((c) => c.statut == 'lu');
  }

  String get nom => estRevisionGenerale
      ? 'Révision générale ${numeroRevision <= 0 ? 1 : numeroRevision}'
      : 'Session $numero';

  (int, int)? get intervalleMinutes {
    final actifs = coursActifs;
    if (actifs.isEmpty) return null;
    final debut = actifs
        .map((c) => _minutesDe(c.heureDebut))
        .reduce(math.min);
    final fin = actifs.map((c) => _minutesDe(c.heureFin)).reduce(math.max);
    return (debut, fin);
  }

  String get intervalle {
    final actifs = coursActifs;
    if (actifs.isEmpty) return 'Sans créneau';
    final debut = actifs
        .map((c) => _minutesDe(c.heureDebut))
        .reduce(math.min);
    final fin = actifs.map((c) => _minutesDe(c.heureFin)).reduce(math.max);
    return '${_heureTexte(debut)} – ${_heureTexte(fin)}';
  }

  /// Minutes lues et minutes prévues d'après le temps d'étude crédité à
  /// chaque bloc (les répétitions non commencées restent à 0).
  (int, int) progression() {
    var lu = 0.0;
    var besoin = 0;
    for (final c in cours) {
      if (c.statut == 'annule') continue;
      besoin += c.dureeMinutes;
      if (c.statut == 'lu') {
        lu += c.dureeMinutes;
      } else {
        lu += math.min(c.dureeMinutes.toDouble(), c.tempsLuMinutes);
      }
    }
    return (lu.round(), besoin);
  }

  SessionRevision copyWith({
    List<SessionCours>? cours,
    String? statut,
  }) {
    return SessionRevision(
      id: id,
      date: date,
      numero: numero,
      cours: cours ?? this.cours,
      statut: statut ?? this.statut,
      estRevisionGenerale: estRevisionGenerale,
      numeroRevision: numeroRevision,
      dateCreation: dateCreation,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date,
        'numero': numero,
        'cours': cours.map((c) => c.toMap()).toList(),
        'statut': statut,
        'estRevisionGenerale': estRevisionGenerale,
        'numeroRevision': numeroRevision,
        'dateCreation': dateCreation,
      };

  factory SessionRevision.fromMap(Map<String, Object?> map) => SessionRevision(
        id: map['id']?.toString(),
        date: (map['date'] ?? '').toString(),
        numero: asInt(map['numero']),
        cours: asMapList(map['cours'])
            .map(SessionCours.fromMap)
            .where((c) => c.courseId.isNotEmpty)
            .toList(),
        statut: (map['statut'] ?? 'a_faire').toString(),
        estRevisionGenerale: asBool(map['estRevisionGenerale']),
        numeroRevision: asInt(map['numeroRevision']),
        dateCreation: map['dateCreation']?.toString(),
      );
}

int _minutesDe(String heure) {
  final morceaux = heure.split(':');
  if (morceaux.length < 2) return 0;
  final h = int.tryParse(morceaux[0]) ?? 0;
  final m = int.tryParse(morceaux[1]) ?? 0;
  return h * 60 + m;
}

String _heureTexte(int minutes) {
  final m = minutes % (24 * 60);
  final h = m ~/ 60;
  final r = m % 60;
  return '${h.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}

/// Examen avec son planning de sessions de révision.
///
/// Les champs historiques (`title`, `subject`, `date`, `notes`) restent :
/// `date` est le jour de l'examen. Un examen créé avant le planning par
/// sessions n'a pas `planifie` : il est migré au chargement.
class Exam {
  const Exam({
    required this.id,
    required this.title,
    required this.subject,
    required this.date,
    this.notes = '',
    this.startDate,
    this.heures = const ['18:00'],
    this.joursExclus = const [],
    this.datesExclues = const [],
    this.dailyMinutes = 30,
    this.dureeBaseMinutes = 20,
    this.courseIds = const [],
    this.sessions = const [],
    this.mode = 'normal',
    this.np = 2,
    this.espacement = false,
    this.besoinReel = 0,
    this.tempsParSession = 0,
    this.planifie = false,
  });

  final String id;
  final String title;
  final String subject;

  /// Jour de l'examen (dernier jour du planning).
  final DateTime date;
  final String notes;

  /// Premier jour de révision ; à défaut, le jour de l'examen.
  final DateTime? startDate;

  /// Heures de départ possibles des sessions (une par créneau quotidien).
  final List<String> heures;

  /// Jours de la semaine sans révision (0 = lundi … 6 = dimanche).
  final List<int> joursExclus;

  /// Dates exclues au format `yyyy-MM-dd`.
  final List<String> datesExclues;

  /// Temps d'étude réservé chaque jour de révision à ce planning.
  final int dailyMinutes;

  /// Durée de référence d'un cours sans texte estimable.
  final int dureeBaseMinutes;

  /// Cours (identifiants de [SourceDoc]) à réviser.
  final List<String> courseIds;

  final List<SessionRevision> sessions;

  /// normal, intensif.
  final String mode;
  final int np;
  final bool espacement;
  final double besoinReel;
  final double tempsParSession;

  /// Vrai pour un examen créé avec le planning par sessions.
  final bool planifie;

  DateTime get debut => startDate ?? date;

  int get daysLeft => daysBetween(DateTime.now(), date);

  List<SessionRevision> get sessionsActives =>
      sessions.where((s) => !sessionsAnnulees.contains(s.statut)).toList();

  Exam copyWith({
    String? id,
    String? title,
    String? subject,
    DateTime? date,
    String? notes,
    DateTime? startDate,
    List<String>? heures,
    List<int>? joursExclus,
    List<String>? datesExclues,
    int? dailyMinutes,
    int? dureeBaseMinutes,
    List<String>? courseIds,
    List<SessionRevision>? sessions,
    String? mode,
    int? np,
    bool? espacement,
    double? besoinReel,
    double? tempsParSession,
    bool? planifie,
  }) {
    return Exam(
      id: id ?? this.id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      date: date ?? this.date,
      notes: notes ?? this.notes,
      startDate: startDate ?? this.startDate,
      heures: heures ?? this.heures,
      joursExclus: joursExclus ?? this.joursExclus,
      datesExclues: datesExclues ?? this.datesExclues,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
      dureeBaseMinutes: dureeBaseMinutes ?? this.dureeBaseMinutes,
      courseIds: courseIds ?? this.courseIds,
      sessions: sessions ?? this.sessions,
      mode: mode ?? this.mode,
      np: np ?? this.np,
      espacement: espacement ?? this.espacement,
      besoinReel: besoinReel ?? this.besoinReel,
      tempsParSession: tempsParSession ?? this.tempsParSession,
      planifie: planifie ?? this.planifie,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'subject': subject,
        'date': toIso(date),
        'notes': notes,
        'startDate': startDate == null ? null : dayKey(startDate!),
        'heures': heures,
        'joursExclus': joursExclus,
        'datesExclues': datesExclues,
        'dailyMinutes': dailyMinutes,
        'dureeBaseMinutes': dureeBaseMinutes,
        'courseIds': courseIds,
        'sessions': sessions.map((s) => s.toMap()).toList(),
        'mode': mode,
        'np': np,
        'espacement': espacement,
        'besoinReel': besoinReel,
        'tempsParSession': tempsParSession,
        'planifie': planifie,
      };

  factory Exam.fromMap(Map<String, Object?> map) {
    final rawStart = map['startDate']?.toString() ?? '';
    final heures = asStringList(map['heures']);
    final aUnPlanning = map.containsKey('planifie') ||
        map.containsKey('courseIds') ||
        map.containsKey('sessions');
    return Exam(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Examen').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      date: parseIso(map['date']),
      notes: (map['notes'] ?? '').toString(),
      startDate: rawStart.isEmpty ? null : DateTime.tryParse(rawStart),
      heures: heures.isEmpty ? const ['18:00'] : heures,
      joursExclus: asIntList(map['joursExclus']),
      datesExclues: asStringList(map['datesExclues']),
      dailyMinutes: math.max(5, asInt(map['dailyMinutes'], 30)),
      dureeBaseMinutes: math.max(5, asInt(map['dureeBaseMinutes'], 20)),
      courseIds: asStringList(map['courseIds']),
      sessions: asMapList(map['sessions'])
          .map(SessionRevision.fromMap)
          .where((s) => s.date.isNotEmpty)
          .toList(),
      mode: (map['mode'] ?? 'normal').toString(),
      np: math.max(1, asInt(map['np'], 2)),
      espacement: asBool(map['espacement']),
      besoinReel: asDouble(map['besoinReel']),
      tempsParSession: asDouble(map['tempsParSession']),
      planifie: asBool(map['planifie'], aUnPlanning),
    );
  }
}

const List<String> sessionsAnnulees = ['annule', 'annulee'];

/// Session du planning d'un examen, avec son examen parent.
class SessionDuJour {
  const SessionDuJour({required this.exam, required this.session});

  final Exam exam;
  final SessionRevision session;
}

class PlanTask {
  const PlanTask({
    required this.id,
    required this.date,
    required this.title,
    required this.kind,
    required this.subject,
    required this.minutes,
    this.done = false,
    this.target = 0,
    this.setId,
    this.sourceId,
    this.examId,
  });

  final String id;
  final DateTime date;
  final String title;
  final String kind; // cards, revision, exam
  final String subject;
  final int minutes;
  final bool done;
  final int target; // nombre de cartes visées pour une tâche "cards"
  final String? setId;
  final String? sourceId; // cours à ouvrir pour une session d'étude
  final String? examId;

  PlanTask copyWith({bool? done}) => PlanTask(
        id: id,
        date: date,
        title: title,
        kind: kind,
        subject: subject,
        minutes: minutes,
        done: done ?? this.done,
        target: target,
        setId: setId,
        sourceId: sourceId,
        examId: examId,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': toIso(date),
        'title': title,
        'kind': kind,
        'subject': subject,
        'minutes': minutes,
        'done': done,
        'target': target,
        'setId': setId,
        'sourceId': sourceId,
        'examId': examId,
      };

  factory PlanTask.fromMap(Map<String, Object?> map) {
    return PlanTask(
      id: (map['id'] ?? '').toString(),
      date: parseIso(map['date']),
      title: (map['title'] ?? '').toString(),
      kind: (map['kind'] ?? 'revision').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      minutes: asInt(map['minutes']),
      done: asBool(map['done']),
      target: asInt(map['target']),
      setId: map['setId']?.toString(),
      sourceId: map['sourceId']?.toString(),
      examId: map['examId']?.toString(),
    );
  }
}
