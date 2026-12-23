import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/session_progress.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/session_resume.dart';
import 'package:mnemo_app/state/app_state.dart';

StudySet _set({
  String id = 'set-1',
  String? sourceId,
  String subject = 'Général',
  List<FlashcardItem> cards = const [],
  List<QuizItem> questions = const [],
  List<QuizAttempt> attempts = const [],
}) {
  final now = DateTime(2026, 11, 9);
  return StudySet(
    id: id,
    kind: questions.isEmpty ? StudyKind.flashcards : StudyKind.quiz,
    title: 'Support',
    subject: subject,
    sourceId: sourceId,
    createdAt: now,
    updatedAt: now,
    cards: cards,
    questions: questions,
    attempts: attempts,
  );
}

FlashcardItem _card(String id) => FlashcardItem(
      id: id,
      front: 'Question $id',
      back: 'Réponse $id',
      due: DateTime(2026, 11, 9),
    );

QuizItem _question(String id, {int options = 4}) => QuizItem(
      id: id,
      type: 'unique',
      question: 'Question $id ?',
      options: [for (var index = 0; index < options; index++) 'Option $index'],
      correct: const [0],
    );

void main() {
  test('une ancienne tentative QCM reste complète', () {
    final attempt = QuizAttempt.fromMap({
      'date': '2026-11-08T10:00:00.000Z',
      'score': 7,
      'total': 10,
    });
    expect(attempt.completed, isTrue);
    expect(attempt.answered, 10);
    expect(attempt.ratio, 0.7);
  });

  test('une tentative partielle est conservée sans devenir un record', () {
    final set = _set(
      questions: [_question('q1'), _question('q2')],
      attempts: [
        QuizAttempt(date: DateTime(2026, 11, 8), score: 4, total: 10),
        QuizAttempt(
          date: DateTime(2026, 11, 9),
          score: 6,
          total: 10,
          answered: 8,
          completed: false,
        ),
      ],
    );
    expect(set.lastAttempt!.completed, isFalse);
    expect(set.lastAttempt!.correctness, 0.75);
    expect(set.bestAttempt!.score, 4);
    expect(set.bestAttempt!.completed, isTrue);
  });

  test('une progression de flashcards fait un aller-retour complet', () {
    final progress = SessionProgress(
      setId: 'set-1',
      kind: 'flashcards',
      position: 12,
      total: 20,
      updatedAt: DateTime(2026, 11, 9, 18, 30),
      queue: const ['c1', 'c2', 'c3'],
      grades: const {'good': 8, 'again': 4},
    );
    final restored = SessionProgress.fromMap(progress.toMap());
    expect(restored.setId, 'set-1');
    expect(restored.position, 12);
    expect(restored.total, 20);
    expect(restored.queue, ['c1', 'c2', 'c3']);
    expect(restored.grades['good'], 8);
    expect(restored.updatedAt, DateTime(2026, 11, 9, 18, 30));
  });

  test('une progression de QCM redevient utilisable à la bonne question', () {
    final progress = SessionProgress(
      setId: 'set-1',
      kind: 'quiz',
      position: 2,
      total: 5,
      score: 1,
      selected: const [3],
      validated: false,
      updatedAt: DateTime(2026, 11, 9),
    );
    final restored = SessionProgress.fromMap(progress.toMap());
    expect(restored.isQuiz, isTrue);
    expect(restored.selected, [3]);
    expect(restored.answered, 2);
  });

  test('la reprise des cartes ignore celles supprimées depuis', () {
    final set = _set(cards: [_card('c1'), _card('c2'), _card('c3')]);
    final progress = SessionProgress(
      setId: set.id,
      kind: 'flashcards',
      position: 2,
      total: 3,
      queue: const ['c1', 'c2', 'c3', 'supprimée'],
      updatedAt: DateTime(2026, 11, 9),
    );
    final restored = restoreFlashQueue(set, progress);
    expect(restored.cardIds, ['c1', 'c2', 'c3']);
    expect(restored.position, 2);
    expect(restored.usable, isTrue);
  });

  test('une session sans carte notée ne propose pas de reprise', () {
    final set = _set(cards: [_card('c1')]);
    final progress = SessionProgress(
      setId: set.id,
      kind: 'flashcards',
      position: 0,
      total: 1,
      queue: const ['c1'],
      updatedAt: DateTime(2026, 11, 9),
    );
    expect(restoreFlashQueue(set, progress).usable, isFalse);
  });

  test('un QCM regénéré ramène la reprise dans les bornes', () {
    final set = _set(questions: [_question('q1', options: 2), _question('q2', options: 2)]);
    final progress = SessionProgress(
      setId: set.id,
      kind: 'quiz',
      position: 9,
      total: 12,
      score: 7,
      selected: const [5, 1],
      validated: true,
      updatedAt: DateTime(2026, 11, 9),
    );
    final state = restoreQuizState(progress, set.questions);
    expect(state.index, 1);
    expect(state.score, 2);
    expect(state.selected, {1});
    expect(state.usable, isTrue);
  });

  test('changer la matière du cours met à jour ses supports', () {
    final sets = [
      _set(id: 'a', sourceId: 'cours-1', subject: 'Général'),
      _set(id: 'b', sourceId: 'cours-1', subject: 'Anatomie'),
      _set(id: 'c', sourceId: 'cours-2', subject: 'Général'),
      _set(id: 'd', subject: 'Général'),
    ];
    final updated = AppState.retagSourceSets(sets, 'cours-1', 'Anatomie');
    expect(updated[0].subject, 'Anatomie');
    expect(updated[1].subject, 'Anatomie');
    expect(updated[2].subject, 'Général');
    expect(updated[3].subject, 'Général');
    expect(updated[2], same(sets[2]));
    expect(updated[3], same(sets[3]));
  });
}
