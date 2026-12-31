import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/source.dart';
import 'package:mnemo_app/services/source_scope.dart';

const _parts = [
  SourcePart(index: 1, label: 'Page 1', text: 'Première page.'),
  SourcePart(index: 2, label: 'Page 2', text: 'Deuxième page.'),
  SourcePart(index: 3, label: 'Page 3', text: ''),
  SourcePart(index: 4, label: 'Page 4', text: 'Quatrième page.'),
];

void main() {
  test('tout le cours concatène les pages non vides', () {
    expect(
      SourceScope.composeText(_parts, null),
      'Première page.\n\nDeuxième page.\n\nQuatrième page.',
    );
  });

  test('une sélection ne transmet que les pages cochées', () {
    expect(
      SourceScope.composeText(_parts, {2, 4}),
      'Deuxième page.\n\nQuatrième page.',
    );
    expect(SourceScope.charCount(_parts, {2, 4}), 14 + 15 + 2);
  });

  test('une page vide n\'est jamais comptée', () {
    expect(SourceScope.composeText(_parts, {3}), '');
    expect(SourceScope.selected(_parts, {3}), isEmpty);
  });

  test('une sélection complète revient à « tout le cours »', () {
    expect(SourceScope.normalized(_parts, {1, 2, 3, 4}), isNull);
    expect(SourceScope.normalized(_parts, {1, 2}), {1, 2});
  });

  test('le résumé reste lisible', () {
    expect(
      SourceScope.describe(parts: _parts, selection: null, kind: 'page'),
      'Tout le cours (3 pages)',
    );
    expect(
      SourceScope.describe(parts: _parts, selection: {1}, kind: 'page'),
      '1 page sur 3',
    );
    expect(
      SourceScope.describe(parts: _parts, selection: {1, 2}, kind: 'page'),
      '2 pages sur 3',
    );
  });

  test('le seuil de garde-fou est à 30 parties', () {
    expect(SourceScope.isLarge(30), isFalse);
    expect(SourceScope.isLarge(31), isTrue);
  });

  test('un cache d\'ancienne version est repéré pour être reconstruit', () {
    const legacy = [
      SourcePart(index: 1, label: 'Document entier', text: 'Cours complet.'),
    ];
    final now = DateTime(2026, 12, 28);
    final prepared = SourceDoc(
      id: 'source-1',
      title: 'Cours',
      subject: 'Biologie',
      text: 'Cours complet.',
      origin: 'pdf',
      createdAt: now,
      updatedAt: now,
      filePath: 'cours.pdf',
    );
    expect(SourceScope.isLegacy(legacy), isTrue);
    expect(SourceScope.isLegacy(_parts), isFalse);
    expect(SourceScope.needsRebuild(prepared, legacy), isTrue);
    expect(SourceScope.needsRebuild(prepared, const []), isTrue);
    expect(SourceScope.needsRebuild(prepared, _parts), isFalse);

    final notPrepared = SourceDoc(
      id: 'source-2',
      title: 'Cours',
      subject: 'Biologie',
      text: '',
      origin: 'pdf',
      createdAt: now,
      updatedAt: now,
    );
    expect(SourceScope.needsRebuild(notPrepared, const []), isFalse);
  });

  test('le compteur inclut les séparateurs comme le texte envoyé', () {
    expect(
      SourceScope.charCount(_parts, null),
      SourceScope.composeText(_parts, null).length,
    );
    expect(SourceScope.charCount(_parts, {1}), 'Première page.'.length);
  });

  test('une sélection de plus de 500 000 caractères est bornée', () {
    final grosses = [
      for (var index = 1; index <= 4; index++)
        SourcePart(index: index, label: 'Page $index', text: 'a' * 200000),
    ];
    expect(SourceScope.isVolumineux(grosses), isTrue);
    expect(SourceScope.isVolumineux(_parts), isFalse);
    final retenues = SourceScope.dansLaLimite(grosses);
    expect(retenues, {1, 2});
    expect(
      SourceScope.charCount(grosses, retenues),
      lessThanOrEqualTo(SourceScope.maxCaracteres),
    );
    expect(SourceScope.peutAjouter(grosses, retenues, 3), isFalse);
    expect(SourceScope.peutAjouter(grosses, {1}, 2), isTrue);
    expect(SourceScope.dansLaLimite(grosses, parmi: {1, 2, 3}), {1, 2});
    expect(SourceScope.dansLaLimite(_parts, parmi: {2, 4}), {2, 4});
  });
}
