import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';
import '../models/study_set.dart';

class ImportPayload {
  ImportPayload({required this.sources, required this.sets, required this.exams});

  final List<SourceDoc> sources;
  final List<StudySet> sets;
  final List<Exam> exams;

  bool get isEmpty => sources.isEmpty && sets.isEmpty && exams.isEmpty;
  int get total => sources.length + sets.length + exams.length;
}

/// Importe un partage (`mnemo.study`) ou une sauvegarde (`mnemo.backup`).
///
/// Tous les identifiants sont régénérés pour ne jamais écraser un support
/// existant. Une sauvegarde conserve la progression des cartes ; un partage
/// simple repart avec des cartes neuves.
class ImportService {
  static const Uuid _uuid = Uuid();

  static ImportPayload parse(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const FormatException('Le fichier n\'est pas un JSON valide.');
    }

    Map<String, Object?> root;
    if (decoded is List) {
      root = {'sets': decoded};
    } else if (decoded is Map) {
      root = decoded.map((key, value) => MapEntry(key.toString(), value));
    } else {
      throw const FormatException('Format de fichier non reconnu.');
    }

    final format = (root['format'] ?? '').toString();
    final preserveProgress = format == 'mnemo.backup';

    final sourceMaps = <Map<String, Object?>>[];
    final singleSource = root['source'];
    if (singleSource is Map) {
      sourceMaps.add(singleSource.map((key, value) => MapEntry(key.toString(), value)));
    }
    sourceMaps.addAll(asMapList(root['sources']));

    final sourceIdMap = <String, String>{};
    final sources = <SourceDoc>[];
    for (final map in sourceMaps) {
      final textValue = (map['text'] ?? '').toString();
      if (textValue.trim().isEmpty) continue;
      final oldId = (map['id'] ?? '').toString();
      final newId = _uuid.v4();
      if (oldId.isNotEmpty) sourceIdMap[oldId] = newId;
      final now = DateTime.now();
      sources.add(SourceDoc(
        id: newId,
        title: (map['title'] ?? 'Cours importé').toString(),
        subject: (map['subject'] ?? 'Général').toString(),
        text: textValue,
        origin: (map['origin'] ?? 'import').toString(),
        fileName: map['fileName']?.toString(),
        createdAt: now,
        updatedAt: now,
      ));
    }

    final setMaps = _extractSetMaps(root);
    final sets = <StudySet>[];
    for (final map in setMaps) {
      final parsed = _parseSet(map, sourceIdMap, preserveProgress: preserveProgress);
      if (parsed != null) sets.add(parsed);
    }

    final exams = <Exam>[];
    for (final map in asMapList(root['exams'])) {
      final title = (map['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      exams.add(Exam(
        id: _uuid.v4(),
        title: title,
        subject: (map['subject'] ?? 'Général').toString(),
        date: parseIso(map['date']),
        notes: (map['notes'] ?? '').toString(),
      ));
    }

    if (sources.isEmpty && sets.isEmpty && exams.isEmpty) {
      throw const FormatException('Aucun cours, support ou examen trouvé dans ce fichier.');
    }
    return ImportPayload(sources: sources, sets: sets, exams: exams);
  }

  static List<Map<String, Object?>> _extractSetMaps(Map<String, Object?> root) {
    final direct = asMapList(root['sets']);
    if (direct.isNotEmpty) return direct;
    if (root.containsKey('cards') || root.containsKey('questions') || root.containsKey('exercises')) {
      return [root];
    }
    if (root['set'] is Map) {
      return [Map<String, Object?>.from(root['set'] as Map)];
    }
    return const [];
  }

  static StudySet? _parseSet(
    Map<String, Object?> map,
    Map<String, String> sourceIdMap, {
    required bool preserveProgress,
  }) {
    final now = DateTime.now();
    final cards = <FlashcardItem>[];
    for (final cardMap in asMapList(map['cards'])) {
      final front = (cardMap['front'] ?? '').toString().trim();
      final back = (cardMap['back'] ?? '').toString().trim();
      if (front.isEmpty || back.isEmpty) continue;
      if (preserveProgress) {
        final parsed = FlashcardItem.fromMap(cardMap);
        cards.add(FlashcardItem(
          id: _uuid.v4(),
          front: parsed.front,
          back: parsed.back,
          hint: parsed.hint,
          due: parsed.due,
          ease: parsed.ease,
          intervalDays: parsed.intervalDays,
          reps: parsed.reps,
          lapses: parsed.lapses,
          lastReviewed: parsed.lastReviewed,
          suspended: parsed.suspended,
        ));
      } else {
        cards.add(FlashcardItem(
          id: _uuid.v4(),
          front: front,
          back: back,
          hint: cardMap['hint']?.toString(),
          due: now,
        ));
      }
    }

    final questions = <QuizItem>[];
    for (final questionMap in asMapList(map['questions'])) {
      final question = (questionMap['question'] ?? '').toString().trim();
      final options = asStringList(questionMap['options']);
      final correct = asIntList(questionMap['correct']).where((index) => index < options.length).toList();
      if (question.isEmpty || options.length < 2 || correct.isEmpty) continue;
      questions.add(QuizItem(
        id: _uuid.v4(),
        type: (questionMap['type'] ?? 'unique').toString(),
        question: question,
        options: options,
        correct: correct,
        explanation: (questionMap['explanation'] ?? '').toString(),
        difficulty: (questionMap['difficulty'] ?? 'moyen').toString(),
      ));
    }

    final exercises = <ExerciseItem>[];
    for (final exerciseMap in asMapList(map['exercises'])) {
      final question = (exerciseMap['question'] ?? '').toString().trim();
      final answer = (exerciseMap['answer'] ?? '').toString().trim();
      if (question.isEmpty || answer.isEmpty) continue;
      exercises.add(ExerciseItem(
        id: _uuid.v4(),
        question: question,
        answer: answer,
        difficulty: (exerciseMap['difficulty'] ?? 'moyen').toString(),
      ));
    }

    var kind = studyKindFrom(map['kind']?.toString());
    if (map['kind'] == null) {
      if (cards.isNotEmpty) {
        kind = StudyKind.flashcards;
      } else if (questions.isNotEmpty) {
        kind = StudyKind.quiz;
      } else if (exercises.isNotEmpty) {
        kind = StudyKind.exercises;
      } else {
        kind = StudyKind.summary;
      }
    }

    if (cards.isEmpty && questions.isEmpty && exercises.isEmpty && (map['content'] ?? '').toString().trim().isEmpty) {
      return null;
    }

    final oldSource = (map['sourceId'] ?? '').toString();
    final attempts = preserveProgress
        ? asMapList(map['attempts']).map(QuizAttempt.fromMap).toList()
        : <QuizAttempt>[];

    return StudySet(
      id: _uuid.v4(),
      kind: kind,
      title: (map['title'] ?? 'Support importé').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      sourceId: sourceIdMap[oldSource],
      content: map['content']?.toString(),
      keyPoints: asStringList(map['keyPoints']),
      cards: cards,
      questions: questions,
      exercises: exercises,
      attempts: attempts,
      difficulty: (map['difficulty'] ?? 'moyen').toString(),
      demo: asBool(map['demo']),
      createdAt: now,
      updatedAt: now,
    );
  }
}
