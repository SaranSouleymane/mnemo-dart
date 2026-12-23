import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'stockage_commun.dart';

export 'stockage_commun.dart';

/// Parcours du stockage de l'appareil pour les imports.
///
/// Sur Android 11+, la permission « Accès à tous les fichiers »
/// (MANAGE_EXTERNAL_STORAGE) débloque Téléchargements, Documents, WhatsApp…
/// Les dossiers Android/data et Android/obb restent inaccessibles : ils ne
/// sont jamais listés. Sur bureau, le dossier personnel et ses raccourcis
/// habituels suffisent, sans permission particulière.
const bool explorateurStockageSupported = true;

const _canal = MethodChannel('mnemo/stockage');

Future<bool> accesStockageAccorde() async {
  if (!Platform.isAndroid) return true;
  try {
    return await _canal.invokeMethod<bool>('accesAccorde') ?? false;
  } catch (_) {
    return true;
  }
}

/// Ouvre l'écran Android « Autoriser la gestion de tous les fichiers ».
Future<bool> demanderAccesStockage() async {
  if (!Platform.isAndroid) return true;
  try {
    return await _canal.invokeMethod<bool>('demanderAcces') ?? false;
  } catch (_) {
    return false;
  }
}

List<(String, String)> racinesStockage() {
  if (Platform.isWindows) {
    final maison = Platform.environment['USERPROFILE'] ?? '';
    final candidats = [
      ('Dossier personnel', maison),
      ('Documents', p.join(maison, 'Documents')),
      ('Téléchargements', p.join(maison, 'Downloads')),
      ('Bureau', p.join(maison, 'Desktop')),
    ];
    return [
      for (final (libelle, chemin) in candidats)
        if (chemin.isNotEmpty && Directory(chemin).existsSync())
          (libelle, chemin),
    ];
  }
  if (!Platform.isAndroid) {
    final maison = Platform.environment['HOME'] ?? '';
    if (maison.isEmpty) return const [];
    final candidats = [
      ('Dossier personnel', maison),
      ('Documents', p.join(maison, 'Documents')),
      ('Téléchargements', p.join(maison, 'Downloads')),
      ('Bureau', p.join(maison, 'Desktop')),
    ];
    return [
      for (final (libelle, chemin) in candidats)
        if (Directory(chemin).existsSync()) (libelle, chemin),
    ];
  }
  final racines = <(String, String)>[];
  const interne = '/storage/emulated/0';
  if (Directory(interne).existsSync()) {
    racines.add(('Stockage interne', interne));
  }
  try {
    final noms = Directory('/storage').listSync(followLinks: false);
    for (final entite in noms) {
      final nom = p.basename(entite.path);
      if (nom == 'emulated' || nom == 'self') continue;
      if (entite is Directory) {
        racines.add(('Carte SD ($nom)', entite.path));
      }
    }
  } catch (_) {}
  return racines;
}

const _nomsExclus = {
  'LOST.DIR',
  r'$RECYCLE.BIN',
  'System Volume Information',
  'node_modules',
};

bool _exclu(String chemin, String nom) {
  if (nom.startsWith('.') || _nomsExclus.contains(nom)) return true;
  final normalise = chemin.replaceAll('\\', '/').toLowerCase();
  return normalise.endsWith('/android/data') ||
      normalise.endsWith('/android/obb');
}

Future<(List<ElementStockage>, List<ElementStockage>)> listerDossier(
  String chemin, {
  required Set<String> extensions,
}) async {
  final dossiers = <ElementStockage>[];
  final fichiers = <ElementStockage>[];
  try {
    await for (final entite in Directory(chemin).list(followLinks: false)) {
      final nom = p.basename(entite.path);
      if (_exclu(entite.path, nom)) continue;
      try {
        final stat = entite.statSync();
        if (entite is Directory) {
          dossiers.add(
            ElementStockage(
              chemin: entite.path,
              nom: nom,
              taille: 0,
              estDossier: true,
              modifie: stat.modified,
            ),
          );
          continue;
        }
        if (entite is! File) continue;
        final ext = p.extension(nom).toLowerCase();
        if (!extensions.contains(ext)) continue;
        fichiers.add(
          ElementStockage(
            chemin: entite.path,
            nom: nom,
            taille: stat.size,
            estDossier: false,
            modifie: stat.modified,
          ),
        );
      } catch (_) {
        continue;
      }
    }
  } catch (_) {
    return (<ElementStockage>[], <ElementStockage>[]);
  }
  dossiers.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
  fichiers.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
  return (dossiers, fichiers);
}

/// Fichiers correspondant au filtre / à la recherche dans TOUS les
/// sous-dossiers de [racine]. [progression] reçoit le nombre cumulé de
/// fichiers trouvés ; [arret] interrompt le parcours.
Future<List<ElementStockage>> rechercherStockage(
  String racine, {
  required Set<String> extensions,
  String recherche = '',
  String periode = 'tout',
  String tri = 'nom',
  bool inverse = false,
  void Function(int trouves)? progression,
  bool Function()? arret,
}) async {
  final requete = recherche.trim().toLowerCase();
  final seuil = seuilPeriode(periode);
  final resultats = <ElementStockage>[];
  var prochainPoint = 400;
  // Parcours dossier par dossier : un sous-dossier illisible (Android/data,
  // dossier protégé…) est ignoré sans interrompre la branche entière.
  final pile = <Directory>[Directory(racine)];
  while (pile.isNotEmpty) {
    if (arret != null && arret()) break;
    final dossier = pile.removeLast();
    try {
      await for (final entite in dossier.list(followLinks: false)) {
        if (arret != null && arret()) break;
        final nom = p.basename(entite.path);
        if (_exclu(entite.path, nom)) continue;
        if (entite is Directory) {
          pile.add(entite);
          continue;
        }
        if (entite is! File) continue;
        final ext = p.extension(nom).toLowerCase();
        if (!extensions.contains(ext)) continue;
        if (requete.isNotEmpty && !nom.toLowerCase().contains(requete)) {
          continue;
        }
        try {
          final stat = entite.statSync();
          if (seuil != null && stat.modified.isBefore(seuil)) continue;
          resultats.add(
            ElementStockage(
              chemin: entite.path,
              nom: nom,
              taille: stat.size,
              estDossier: false,
              modifie: stat.modified,
            ),
          );
        } catch (_) {
          continue;
        }
        if (progression != null && resultats.length >= prochainPoint) {
          progression(resultats.length);
          prochainPoint = resultats.length + 400;
        }
      }
    } catch (_) {
      continue;
    }
  }
  return trierStockage(resultats, tri: tri, inverse: inverse);
}

/// Lit un fichier choisi (JSON, TXT) sans importer `dart:io` ailleurs.
Future<Uint8List?> lireFichierLocal(String chemin) async {
  try {
    final fichier = File(chemin);
    if (!fichier.existsSync()) return null;
    return await fichier.readAsBytes();
  } catch (_) {
    return null;
  }
}
