import 'dart:ui';

/// Teintes proposées pour le surlignage et le soulignage.
const List<String> pdfCouleursAnnotations = [
  '#FFEB3B',
  '#FFC107',
  '#FF9800',
  '#F44336',
  '#E91E63',
  '#9C27B0',
  '#3F51B5',
  '#2196F3',
  '#03A9F4',
  '#009688',
  '#4CAF50',
  '#8BC34A',
];

const String pdfCouleurSurbrillanceDefaut = '#F2C14E';
const String pdfCouleurSoulignementDefaut = '#39404A';

Color couleurDepuisHex(String hex) {
  var valeur = hex.replaceFirst('#', '');
  if (valeur.length == 6) valeur = 'FF$valeur';
  final entier = int.tryParse(valeur, radix: 16);
  return Color(entier ?? 0xFFF2C14E);
}

/// Trait posé sur une page : surlignage ou soulignage. Les rectangles sont
/// des fractions de la page (0..1, origine en haut à gauche) pour rester
/// valables quels que soient le zoom et la taille de l'écran.
class PdfAnnotation {
  PdfAnnotation({
    required this.type,
    required this.couleur,
    required this.rects,
  });

  final String type; // highlight | underline
  final String couleur;
  final List<Rect> rects;

  PdfAnnotation copie() => PdfAnnotation(
        type: type,
        couleur: couleur,
        rects: List<Rect>.of(rects),
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'color': couleur,
        'rects': [
          for (final r in rects) [r.left, r.top, r.width, r.height],
        ],
      };

  static PdfAnnotation? depuisJson(dynamic brut) {
    if (brut is! Map) return null;
    final type = '${brut['type'] ?? ''}';
    final couleur = '${brut['color'] ?? pdfCouleurSurbrillanceDefaut}';
    final rects = <Rect>[];
    final liste = brut['rects'];
    if (liste is List) {
      for (final r in liste) {
        if (r is List && r.length >= 4) {
          final valeurs = [
            for (final v in r.take(4)) v is num ? v.toDouble() : 0.0,
          ];
          rects.add(
            Rect.fromLTWH(valeurs[0], valeurs[1], valeurs[2], valeurs[3]),
          );
        }
      }
    }
    if (type.isEmpty || rects.isEmpty) return null;
    return PdfAnnotation(type: type, couleur: couleur, rects: rects);
  }
}
