import 'common.dart';

/// État d'une session laissée en cours, pour la reprendre plus tard.
///
/// Les flashcards enregistrent leur file ordonnée et la position atteinte ;
/// les QCM enregistrent l'indice, le score et la réponse en cours.
class SessionProgress {
  const SessionProgress({
    required this.setId,
    required this.kind,
    required this.position,
    required this.total,
    required this.updatedAt,
    this.queue = const [],
    this.grades = const {},
    this.score = 0,
    this.selected = const [],
    this.validated = false,
  });

  final String setId;
  final String kind; // flashcards | quiz
  final int position;
  final int total;
  final List<String> queue;
  final Map<String, int> grades;
  final int score;
  final List<int> selected;
  final bool validated;
  final DateTime updatedAt;

  bool get isQuiz => kind == 'quiz';

  /// Questions déjà traitées dans un QCM (la question affichée compte dès
  /// qu'elle a été validée).
  int get answered => (position + (validated ? 1 : 0)).clamp(0, total);

  Map<String, Object?> toMap() => {
    'setId': setId,
    'kind': kind,
    'position': position,
    'total': total,
    'queue': queue,
    'grades': grades,
    'score': score,
    'selected': selected,
    'validated': validated,
    'updatedAt': toIso(updatedAt),
  };

  factory SessionProgress.fromMap(Map<String, Object?> map) {
    final rawGrades = map['grades'];
    return SessionProgress(
      setId: (map['setId'] ?? '').toString(),
      kind: (map['kind'] ?? 'quiz').toString(),
      position: asInt(map['position']),
      total: asInt(map['total']),
      queue: asStringList(map['queue']),
      grades: rawGrades is Map
          ? {
              for (final entry in rawGrades.entries)
                entry.key.toString(): asInt(entry.value),
            }
          : const {},
      score: asInt(map['score']),
      selected: asIntList(map['selected']),
      validated: asBool(map['validated']),
      updatedAt: parseIso(map['updatedAt']),
    );
  }
}
