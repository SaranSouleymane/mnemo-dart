import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// L'ancien nom visible « Mnemo » plaçait les données dans
/// `%APPDATA%\com.souleymane\Mnemo` ; « Memora Prime » utilise
/// `%APPDATA%\com.souleymane\Memora Prime`. Au premier lancement de la
/// nouvelle version, la base et les préférences de l'ancien dossier sont
/// recopiées si le nouveau profil est vide. L'ancien dossier n'est jamais
/// modifié ni supprimé.
Future<void> migrerDonneesWindows() async {
  if (!Platform.isWindows) return;
  final cible = await getApplicationSupportDirectory();
  final cibleDb = File(p.join(cible.path, 'mnemo.db'));
  final ciblePrefs = File(p.join(cible.path, 'shared_preferences.json'));
  final dbVide = !_rempli(cibleDb, 64);
  final prefsVides = !_rempli(ciblePrefs, 4);
  if (!dbVide && !prefsVides) return;
  final ancien = Directory(p.join(p.dirname(cible.path), 'Mnemo'));
  if (!ancien.existsSync()) return;
  final ancienDb = File(p.join(ancien.path, 'mnemo.db'));
  final ancienPrefs = File(p.join(ancien.path, 'shared_preferences.json'));
  if (dbVide && _rempli(ancienDb, 64)) {
    await cible.create(recursive: true);
    await ancienDb.copy(cibleDb.path);
  }
  if (prefsVides && _rempli(ancienPrefs, 4)) {
    await cible.create(recursive: true);
    await ancienPrefs.copy(ciblePrefs.path);
  }
}

bool _rempli(File fichier, int tailleMin) =>
    fichier.existsSync() && fichier.lengthSync() > tailleMin;
