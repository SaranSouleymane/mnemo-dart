import 'dart:math' as math;

import '../core/api_client.dart';
import '../models/common.dart';
import '../models/study_set.dart';

/// Un cours de 300 pages ne peut pas être traité en un seul appel : le modèle
/// y passe plus d'une minute et demie, au-delà de ce que tolèrent les proxies
/// d'hébergement. On l'envoie donc par lots, puis on fusionne les réponses.
class ChunkedGeneration {
  /// Taille d'un lot. Un appel d'environ 45 000 caractères reste sous la
  /// minute dans le cas courant et ne déclenche pas la troncature serveur.
  static const int tailleLot = 45000;

  /// Le serveur tronque chaque requête au-delà de MAX_SOURCE_CHARS (60 000) :
  /// un lot ne doit jamais dépasser cette borne, sinon la fin du lot serait
  /// perdue sans que l'utilisateur le sache.
  static const int maxParRequete = 58000;

  /// Au-delà, le cours serait découpé en trop de lots : la génération
  /// deviendrait interminable et consommerait tout le quota du jour.
  static const int lotsMax = 10;

  /// Maximum de texte que l'on accepte d'envoyer pour une seule génération.
  /// Un cours plus volumineux reste intégralement sur l'appareil : l'utilisateur
  /// coche les pages à traiter maintenant et génère le reste dans une autre passe.
  static const int maxCaracteres = 500000;

  static bool necessaire(String texte) => texte.trim().length > tailleLot;

  /// Découpe aux frontières de paragraphes pour ne pas couper une phrase.
  /// Si ce découpage produit plus de [lotsMax] lots (gros paragraphes), on
  /// repasse à des tranches régulières sous [maxParRequete] : aucun caractère
  /// du texte retenu n'est perdu.
  static List<String> decouper(String texte) {
    final propre = texte.trim();
    if (propre.isEmpty) return const [];
    final borne = propre.length > lotsMax * maxParRequete
        ? propre.substring(0, lotsMax * maxParRequete)
        : propre;
    final limite = math.min(
      math.max(tailleLot, (borne.length / lotsMax).ceil()),
      maxParRequete,
    );
    final lots = _parParagraphes(borne, limite);
    if (lots.length <= lotsMax) return lots;
    final tranches = <String>[];
    for (var debut = 0; debut < borne.length; debut += maxParRequete) {
      tranches.add(
        borne.substring(debut, math.min(debut + maxParRequete, borne.length)),
      );
    }
    return tranches;
  }

  static List<String> _parParagraphes(String propre, int limite) {
    final paragraphes = propre.split(RegExp(r'\n\s*\n'));
    final lots = <String>[];
    final tampon = StringBuffer();

    void vider() {
      final contenu = tampon.toString().trim();
      if (contenu.isNotEmpty) lots.add(contenu);
      tampon.clear();
    }

    for (final paragraphe in paragraphes) {
      if (paragraphe.length > limite) {
        vider();
        for (var debut = 0; debut < paragraphe.length; debut += limite) {
          lots.add(paragraphe.substring(debut, math.min(debut + limite, paragraphe.length)));
        }
        continue;
      }
      if (tampon.length + paragraphe.length + 2 > limite) vider();
      if (tampon.isNotEmpty) tampon.write('\n\n');
      tampon.write(paragraphe);
    }
    vider();
    return lots;
  }

  /// Nombre d'éléments à demander par lot. Le schéma du serveur impose au
  /// moins 3 ; la fusion ne garde ensuite que la quantité voulue, répartie
  /// sur l'ensemble des lots.
  static int _parLot(StudyKind kind, int count, int lots) {
    if (kind == StudyKind.summary || kind == StudyKind.fiche) return count;
    return math.max(3, (count / lots).ceil());
  }

