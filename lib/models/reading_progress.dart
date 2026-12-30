import 'common.dart';

/// Progression de lecture d'un cours, pour proposer un test à partir de 80 %.
class ReadingProgress {
  const ReadingProgress({
    required this.sourceId,
    required this.fraction,
    required this.updatedAt,
    this.lastPage = 0,
    this.prompted = false,
  });

  static const double seuil = 0.80;

  final String sourceId;

  /// Part lue du cours, entre 0 et 1.
  final double fraction;
  final int lastPage;

  /// Vrai si la proposition QCM / exercices a déjà été faite.
  final bool prompted;
  final DateTime updatedAt;

  bool get termine => fraction >= seuil;

  int get pourcent => (fraction.clamp(0.0, 1.0) * 100).round();

  ReadingProgress copyWith({
    double? fraction,
    int? lastPage,
    bool? prompted,
    DateTime? updatedAt,
  }) {
    return ReadingProgress(
      sourceId: sourceId,
      fraction: fraction ?? this.fraction,
      lastPage: lastPage ?? this.lastPage,
      prompted: prompted ?? this.prompted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'sourceId': sourceId,
        'fraction': fraction,
        'lastPage': lastPage,
        'prompted': prompted,
        'updatedAt': toIso(updatedAt),
      };

  factory ReadingProgress.fromMap(Map<String, Object?> map) => ReadingProgress(
        sourceId: (map['sourceId'] ?? '').toString(),
        fraction: asDouble(map['fraction']).clamp(0.0, 1.0),
        lastPage: asInt(map['lastPage']),
        prompted: asBool(map['prompted']),
        updatedAt: parseIso(map['updatedAt']),
      );
}
