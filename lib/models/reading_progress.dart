import 'common.dart';

/// Progression d'étude d'un cours, mesurée par le temps passé dessus.
class ReadingProgress {
  const ReadingProgress({
    required this.sourceId,
    required this.fraction,
    required this.updatedAt,
    this.minutes = 0,
    this.lastPage = 0,
    this.prompted = false,
  });

  static const double seuil = 0.80;

  final String sourceId;

  /// Part du cours étudiée, entre 0 et 1 (temps cumulé / durée estimée).
  final double fraction;

  /// Temps d'étude cumulé sur ce cours, en minutes.
  final double minutes;
  final int lastPage;

  /// Vrai si la proposition QCM / exercices a déjà été faite.
  final bool prompted;
  final DateTime updatedAt;

  bool get termine => fraction >= seuil;

  int get pourcent => (fraction.clamp(0.0, 1.0) * 100).round();

  ReadingProgress copyWith({
    double? fraction,
    double? minutes,
    int? lastPage,
    bool? prompted,
    DateTime? updatedAt,
  }) {
    return ReadingProgress(
      sourceId: sourceId,
      fraction: fraction ?? this.fraction,
      minutes: minutes ?? this.minutes,
      lastPage: lastPage ?? this.lastPage,
      prompted: prompted ?? this.prompted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'sourceId': sourceId,
        'fraction': fraction,
        'minutes': minutes,
        'lastPage': lastPage,
        'prompted': prompted,
        'updatedAt': toIso(updatedAt),
      };

  factory ReadingProgress.fromMap(Map<String, Object?> map) => ReadingProgress(
        sourceId: (map['sourceId'] ?? '').toString(),
        fraction: asDouble(map['fraction']).clamp(0.0, 1.0),
        minutes: asDouble(map['minutes']).clamp(0.0, double.infinity),
        lastPage: asInt(map['lastPage']),
        prompted: asBool(map['prompted']),
        updatedAt: parseIso(map['updatedAt']),
      );
}
