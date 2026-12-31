import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/chunked_generation.dart';

String paragraphes(int nombre) => List.generate(
      nombre,
      (index) => 'Paragraphe $index. ' * 40,
    ).join('\n\n');

void main() {
  group('decouper', () {
    test('un cours court reste en un seul lot', () {
      final texte = paragraphes(20);
      expect(ChunkedGeneration.decouper(texte), hasLength(1));
      expect(ChunkedGeneration.necessaire(texte), isFalse);
    });

    test('un cours de 340 pages tient en 10 lots sans perte', () {
      final texte = paragraphes(600);
      expect(ChunkedGeneration.necessaire(texte), isTrue);
      final lots = ChunkedGeneration.decouper(texte);
      expect(lots.length, lessThanOrEqualTo(ChunkedGeneration.lotsMax));
      expect(lots.length, greaterThan(1));
      for (final lot in lots) {
        expect(lot.length, lessThanOrEqualTo(58000));
      }
      final reconstitue = lots.join().replaceAll(RegExp(r'\s'), '');
      expect(reconstitue, texte.replaceAll(RegExp(r'\s'), ''));
    });

    test('des paragraphes très longs restent complets sous la limite par requête', () {
      final texte = List.generate(
        17,
        (index) => 'Bloc $index. ${'x' * 29000}',
      ).join('\n\n');
      expect(texte.length, lessThanOrEqualTo(ChunkedGeneration.maxCaracteres));
      expect(texte.length, greaterThan(480000));
      final lots = ChunkedGeneration.decouper(texte);
      expect(lots.length, lessThanOrEqualTo(ChunkedGeneration.lotsMax));
      expect(lots.length, greaterThan(1));
      for (final lot in lots) {
        expect(lot.length, lessThanOrEqualTo(ChunkedGeneration.maxParRequete));
      }
      final reconstitue = lots.join().replaceAll(RegExp(r'\s'), '');
      expect(reconstitue, texte.replaceAll(RegExp(r'\s'), ''));
    });
  });

  group('fusionner', () {
    test('flashcards : dédoublonne et répartit les éléments', () {
      final parties = [
        {
          'cards': [
            {'front': 'A', 'back': '1'},
            {'front': 'B', 'back': '2'},
          ],
        },
        {
          'cards': [
            {'front': 'a ', 'back': 'doublon'},
            {'front': 'C', 'back': '3'},
            {'front': 'D', 'back': '4'},
          ],
        },
      ];
      final fusion = ChunkedGeneration.fusionner(
        kind: StudyKind.flashcards,
        parties: parties,
        count: 3,
      );
      final cartes = fusion['cards'] as List;
      expect(cartes, hasLength(3));
      expect(cartes.map((carte) => (carte as Map)['front']), containsAll(['A', 'C', 'D']));
    });

    test('résumé : conserve les parties avec un séparateur', () {
      final fusion = ChunkedGeneration.fusionner(
        kind: StudyKind.summary,
        parties: [
          {'title': 'Biologie cellulaire', 'content_markdown': 'Première partie', 'key_points': ['Point 1']},
          {'title': 'Biologie cellulaire', 'content_markdown': 'Seconde partie', 'key_points': ['point 1 ', 'Point 2']},
        ],
        count: 10,
      );
      expect(fusion['title'], 'Biologie cellulaire');
      expect(fusion['content_markdown'], 'Première partie\n\n---\n\nSeconde partie');
      expect(fusion['key_points'], ['Point 1', 'Point 2']);
    });

    test('fiche : assemble les sections de chaque lot', () {
      final fusion = ChunkedGeneration.fusionner(
        kind: StudyKind.fiche,
        parties: [
          {
            'title': 'Fiche',
            'sections': [
              {'heading': 'Noyau', 'bullets': ['Enveloppe']},
            ],
            'mnemonics': ['NOPE'],
          },
          {
            'sections': [
              {'heading': 'Mitochondrie', 'bullets': ['ATP']},
            ],
            'mnemonics': ['nope'],
          },
        ],
        count: 10,
      );
      expect((fusion['sections'] as List), hasLength(2));
      expect(fusion['mnemonics'], ['NOPE']);
    });
  });
}
