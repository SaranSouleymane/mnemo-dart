import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/pdf_annotation.dart';

/// État enregistré pour un PDF : annotations et couleurs choisies.
class PdfAnnotationsEtat {
  const PdfAnnotationsEtat({
    required this.annotations,
    required this.surbrillance,
    required this.soulignement,
  });

  final Map<int, List<PdfAnnotation>> annotations;
  final String surbrillance;
  final String soulignement;
}

/// Les annotations vivent dans un fichier caché voisin du PDF : supprimer le
/// cours supprime son dossier, donc ses annotations avec lui.
class PdfAnnotationStore {
  static String chemin(String cheminPdf) => p.join(
        p.dirname(cheminPdf),
        '.${p.basename(cheminPdf)}.annotations.json',
      );

  static PdfAnnotationsEtat charger(String cheminPdf) {
    final vide = PdfAnnotationsEtat(
      annotations: <int, List<PdfAnnotation>>{},
      surbrillance: pdfCouleurSurbrillanceDefaut,
      soulignement: pdfCouleurSoulignementDefaut,
    );
    try {
      final fichier = File(chemin(cheminPdf));
      if (!fichier.existsSync()) return vide;
      final brut = jsonDecode(fichier.readAsStringSync());
      if (brut is! Map) return vide;
      final annotations = <int, List<PdfAnnotation>>{};
      final pages = brut['annotations'];
      if (pages is Map) {
        for (final entree in pages.entries) {
          final numero = int.tryParse('${entree.key}');
          if (numero == null || entree.value is! List) continue;
          final liste = <PdfAnnotation>[];
          for (final element in entree.value as List) {
            final annotation = PdfAnnotation.depuisJson(element);
            if (annotation != null) liste.add(annotation);
          }
          if (liste.isNotEmpty) annotations[numero] = liste;
        }
      }
      final couleurs = brut['couleurs'];
      return PdfAnnotationsEtat(
        annotations: annotations,
        surbrillance: couleurs is Map
            ? '${couleurs['surbrillance'] ?? pdfCouleurSurbrillanceDefaut}'
            : pdfCouleurSurbrillanceDefaut,
        soulignement: couleurs is Map
            ? '${couleurs['soulignement'] ?? pdfCouleurSoulignementDefaut}'
            : pdfCouleurSoulignementDefaut,
      );
    } catch (_) {
      return vide;
    }
  }

  static Future<bool> enregistrer(
    String cheminPdf,
    PdfAnnotationsEtat etat,
  ) async {
    try {
      final fichier = File(chemin(cheminPdf));
      await fichier.parent.create(recursive: true);
      final contenu = {
        'version': 1,
        'annotations': {
          for (final entree in etat.annotations.entries)
            '${entree.key}': [for (final a in entree.value) a.toJson()],
        },
        'couleurs': {
          'surbrillance': etat.surbrillance,
          'soulignement': etat.soulignement,
        },
      };
      await fichier.writeAsString(jsonEncode(contenu), flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
