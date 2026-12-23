import 'common.dart';

class FigureRef {
  const FigureRef({required this.page, required this.caption, required this.path});

  final int page;
  final String caption;
  final String path;

  Map<String, Object?> toMap() => {'page': page, 'caption': caption, 'path': path};

  factory FigureRef.fromMap(Map<String, Object?> map) => FigureRef(
        page: asInt(map['page']),
        caption: (map['caption'] ?? '').toString(),
        path: (map['path'] ?? '').toString(),
      );
}

class SourcePart {
  const SourcePart({
    required this.index,
    required this.label,
    required this.text,
  });

  final int index; // 1 = première page/diapositive/partie
  final String label; // « Page 4 », « Diapositive 2 », « Partie 7 »
  final String text;

  bool get isEmpty => text.trim().isEmpty;

  Map<String, Object?> toMap() => {
        'index': index,
        'label': label,
        'text': text,
      };

  factory SourcePart.fromMap(Map<String, Object?> map) => SourcePart(
        index: asInt(map['index']),
        label: (map['label'] ?? '').toString(),
        text: (map['text'] ?? '').toString(),
      );
}

class SourceDoc {
  const SourceDoc({
    required this.id,
    required this.title,
    required this.subject,
    required this.text,
    required this.origin,
    required this.createdAt,
    required this.updatedAt,
    this.fileName,
    this.filePath,
    this.figures = const [],
    this.partsKind = '',
    this.partsTotal = 0,
    this.selectedParts = const [],
  });

  final String id;
  final String title;
  final String subject;
  final String text;
  final String origin; // pdf, docx, pptx, txt, saisie
  final String? fileName;
  final String? filePath; // copie locale du fichier d'origine
  final List<FigureRef> figures;
  final String partsKind; // page, slide, part (vide si non préparé)
  final int partsTotal;
  final List<int> selectedParts; // vide = tout le cours
  final DateTime createdAt;
  final DateTime updatedAt;

  int get characters => text.length;

  /// Un cours importé hors-ligne n'a pas encore été analysé par le serveur :
  /// son fichier est là, mais son texte n'est pas extrait.
  bool get needsPreparation => text.trim().isEmpty;

  SourceDoc copyWith({
    String? title,
    String? subject,
    String? text,
    String? filePath,
    List<FigureRef>? figures,
    String? partsKind,
    int? partsTotal,
    List<int>? selectedParts,
    DateTime? updatedAt,
  }) {
    return SourceDoc(
      id: id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      text: text ?? this.text,
      origin: origin,
      fileName: fileName,
      filePath: filePath ?? this.filePath,
      figures: figures ?? this.figures,
      partsKind: partsKind ?? this.partsKind,
      partsTotal: partsTotal ?? this.partsTotal,
      selectedParts: selectedParts ?? this.selectedParts,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'subject': subject,
        'text': text,
        'origin': origin,
        'fileName': fileName,
        'filePath': filePath,
        'figures': figures.map((figure) => figure.toMap()).toList(),
        'partsKind': partsKind,
        'partsTotal': partsTotal,
        'selectedParts': selectedParts,
        'createdAt': toIso(createdAt),
        'updatedAt': toIso(updatedAt),
      };

  factory SourceDoc.fromMap(Map<String, Object?> map) {
    final now = DateTime.now();
    final path = map['filePath']?.toString();
    return SourceDoc(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Cours sans titre').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      text: (map['text'] ?? '').toString(),
      origin: (map['origin'] ?? 'saisie').toString(),
      fileName: map['fileName']?.toString(),
      filePath: path == null || path.isEmpty ? null : path,
      figures: asMapList(map['figures']).map(FigureRef.fromMap).toList(),
      partsKind: (map['partsKind'] ?? '').toString(),
      partsTotal: asInt(map['partsTotal']),
      selectedParts: [
        for (final value in (map['selectedParts'] as List? ?? const []))
          if (value is num) value.toInt(),
      ],
      createdAt: parseIso(map['createdAt'], fallback: now),
      updatedAt: parseIso(map['updatedAt'], fallback: now),
    );
  }
}
