import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/services/import_service.dart';

Uint8List zipOf(Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((name, data) => archive.addFile(ArchiveFile(name, data.length, data)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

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

  test('une archive joint le fichier d\'un cours non préparé', () async {
    final manifest = jsonEncode({
      'format': 'mnemo.study',
      'version': 1,
      'source': {
        'id': 'old-source',
        'title': 'Cours scanné',
        'subject': 'Cardio',
        'text': '',
        'origin': 'pdf',
        'file': {'name': 'cardio.pdf'},
      },
      'sets': [],
    });
    final zip = zipOf({
      'cours.json': utf8.encode(manifest),
      'fichiers/old-source/cardio.pdf': [37, 80, 68, 70, 1, 2, 3],
    });
    final payload = await ImportService.parseBytes(zip);
    expect(payload.sources, hasLength(1));
    final source = payload.sources.first;
    expect(source.id, isNot('old-source'));
    expect(source.text, isEmpty);
    expect(source.fileName, 'cardio.pdf');
    expect(payload.files[source.id]!.name, 'cardio.pdf');
    expect(payload.files[source.id]!.bytes, hasLength(7));
    expect(payload.sourceIdMap['old-source'], source.id);
  });

  test('une archive de sauvegarde garde la progression', () async {
    final manifest = jsonEncode({
      'format': 'mnemo.backup',
      'version': 1,
      'sources': <Object>[],
      'exams': <Object>[],
      'sets': [
        {
          'id': 'old-set',
          'kind': 'flashcards',
          'title': 'Cardio — bases',
          'subject': 'Cardiologie',
          'cards': [cardJson(reps: 3, interval: 12)],
        },
      ],
    });
    final zip = zipOf({'sauvegarde.json': utf8.encode(manifest)});
    final payload = await ImportService.parseBytes(zip);
    expect(payload.sets.first.cards.first.reps, 3);
    expect(payload.files, isEmpty);
  });

  test('une archive sans support Memora Prime est refusée', () async {
    final zip = zipOf({
      'fichiers/old-source/cardio.pdf': [1, 2, 3],
      'notes.txt': utf8.encode('rien'),
    });
    expect(() => ImportService.parseBytes(zip), throwsA(isA<FormatException>()));
  });
}
