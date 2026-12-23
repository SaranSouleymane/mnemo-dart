import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:mnemo_app/services/stockage.dart';

void main() {
  group('parcours du stockage', () {
    late Directory racine;

    setUp(() async {
      racine = await Directory.systemTemp.createTemp('mnemo_stockage_');
      await File(p.join(racine.path, 'cours.pdf')).writeAsBytes([1, 2, 3]);
      await File(p.join(racine.path, 'notes.TXT')).writeAsString('texte');
      await File(p.join(racine.path, 'photo.jpg')).writeAsBytes([0]);
      final sous = Directory(p.join(racine.path, 'Anatomie'));
      await sous.create();
      await File(p.join(sous.path, 'coeur.docx')).writeAsBytes([4, 5]);
      final cache = Directory(p.join(racine.path, '.cache'));
      await cache.create();
      await File(p.join(cache.path, 'ignoree.pdf')).writeAsBytes([6]);
    });

    tearDown(() async {
      if (racine.existsSync()) await racine.delete(recursive: true);
    });

    test('le dossier liste les sous-dossiers et filtre les extensions', () async {
      final (dossiers, fichiers) = await listerDossier(
        racine.path,
        extensions: extensionsCours,
      );
      expect(dossiers.map((d) => d.nom), ['Anatomie']);
      expect(fichiers.map((f) => f.nom).toSet(), {'cours.pdf', 'notes.TXT'});
      expect(fichiers.firstWhere((f) => f.nom == 'notes.TXT').extension, '.txt');
    });

    test('la recherche couvre les sous-dossiers et respecte le filtre', () async {
      final resultats = await rechercherStockage(
        racine.path,
        extensions: extensionsCours,
      );
      expect(
        resultats.map((f) => f.nom).toSet(),
        {'cours.pdf', 'notes.TXT', 'coeur.docx'},
      );
      final pdf = await rechercherStockage(
        racine.path,
        extensions: {'.pdf'},
        recherche: 'coeur',
      );
      expect(pdf, isEmpty);
      final docx = await rechercherStockage(
        racine.path,
        extensions: extensionsCours,
        recherche: 'coeur',
      );
      expect(docx.single.nom, 'coeur.docx');
    });

    test('le filtre par periode ecarte les anciens fichiers', () {
      final ancien = ElementStockage(
        chemin: '/x/vieux.pdf',
        nom: 'vieux.pdf',
        taille: 10,
        estDossier: false,
        modifie: DateTime.now().subtract(const Duration(days: 40)),
      );
      final recent = ElementStockage(
        chemin: '/x/recent.pdf',
        nom: 'recent.pdf',
        taille: 10,
        estDossier: false,
        modifie: DateTime.now(),
      );
      final gardes = filtrerStockage(
        [ancien, recent],
        extensions: extensionsCours,
        periode: 'mois',
      );
      expect(gardes.map((e) => e.nom), ['recent.pdf']);
    });

    test('le tri par nom est insensible a la casse', () {
      const elements = [
        ElementStockage(chemin: '/b', nom: 'Beta.pdf', taille: 2, estDossier: false),
        ElementStockage(chemin: '/a', nom: 'alpha.pdf', taille: 1, estDossier: false),
      ];
      final tries = trierStockage(elements);
      expect(tries.map((e) => e.nom), ['alpha.pdf', 'Beta.pdf']);
    });

    test('le fil d Ariane part de la racine', () {
      final fil = filArianeStockage(
        racine.path,
        p.join(racine.path, 'Anatomie'),
      );
      expect(fil.length, 2);
      expect(fil.last.$1, 'Anatomie');
      expect(fil.last.$2, p.join(racine.path, 'Anatomie'));
    });

    test('l import JSON ne propose que les fichiers .json', () async {
      await File(p.join(racine.path, 'sauvegarde.json')).writeAsString('{}');
      final (dossiers, fichiers) = await listerDossier(
        racine.path,
        extensions: extensionsJson,
      );
      expect(dossiers.map((d) => d.nom), ['Anatomie']);
      expect(fichiers.map((f) => f.nom), ['sauvegarde.json']);
    });
  });
}
