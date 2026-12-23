import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/core/api_client.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/generation_parser.dart';

void main() {
  test('une carte hérite de la figure choisie par l\'IA', () {
    final result = GenerateResult(
      kind: StudyKind.flashcards,
      provider: 'mock',
      model: 'mock',
      data: {
        'cards': [
          {'front': 'Quelle structure ?', 'back': 'Le pylore', 'figure': 12},
          {'front': 'Sans schéma', 'back': 'Réponse'},
          {'front': 'Page inconnue', 'back': 'Réponse', 'figure': 99},
        ],
      },
    );
    final set = GenerationParser.parse(
      result: result,
      subject: 'Anatomie',
      difficulty: 'moyen',
      figurePaths: {12: '/figures/p12.jpg'},
    );
    expect(set.cards[0].figurePath, '/figures/p12.jpg');
    expect(set.cards[1].figurePath, isNull);
    expect(set.cards[2].figurePath, isNull);
  });

  test('une question de QCM conserve sa figure après sauvegarde', () {
    final item = QuizItem(
      id: 'q1',
      type: 'unique',
      question: 'Quelle structure est indiquée ?',
      options: const ['A', 'B'],
      correct: const [0],
      figurePath: '/figures/p7.jpg',
    );
    final restored = QuizItem.fromMap(item.toMap());
    expect(restored.figurePath, '/figures/p7.jpg');
  });
}
