import '../models/source.dart';
import 'chunked_generation.dart';

/// Sélection des parties d'un cours envoyées à l'IA.
///
/// Le texte est extrait une seule fois puis stocké par page (PDF), par
/// diapositive (PPTX) ou par partie (Word/TXT). Une génération ne transmet
/// que les morceaux cochés, ce qui évite d'envoyer un cours de 400 pages
/// entier pour produire dix cartes.
class SourceScope {
  /// Au-delà, on demande explicitement quelles parties utiliser.
  static const int largeDocument = 30;

  /// Maximum de texte envoyé pour une génération. Le document complet reste
  /// sur l'appareil même s'il le dépasse : au-delà, l'utilisateur génère le
  /// reste dans une autre passe.
  static const int maxCaracteres = ChunkedGeneration.maxCaracteres;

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

  /// Longueur réelle de [composeText] : les séparateurs entre parties comptent.
  static int charCount(List<SourcePart> parts, Set<int>? selection) {
    final chosen = selected(parts, selection);
    if (chosen.isEmpty) return 0;
    final textes = chosen.fold<int>(0, (sum, part) => sum + part.text.length);
    return textes + 2 * (chosen.length - 1);
  }

  /// Vrai si le cours complet dépasse ce qu'une seule génération peut envoyer.
  static bool isVolumineux(List<SourcePart> parts) =>
      charCount(parts, null) > maxCaracteres;

  /// Vrai si l'ajout de cette partie garde la sélection dans la limite.
  static bool peutAjouter(
    List<SourcePart> parts,
    Set<int> selection,
    int index,
  ) =>
      charCount(parts, {...selection, index}) <= maxCaracteres;

  /// Coche dans l'ordre autant de parties que la limite le permet. [parmi]
  /// restreint le choix à un sous-ensemble (ancienne sélection trop longue).
  static Set<int> dansLaLimite(List<SourcePart> parts, {Set<int>? parmi}) {
    final retenues = <int>{};
    var total = 0;
    for (final part in parts) {
      if (part.isEmpty) continue;
      if (parmi != null && !parmi.contains(part.index)) continue;
      final ajout = part.text.length + (retenues.isEmpty ? 0 : 2);
      if (total + ajout > maxCaracteres) continue;
      retenues.add(part.index);
      total += ajout;
    }
    return retenues;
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
