import 'common.dart';

class StudyLog {
  const StudyLog({
    required this.id,
    required this.type,
    required this.date,
    required this.total,
    required this.correct,
    this.subject = '',
    this.minutes = 0,
  });

  final String id;
  final String type; // card, quiz, exercise
  final DateTime date;
  final int total;
  final int correct;
  final String subject;
  final int minutes;

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type,
        'date': toIso(date),
        'total': total,
        'correct': correct,
        'subject': subject,
        'minutes': minutes,
      };

  factory StudyLog.fromMap(Map<String, Object?> map) {
    return StudyLog(
      id: (map['id'] ?? '').toString(),
      type: (map['type'] ?? 'card').toString(),
      date: parseIso(map['date']),
      total: asInt(map['total']),
      correct: asInt(map['correct']),
      subject: (map['subject'] ?? '').toString(),
      minutes: asInt(map['minutes']),
    );
  }
}