  static Future<GenerateResult> lancer({
    required ApiClient api,
    required StudyKind kind,
    required String title,
    required String sourceText,
    required String difficulty,
    required int count,
    required List<String> quizTypes,
    List<Map<String, Object?>> figures = const [],
    void Function(int fait, int total)? surProgres,
  }) async {
    if (sourceText.trim().length > maxCaracteres) {
      throw ApiException(
        422,
        'TEXTE_TROP_LONG',
        'Le texte choisi dépasse 500 000 caractères : sélectionne moins de pages pour cette génération.',
      );
    }
    final lots = decouper(sourceText);
    if (lots.length <= 1) {
      return api.generate(
        kind: kind,
        title: title,
        sourceText: sourceText,
        difficulty: difficulty,
        count: count,
        quizTypes: quizTypes,
        figures: figures,
      );
    }

    final parLot = _parLot(kind, count, lots.length);
    final parties = <Map<String, Object?>>[];
    var provider = '';
    var model = '';
    var redactions = 0;
    QuotaInfo? quota;
    for (var index = 0; index < lots.length; index++) {
      surProgres?.call(index, lots.length);
      try {
        final resultat = await api.generate(
          kind: kind,
          title: title,
          sourceText: lots[index],
          difficulty: difficulty,
          count: parLot,
          quizTypes: quizTypes,
          figures: figures,
        );
        if (index == 0) {
          provider = resultat.provider;
          model = resultat.model;
        }
        redactions += resultat.redactions;
        quota = resultat.quota ?? quota;
        parties.add(resultat.data);
      } on ApiException catch (error) {
        throw ApiException(
          error.statusCode,
          error.code,
          'Partie ${index + 1}/${lots.length} : ${error.message}',
        );
      }
      surProgres?.call(index + 1, lots.length);
    }

    return GenerateResult(
      kind: kind,
      provider: provider,
      model: model,
      data: fusionner(kind: kind, parties: parties, count: count),
      quota: quota,
      redactions: redactions,
    );
  }

  static Map<String, Object?> fusionner({
    required StudyKind kind,
    required List<Map<String, Object?>> parties,
    required int count,
  }) {
    switch (kind) {
      case StudyKind.flashcards:
        final elements = _dedoublonner(
          parties.expand((partie) => asMapList(partie['cards'])).toList(),
          (carte) => (carte['front'] ?? '').toString().toLowerCase().trim(),
        );
        return {'cards': _repartir(elements, count)};
      case StudyKind.quiz:
        final elements = _dedoublonner(
          parties.expand((partie) => asMapList(partie['questions'])).toList(),
          (question) => (question['question'] ?? '').toString().toLowerCase().trim(),
        );
        return {'questions': _repartir(elements, count)};
      case StudyKind.exercises:
        final elements = _dedoublonner(
          parties.expand((partie) => asMapList(partie['exercises'])).toList(),
          (exercice) => (exercice['question'] ?? '').toString().toLowerCase().trim(),
        );
        return {'exercises': _repartir(elements, count)};
      case StudyKind.summary:
        final titres = parties
            .map((partie) => (partie['title'] ?? '').toString().trim())
            .where((titre) => titre.isNotEmpty);
        final contenus = parties
            .map((partie) => (partie['content_markdown'] ?? '').toString().trim())
            .where((contenu) => contenu.isNotEmpty);
        final figures = _fusionnerFigures(parties);
        return {
          if (titres.isNotEmpty) 'title': titres.first,
          'content_markdown': contenus.join('\n\n---\n\n'),
          'key_points': _dedoublonner(
            parties.expand((partie) => asStringList(partie['key_points'])).toList(),
            (point) => point.toLowerCase().trim(),
          ),
          if (figures.isNotEmpty) 'figures': figures,
        };
      case StudyKind.fiche:
        final titres = parties
            .map((partie) => (partie['title'] ?? '').toString().trim())
            .where((titre) => titre.isNotEmpty);
        final figures = _fusionnerFigures(parties);
        return {
          if (titres.isNotEmpty) 'title': titres.first,
          'sections': parties.expand((partie) => asMapList(partie['sections'])).toList(),
          'mnemonics': _dedoublonner(
            parties.expand((partie) => asStringList(partie['mnemonics'])).toList(),
            (moyen) => moyen.toLowerCase().trim(),
          ),
          if (figures.isNotEmpty) 'figures': figures,
        };
    }
  }

  /// Pages de schémas citées par les différentes parties, sans doublon et
  /// plafonnées comme côté serveur.
  static List<int> _fusionnerFigures(List<Map<String, Object?>> parties) {
    final pages = <int>[];
    for (final partie in parties) {
      for (final page in asIntList(partie['figures'])) {
        if (!pages.contains(page)) pages.add(page);
      }
    }
    return pages.take(6).toList();
  }

  static List<T> _dedoublonner<T>(List<T> elements, String Function(T) cle) {
    final vus = <String>{};
    return elements.where((element) {
      final valeur = cle(element);
      if (valeur.isEmpty || !vus.add(valeur)) return false;
      return true;
    }).toList();
  }

  /// Garde [count] éléments répartis sur tous les lots plutôt que les premiers.
  static List<T> _repartir<T>(List<T> elements, int count) {
    if (elements.length <= count) return elements;
    return [
      for (var index = 0; index < count; index++)
        elements[math.min(
          math.max(0, (index * (elements.length - 1) / (count - 1)).round()),
          elements.length - 1,
        )],
    ];
  }
}
