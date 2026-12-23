import 'common.dart';

class Exam {
  const Exam({
    required this.id,
    required this.title,
    required this.subject,
    required this.date,
    this.notes = '',
  });

  final String id;
  final String title;
  final String subject;
  final DateTime date; // date seule, heure locale
  final String notes;

  int get daysLeft => daysBetween(DateTime.now(), date);

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'subject': subject,
        'date': toIso(date),
        'notes': notes,
      };

  factory Exam.fromMap(Map<String, Object?> map) {
    return Exam(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Examen').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      date: parseIso(map['date']),
      notes: (map['notes'] ?? '').toString(),
    );
  }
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
