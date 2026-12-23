import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/services/import_service.dart';

Map<String, Object?> cardJson({int reps = 0, int interval = 0}) => {
      'id': 'old-card',
      'front': 'Question',
      'back': 'Réponse',
      'due': DateTime(2025, 1, 1).toUtc().toIso8601String(),
      'reps': reps,
      'intervalDays': interval,
    };

String studyJson({required bool backup}) => jsonEncode({
      'format': backup ? 'mnemo.backup' : 'mnemo.study',
      'version': 1,
      'source': {
        'id': 'old-source',
        'title': 'Cours de cardio',
        'subject': 'Cardiologie',
        'text': 'Le cœur est un muscle creux qui propulse le sang dans la circulation.',
        'origin': 'pdf',
      },
      'sets': [
        {
          'id': 'old-set',
          'kind': 'flashcards',
          'title': 'Cardio — bases',
          'subject': 'Cardiologie',
          'sourceId': 'old-source',
          'difficulty': 'moyen',
          'cards': [cardJson(reps: 3, interval: backup ? 12 : 0)],
        },
      ],
    });

void main() {
  test('un partage remappe la source et repart avec des cartes neuves', () {
    final payload = ImportService.parse(studyJson(backup: false));
    expect(payload.sources, hasLength(1));
    expect(payload.sets, hasLength(1));
    final set = payload.sets.first;
    expect(set.id, isNot('old-set'));
    expect(set.sourceId, payload.sources.first.id);
    expect(set.cards.first.id, isNot('old-card'));
    expect(set.cards.first.reps, 0);
    expect(set.cards.first.intervalDays, 0);
    expect(set.cards.first.due.isAfter(DateTime.now().subtract(const Duration(minutes: 2))), isTrue);
  });

  test('une sauvegarde conserve la progression', () {
    final payload = ImportService.parse(studyJson(backup: true));
    final card = payload.sets.first.cards.first;
    expect(card.reps, 3);
    expect(card.intervalDays, 12);
  });

  test('un JSON invalide est refusé avec un message clair', () {
    expect(() => ImportService.parse('pas du json'), throwsA(isA<FormatException>()));
    expect(
      () => ImportService.parse('{"format":"autre"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('un tableau de supports est accepté', () {
    final text = jsonEncode([
      {
        'kind': 'quiz',
        'title': 'QCM',
        'subject': 'Cardio',
        'questions': [
          {
            'type': 'unique',
            'question': 'Quel est le rôle du cœur ?',
            'options': ['Pomper le sang', 'Digérer'],
            'correct': [0],
          },
        ],
      }
    ]);
    final payload = ImportService.parse(text);
    expect(payload.sets, hasLength(1));
    expect(payload.sets.first.questions, hasLength(1));
  });
}
