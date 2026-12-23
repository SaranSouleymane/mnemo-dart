import 'package:path/path.dart' as p;

/// Types de fichiers proposés dans l'explorateur.
const extensionsCours = {'.pdf', '.docx', '.pptx', '.txt'};

/// Supports JSON et archives (sauvegarde ou cours partagé avec son fichier).
const extensionsJson = {'.json', '.zip'};

/// Filtres de l'import de cours : (clé, libellé, extensions acceptées).
const filtresCours = <(String, String, Set<String>)>[
  ('tout', 'Tout', extensionsCours),
  ('pdf', 'PDF', {'.pdf'}),
  ('word', 'Word', {'.docx'}),
  ('ppt', 'PowerPoint', {'.pptx'}),
  ('txt', 'TXT', {'.txt'}),
];

const filtresJson = <(String, String, Set<String>)>[
  ('tout', 'Tout', extensionsJson),
];

const trisStockage = [
  ('nom', 'Nom'),
  ('date', 'Date'),
  ('taille', 'Taille'),
  ('type', 'Type'),
];

const periodesStockage = [
  ('tout', 'Toutes les dates'),
  ('jour', "Aujourd'hui"),
  ('semaine', '7 derniers jours'),
  ('mois', '30 derniers jours'),
];

class ElementStockage {
  const ElementStockage({
    required this.chemin,
    required this.nom,
    required this.taille,
    required this.estDossier,
    this.modifie,
  });

  final String chemin;
  final String nom;
  final int taille;
  final bool estDossier;
  final DateTime? modifie;

  String get extension => p.extension(nom).toLowerCase();
}

/// Résultat de l'explorateur : des fichiers choisis, ou le souhait de passer
/// par le sélecteur de fichiers du système (permission refusée par exemple).
class ChoixExplorateur {
  const ChoixExplorateur.fichiers(this.fichiers) : versSelecteur = false;
  const ChoixExplorateur.selecteur()
    : fichiers = const [],
      versSelecteur = true;

  final List<ElementStockage> fichiers;
  final bool versSelecteur;
}

DateTime? seuilPeriode(String periode) {
  final maintenant = DateTime.now();
  switch (periode) {
    case 'jour':
      return DateTime(maintenant.year, maintenant.month, maintenant.day);
    case 'semaine':
      return maintenant.subtract(const Duration(days: 7));
    case 'mois':
      return maintenant.subtract(const Duration(days: 30));
  }
  return null;
}

List<ElementStockage> filtrerStockage(
  List<ElementStockage> elements, {
  required Set<String> extensions,
  String recherche = '',
  String periode = 'tout',
}) {
  final requete = recherche.trim().toLowerCase();
  final seuil = seuilPeriode(periode);
  return [
    for (final element in elements)
      if (extensions.contains(element.extension) &&
          (seuil == null ||
              (element.modifie != null && element.modifie!.isAfter(seuil))) &&
          (requete.isEmpty || element.nom.toLowerCase().contains(requete)))
        element,
  ];
}

List<ElementStockage> trierStockage(
  List<ElementStockage> elements, {
  String tri = 'nom',
  bool inverse = false,
}) {
  int comparer(ElementStockage a, ElementStockage b) {
    switch (tri) {
      case 'date':
        return (a.modifie?.millisecondsSinceEpoch ?? 0).compareTo(
          b.modifie?.millisecondsSinceEpoch ?? 0,
        );
      case 'taille':
        return a.taille.compareTo(b.taille);
      case 'type':
        final parExt = a.extension.compareTo(b.extension);
        if (parExt != 0) return parExt;
        return a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
    }
    return a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
  }

  final copie = List<ElementStockage>.of(elements)..sort(comparer);
  if (inverse) return copie.reversed.toList();
  return copie;
}

String dateLisibleStockage(DateTime? horodatage) {
  if (horodatage == null) return '';
  final jour = horodatage.day.toString().padLeft(2, '0');
  final mois = horodatage.month.toString().padLeft(2, '0');
  return '$jour/$mois/${horodatage.year}';
}

String tailleLisibleStockage(int octets) {
  if (octets >= 1024 * 1024 * 1024) {
    return '${(octets / (1024 * 1024 * 1024)).toStringAsFixed(1)} Go';
  }
  if (octets >= 1024 * 1024) {
    return '${(octets / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }
  if (octets >= 1024) {
    return '${(octets / 1024).round()} Ko';
  }
  return '$octets o';
}

List<(String, String)> filArianeStockage(String racine, String chemin) {
  final racineN = p.normalize(racine);
  final courant = p.normalize(chemin);
  final premier = (
    p.basename(racineN).isEmpty ? racineN : p.basename(racineN),
    racineN,
  );
  if (!courant.startsWith(racineN)) return [premier];
  final relatif = p.relative(courant, from: racineN);
  if (relatif == '.' || relatif.isEmpty) return [premier];
  final fil = <(String, String)>[premier];
  var morceau = racineN;
  for (final partie in p.split(relatif)) {
    if (partie.isEmpty) continue;
    morceau = p.join(morceau, partie);
    fil.add((partie, morceau));
  }
  return fil;
}
