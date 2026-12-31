import 'common.dart';
import 'source.dart';

enum StudyKind { summary, fiche, flashcards, quiz, exercises }

/// Taille maximale d'un paquet de flashcards.
const int maxCartesParPaquet = 30;

StudyKind studyKindFrom(String? value) {
  return StudyKind.values.firstWhere(
    (kind) => kind.name == value,
    orElse: () => StudyKind.flashcards,
  );
}

class FlashcardItem {
  const FlashcardItem({
    required this.id,
    required this.front,
    required this.back,
    required this.due,
    this.hint,
    this.ease = 2.5,
    this.intervalDays = 0,
    this.reps = 0,
    this.lapses = 0,
    this.lastReviewed,
    this.suspended = false,
    this.figurePath,
  });

  final String id;
  final String front;
  final String back;
  final String? hint;
  final String? figurePath;
  final DateTime due;
  final double ease;
  final int intervalDays;
  final int reps;
  final int lapses;
  final DateTime? lastReviewed;
  final bool suspended;

  bool isDueAt(DateTime now) => !suspended && !due.isAfter(now);
  bool get mastered => intervalDays >= 21;

  FlashcardItem copyWith({
    DateTime? due,
    double? ease,
    int? intervalDays,
    int? reps,
    int? lapses,
    DateTime? lastReviewed,
    bool? suspended,
  }) {
    return FlashcardItem(
      id: id,
      front: front,
      back: back,
      hint: hint,
      figurePath: figurePath,
      due: due ?? this.due,
      ease: ease ?? this.ease,
      intervalDays: intervalDays ?? this.intervalDays,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      lastReviewed: lastReviewed ?? this.lastReviewed,
      suspended: suspended ?? this.suspended,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'front': front,
    'back': back,
    'hint': hint,
    'figurePath': figurePath,
    'due': toIso(due),
    'ease': ease,
    'intervalDays': intervalDays,
    'reps': reps,
    'lapses': lapses,
    'lastReviewed': lastReviewed == null ? null : toIso(lastReviewed!),
    'suspended': suspended,
  };

  factory FlashcardItem.fromMap(Map<String, Object?> map) {
    return FlashcardItem(
      id: (map['id'] ?? '').toString(),
      front: (map['front'] ?? '').toString(),
      back: (map['back'] ?? '').toString(),
      hint: map['hint']?.toString(),
      figurePath: map['figurePath']?.toString(),
      due: parseIso(map['due']),
      ease: asDouble(map['ease'], 2.5),
      intervalDays: asInt(map['intervalDays']),
      reps: asInt(map['reps']),
      lapses: asInt(map['lapses']),
      lastReviewed: parseIsoOrNull(map['lastReviewed']),
      suspended: asBool(map['suspended']),
    );
  }
}

class QuizItem {
  const QuizItem({
    required this.id,
    required this.type,
    required this.question,
    required this.options,
    required this.correct,
    this.explanation = '',
    this.difficulty = 'moyen',
  });

  final String id;
  final String type; // unique, multiple, vrai_faux
  final String question;
  final List<String> options;
  final List<int> correct;
  final String explanation;
  final String difficulty;

  bool isCorrect(Set<int> selected) {
    if (selected.length != correct.length) return false;
    for (final index in correct) {
      if (!selected.contains(index)) return false;
    }
    return true;
  }

  String get typeLabel => switch (type) {
    'multiple' => 'Choix multiple',
    'vrai_faux' => 'Vrai / Faux',
    _ => 'Choix unique',
  };

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type,
    'question': question,
    'options': options,
    'correct': correct,
    'explanation': explanation,
    'difficulty': difficulty,
  };

  factory QuizItem.fromMap(Map<String, Object?> map) {
    return QuizItem(
      id: (map['id'] ?? '').toString(),
      type: (map['type'] ?? 'unique').toString(),
      question: (map['question'] ?? '').toString(),
      options: asStringList(map['options']),
      correct: asIntList(map['correct']),
      explanation: (map['explanation'] ?? '').toString(),
      difficulty: (map['difficulty'] ?? 'moyen').toString(),
    );
  }
}

class ExerciseItem {
  const ExerciseItem({
    required this.id,
    required this.question,
    required this.answer,
    this.difficulty = 'moyen',
    this.figurePath,
  });

  final String id;
  final String question;
  final String answer;
  final String difficulty;
  final String? figurePath;

  Map<String, Object?> toMap() => {
    'id': id,
    'question': question,
    'answer': answer,
    'difficulty': difficulty,
    'figurePath': figurePath,
  };

  factory ExerciseItem.fromMap(Map<String, Object?> map) {
    return ExerciseItem(
      id: (map['id'] ?? '').toString(),
      question: (map['question'] ?? '').toString(),
      answer: (map['answer'] ?? '').toString(),
      difficulty: (map['difficulty'] ?? 'moyen').toString(),
      figurePath: map['figurePath']?.toString(),
    );
  }
}

class QuizAttempt {
  const QuizAttempt({
    required this.date,
    required this.score,
    required this.total,
    int? answered,
    this.completed = true,
  }) : answered = answered ?? total;

