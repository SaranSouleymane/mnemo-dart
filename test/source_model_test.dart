import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/source.dart';

SourceDoc _source({
  String text = '',
  String partsKind = '',
  int partsTotal = 0,
  List<int> selectedParts = const [],
}) {
  final now = DateTime(2026, 11, 21);
  return SourceDoc(
    id: 'cours-1',
    title: 'Néphrologie',
    subject: 'Néphrologie',
    text: text,
    origin: 'pdf',
    fileName: 'cours.pdf',
    filePath: '/app/sources/cours-1/cours.pdf',
    partsKind: partsKind,
    partsTotal: partsTotal,
    selectedParts: selectedParts,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('un cours copié sans texte attend sa préparation', () {
    final source = _source();
    expect(source.needsPreparation, isTrue);
    expect(source.characters, 0);

    final prepared = source.copyWith(
      text: 'Page 1',
      partsKind: 'page',
      partsTotal: 3,
      selectedParts: const [1, 3],
    );
    expect(prepared.needsPreparation, isFalse);
    expect(prepared.partsKind, 'page');
    expect(prepared.partsTotal, 3);
    expect(prepared.selectedParts, const [1, 3]);
  });

  test('les parties et la sélection survivent au stockage local', () {
    final part = SourcePart(index: 2, label: 'Page 2', text: 'Hémodialyse');
    final restoredPart = SourcePart.fromMap(part.toMap());
    expect(restoredPart.index, 2);
    expect(restoredPart.label, 'Page 2');
    expect(restoredPart.text, 'Hémodialyse');

    final restored = SourceDoc.fromMap(
      _source(text: 'Page 1\n\nPage 2', partsKind: 'page', partsTotal: 2, selectedParts: const [2]).toMap(),
    );
    expect(restored.needsPreparation, isFalse);
    expect(restored.partsKind, 'page');
    expect(restored.partsTotal, 2);
    expect(restored.selectedParts, const [2]);
  });

  test('une ancienne sauvegarde sans parties reste lisible', () {
    final restored = SourceDoc.fromMap({
      'id': 'ancien',
      'title': 'Ancien cours',
      'subject': 'Général',
      'text': 'Texte déjà extrait.',
      'origin': 'txt',
    });
    expect(restored.text, 'Texte déjà extrait.');
    expect(restored.partsKind, '');
    expect(restored.partsTotal, 0);
    expect(restored.selectedParts, isEmpty);
    expect(restored.needsPreparation, isFalse);
  });
}
