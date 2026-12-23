import 'dart:typed_data';

import 'stockage_commun.dart';

export 'stockage_commun.dart';

/// Le navigateur n'a pas accès au système de fichiers : l'explorateur n'y est
/// jamais proposé, les imports passent par le sélecteur de fichiers web.
const bool explorateurStockageSupported = false;

Future<bool> accesStockageAccorde() async => false;

Future<bool> demanderAccesStockage() async => false;

List<(String, String)> racinesStockage() => const [];

Future<(List<ElementStockage>, List<ElementStockage>)> listerDossier(
  String chemin, {
  required Set<String> extensions,
}) async => (const <ElementStockage>[], const <ElementStockage>[]);

Future<List<ElementStockage>> rechercherStockage(
  String racine, {
  required Set<String> extensions,
  String recherche = '',
  String periode = 'tout',
  String tri = 'nom',
  bool inverse = false,
  void Function(int trouves)? progression,
  bool Function()? arret,
}) async => const [];

Future<Uint8List?> lireFichierLocal(String chemin) async => null;
