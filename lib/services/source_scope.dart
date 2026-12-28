import '../models/source.dart';

/// Sélection des parties d'un cours envoyées à l'IA.
///
/// Le texte est extrait une seule fois puis stocké par page (PDF), par
/// diapositive (PPTX) ou par partie (Word/TXT). Une génération ne transmet
/// que les morceaux cochés, ce qui évite d'envoyer un cours de 400 pages
/// entier pour produire dix cartes.
class SourceScope {
  /// Au-delà, on demande explicitement quelles parties utiliser.
  static const int largeDocument = 30;

  static bool isLarge(int partsCount) => partsCount > largeDocument;

  static const Set<String> _libellesAnciens = {'Document entier', 'Document'};

  /// Cache écrit par une ancienne version : un seul bloc au lieu des pages.
  static bool isLegacy(List<SourcePart> parts) =>
      parts.length == 1 && _libellesAnciens.contains(parts.first.label);

  /// Un cours déjà préparé dont le cache est absent ou trop grossier doit
  /// être réextrait (localement) depuis son fichier d'origine pour obtenir
  /// une entrée par page.
  static bool needsRebuild(SourceDoc source, List<SourcePart> parts) {
    if (source.needsPreparation) return false;
    return parts.isEmpty || isLegacy(parts);
  }

  /// `null` = tout le cours. Une sélection qui couvre toutes les parties est
  /// ramenée à `null` pour rester simple.
  static Set<int>? normalized(List<SourcePart> parts, Set<int>? selection) {
    if (selection == null) return null;
    final usable = {
      for (final part in parts)
        if (!part.isEmpty) part.index,
    };
    if (usable.isEmpty || usable.every(selection.contains)) return null;
    return selection;
  }

  static List<SourcePart> selected(
    List<SourcePart> parts,
    Set<int>? selection,
  ) {
    return [
      for (final part in parts)
        if (!part.isEmpty && (selection == null || selection.contains(part.index)))
          part,
    ];
  }

  static String composeText(List<SourcePart> parts, Set<int>? selection) {
    return selected(parts, selection).map((part) => part.text).join('\n\n');
  }

  static int charCount(List<SourcePart> parts, Set<int>? selection) {
    return selected(parts, selection).fold(0, (sum, part) => sum + part.text.length);
  }

  static String unit(String kind, int count) {
    final plural = count > 1;
    return switch (kind) {
      'page' => plural ? 'pages' : 'page',
      'slide' => plural ? 'diapositives' : 'diapositive',
      _ => plural ? 'parties' : 'partie',
    };
  }

  /// Résumé lisible : « Tout le cours (400 pages) » ou « 40 pages sur 400 ».
  static String describe({
    required List<SourcePart> parts,
    required Set<int>? selection,
    required String kind,
  }) {
    final total = parts.where((part) => !part.isEmpty).length;
    if (total == 0) return 'Texte non disponible';
    final chosen = selected(parts, selection).length;
    final unit = SourceScope.unit(kind, total);
    if (selection == null || chosen == total) {
      return 'Tout le cours ($total $unit)';
    }
    return '$chosen ${SourceScope.unit(kind, chosen)} sur $total';
  }
}