  final DateTime date;
  final int score;
  final int total;

  /// Nombre de questions réellement répondues : inférieur à [total] quand le
  /// QCM a été quitté en cours de route.
  final int answered;
  final bool completed;

  double get ratio => total == 0 ? 0 : score / total;

  /// Réussite sur les seules questions répondues, valable aussi pour une
  /// tentative interrompue.
  double get correctness => answered == 0 ? 0 : score / answered;

  Map<String, Object?> toMap() => {
    'date': toIso(date),
    'score': score,
    'total': total,
    'answered': answered,
    'completed': completed,
  };

  factory QuizAttempt.fromMap(Map<String, Object?> map) {
    final total = asInt(map['total']);
    return QuizAttempt(
      date: parseIso(map['date']),
      score: asInt(map['score']),
      total: total,
      answered: map['answered'] == null ? total : asInt(map['answered']),
      completed: asBool(map['completed'], true),
    );
  }
}

class StudySet {
  const StudySet({
    required this.id,
    required this.kind,
    required this.title,
    required this.subject,
    required this.createdAt,
    required this.updatedAt,
    this.sourceId,
    this.content,
    this.keyPoints = const [],
    this.figures = const [],
    this.cards = const [],
    this.questions = const [],
    this.exercises = const [],
    this.attempts = const [],
    this.difficulty = 'moyen',
    this.demo = false,
  });

  final String id;
  final StudyKind kind;
  final String title;
  final String subject;
  final String? sourceId;
  final String? content; // markdown pour summary/fiche
  final List<String> keyPoints;
  final List<FigureRef> figures; // schémas repris dans un résumé ou une fiche
  final List<FlashcardItem> cards;
  final List<QuizItem> questions;
  final List<ExerciseItem> exercises;
  final List<QuizAttempt> attempts;
  final String difficulty;
  final bool demo;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get itemCount => switch (kind) {
    StudyKind.flashcards => cards.length,
    StudyKind.quiz => questions.length,
    StudyKind.exercises => exercises.length,
    _ => 1,
  };

  int get dueCardsAtNow =>
      cards.where((card) => card.isDueAt(DateTime.now())).length;
  int get masteredCards => cards.where((card) => card.mastered).length;

  /// Une tentative interrompue ne peut pas servir de record : elle ne porte
  /// que sur une partie des questions.
  QuizAttempt? get bestAttempt {
    QuizAttempt? best;
    for (final attempt in attempts) {
      if (!attempt.completed) continue;
      if (best == null || attempt.ratio >= best.ratio) best = attempt;
    }
    return best;
  }

  QuizAttempt? get lastAttempt => attempts.isEmpty ? null : attempts.last;

  StudySet copyWith({
    String? title,
    String? subject,
    String? content,
    List<String>? keyPoints,
    List<FigureRef>? figures,
    List<FlashcardItem>? cards,
    List<QuizItem>? questions,
    List<ExerciseItem>? exercises,
    List<QuizAttempt>? attempts,
    DateTime? updatedAt,
  }) {
    return StudySet(
      id: id,
      kind: kind,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      sourceId: sourceId,
      content: content ?? this.content,
      keyPoints: keyPoints ?? this.keyPoints,
      figures: figures ?? this.figures,
      cards: cards ?? this.cards,
      questions: questions ?? this.questions,
      exercises: exercises ?? this.exercises,
      attempts: attempts ?? this.attempts,
      difficulty: difficulty,
      demo: demo,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'subject': subject,
    'sourceId': sourceId,
    'content': content,
    'keyPoints': keyPoints,
    'figures': figures.map((figure) => figure.toMap()).toList(),
    'cards': cards.map((card) => card.toMap()).toList(),
    'questions': questions.map((question) => question.toMap()).toList(),
    'exercises': exercises.map((exercise) => exercise.toMap()).toList(),
    'attempts': attempts.map((attempt) => attempt.toMap()).toList(),
    'difficulty': difficulty,
    'demo': demo,
    'createdAt': toIso(createdAt),
    'updatedAt': toIso(updatedAt),
  };

  factory StudySet.fromMap(Map<String, Object?> map) {
    final now = DateTime.now();
    return StudySet(
      id: (map['id'] ?? '').toString(),
      kind: studyKindFrom(map['kind']?.toString()),
      title: (map['title'] ?? 'Support sans titre').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      sourceId: map['sourceId']?.toString(),
      content: map['content']?.toString(),
      keyPoints: asStringList(map['keyPoints']),
      figures: asMapList(map['figures']).map(FigureRef.fromMap).toList(),
      cards: asMapList(map['cards']).map(FlashcardItem.fromMap).toList(),
      questions: asMapList(map['questions']).map(QuizItem.fromMap).toList(),
      exercises: asMapList(map['exercises']).map(ExerciseItem.fromMap).toList(),
      attempts: asMapList(map['attempts']).map(QuizAttempt.fromMap).toList(),
      difficulty: (map['difficulty'] ?? 'moyen').toString(),
      demo: asBool(map['demo']),
      createdAt: parseIso(map['createdAt'], fallback: now),
      updatedAt: parseIso(map['updatedAt'], fallback: now),
    );
  }
}
