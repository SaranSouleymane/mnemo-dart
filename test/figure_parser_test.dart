import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/core/api_client.dart';
import 'package:mnemo_app/models/source.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/generation_parser.dart';

const FigureRef p12 = FigureRef(page: 12, caption: 'Figure 1', path: '/figures/p12.jpg');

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
      figures: {12: p12},
    );
    expect(set.cards[0].figurePath, '/figures/p12.jpg');
    expect(set.cards[1].figurePath, isNull);
    expect(set.cards[2].figurePath, isNull);
  });

  test('un QCM ignore la figure envoyée par l\'IA', () {
    final result = GenerateResult(
      kind: StudyKind.quiz,
      provider: 'mock',
      model: 'mock',
      data: {
        'questions': [
          {
            'type': 'unique',
            'question': 'Quelle structure est indiquée ?',
            'options': ['A', 'B'],
            'correct': [0],
            'figure': 12,
          },
        ],
      },
    );
    final set = GenerationParser.parse(
      result: result,
      subject: 'Anatomie',
      difficulty: 'moyen',
      figures: {12: p12},
    );
    expect(set.questions.single.toMap().containsKey('figurePath'), isFalse);
  });

  test('un exercice hérite de la figure choisie par l\'IA', () {
    final result = GenerateResult(
      kind: StudyKind.exercises,
      provider: 'mock',
      model: 'mock',
      data: {
        'exercises': [
          {'question': 'Explique le schéma.', 'answer': 'Correction.', 'figure': 12},
          {'question': 'Sans schéma.', 'answer': 'Correction.'},
        ],
      },
    );
    final set = GenerationParser.parse(
      result: result,
      subject: 'Anatomie',
      difficulty: 'moyen',
      figures: {12: p12},
    );
    expect(set.exercises[0].figurePath, '/figures/p12.jpg');
    expect(set.exercises[1].figurePath, isNull);
  });

  test('un résumé conserve les schémas proposés et les sauvegarde', () {
    final result = GenerateResult(
      kind: StudyKind.summary,
      provider: 'mock',
      model: 'mock',
      data: {
        'title': 'Résumé',
        'content_markdown': '# Résumé',
        'key_points': ['Point'],
        'figures': [12, 99, 12],
      },
    );
    final set = GenerationParser.parse(
      result: result,
      subject: 'Anatomie',
      difficulty: 'moyen',
      figures: {12: p12},
    );
    expect(set.figures.map((figure) => figure.page), [12]);
    final restored = StudySet.fromMap(set.toMap());
    expect(restored.figures.single.path, '/figures/p12.jpg');
    expect(restored.figures.single.caption, 'Figure 1');
  });
}
