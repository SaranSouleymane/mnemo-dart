import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:uuid/uuid.dart';

import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import 'source_file_store.dart';

class ImportedFile {
  const ImportedFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

class ImportPayload {
  ImportPayload({
    required this.sources,
    required this.sets,
    required this.exams,
    this.files = const {},
    this.sourceIdMap = const {},
  });

  final List<SourceDoc> sources;
  final List<StudySet> sets;
  final List<Exam> exams;

  /// Fichiers d'origine lus dans une archive, par identifiant du NOUVEAU
  /// cours (l'archive les nomme avec l'ancien identifiant, déjà traduit).
  final Map<String, ImportedFile> files;
  final Map<String, String> sourceIdMap;

  bool get isEmpty => sources.isEmpty && sets.isEmpty && exams.isEmpty;
  int get total => sources.length + sets.length + exams.length;
}

/// Importe un partage (`mnemo.study`) ou une sauvegarde (`mnemo.backup`).
///
/// Tous les identifiants sont régénérés pour ne jamais écraser un support
/// existant. Une sauvegarde conserve la progression des cartes ; un partage
/// simple repart avec des cartes neuves.
class ImportService {
  static const Uuid _uuid = Uuid();

  static const int _maxImportedFileBytes = 400 * 1024 * 1024;

  static bool isZip(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) return false;
    return bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07;
  }

  /// Lit un JSON seul ou une archive (sauvegarde ou cours partagé avec son
  /// fichier) : le JSON est dans l'archive, les fichiers sous « fichiers/ ».
  static Future<ImportPayload> parseBytes(Uint8List bytes) async {
    if (!isZip(bytes)) {
      return parse(utf8.decode(bytes, allowMalformed: true));
    }

    late final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('Cette archive ZIP est illisible.');
    }

    ArchiveFile? manifest;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name;
      if (name.contains('fichiers/')) continue;
      if (!name.toLowerCase().endsWith('.json')) continue;
      manifest ??= file;
      if (name == 'sauvegarde.json' || name == 'cours.json') {
        manifest = file;
        break;
      }
    }
    if (manifest == null) {
      throw const FormatException(
        'Cette archive ne contient pas de sauvegarde Memora Prime.',
      );
    }

    final payload = parse(
      utf8.decode(manifest.content, allowMalformed: true),
    );

    final files = <String, ImportedFile>{};
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final parts = entry.name.split('/');
      if (parts.length < 3 || parts[0] != 'fichiers') continue;
      final newId = payload.sourceIdMap[parts[1]];
      if (newId == null || files.containsKey(newId)) continue;
      final name = parts.last.trim();
      if (name.isEmpty || entry.size > _maxImportedFileBytes) continue;
      final content = entry.content;
      if (content.isEmpty) continue;
      files[newId] = ImportedFile(name: name, bytes: content);
    }

    return ImportPayload(
      sources: payload.sources,
      sets: payload.sets,
      exams: payload.exams,
      files: files,
      sourceIdMap: payload.sourceIdMap,
    );
  }

  /// Copie les fichiers présents dans l'archive dans le dossier privé de
  /// chaque cours, pour qu'ils restent lisibles après la restauration.
  static Future<ImportPayload> restoreFiles(ImportPayload payload) async {
    if (payload.files.isEmpty) return payload;
    final sources = <SourceDoc>[];
    for (final source in payload.sources) {
      final file = payload.files[source.id];
      if (file == null) {
        sources.add(source);
        continue;
      }
      final path = await saveSourceFile(
        sourceId: source.id,
        fileName: file.name,
        bytes: file.bytes,
      );
      sources.add(path == null ? source : source.copyWith(filePath: path));
    }
    return ImportPayload(
      sources: sources,
      sets: payload.sets,
      exams: payload.exams,
    );
  }

  static ImportPayload parse(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw const FormatException('Le fichier n\'est pas un JSON valide.');
    }

    Map<String, Object?> root;
    if (decoded is List) {
      root = {'sets': decoded};
    } else if (decoded is Map) {
      root = decoded.map((key, value) => MapEntry(key.toString(), value));
    } else {
      throw const FormatException('Format de fichier non reconnu.');
    }

    final format = (root['format'] ?? '').toString();
    final preserveProgress = format == 'mnemo.backup';

    final sourceMaps = <Map<String, Object?>>[];
    final singleSource = root['source'];
    if (singleSource is Map) {
      sourceMaps.add(singleSource.map((key, value) => MapEntry(key.toString(), value)));
    }
    sourceMaps.addAll(asMapList(root['sources']));

    final sourceIdMap = <String, String>{};
    final sources = <SourceDoc>[];
    for (final map in sourceMaps) {
      final textValue = (map['text'] ?? '').toString();
      // Un cours non préparé n'a pas de texte : il reste valable si son
      // fichier d'origine est joint à l'archive.
      final fileMap = map['file'];
      final embeddedName =
          fileMap is Map ? (fileMap['name'] ?? '').toString().trim() : '';
      if (textValue.trim().isEmpty && embeddedName.isEmpty) continue;
      final oldId = (map['id'] ?? '').toString();
      final newId = _uuid.v4();
      if (oldId.isNotEmpty) sourceIdMap[oldId] = newId;
      final now = DateTime.now();
      final rawName = (map['fileName'] ?? '').toString().trim();
      sources.add(SourceDoc(
        id: newId,
        title: (map['title'] ?? 'Cours importé').toString(),
        subject: (map['subject'] ?? 'Général').toString(),
        text: textValue,
        origin: (map['origin'] ?? 'import').toString(),
        fileName: rawName.isNotEmpty ? rawName : (embeddedName.isEmpty ? null : embeddedName),
        createdAt: now,
        updatedAt: now,
      ));
    }

    final setMaps = _extractSetMaps(root);
    final sets = <StudySet>[];
    for (final map in setMaps) {
      final parsed = _parseSet(map, sourceIdMap, preserveProgress: preserveProgress);
      if (parsed != null) sets.add(parsed);
    }

    final exams = <Exam>[];
    for (final map in asMapList(root['exams'])) {
      final title = (map['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final courseIds = [
        for (final old in asStringList(map['courseIds']))
          if (sourceIdMap[old] != null) sourceIdMap[old]!,
      ];
      // Les sessions sont recalculées à l'import : les identifiants des
      // cours changent, donc les anciennes sessions ne pointent plus vers
      // rien de valide.
      exams.add(Exam.fromMap({
        ...map,
        'id': _uuid.v4(),
        'date': toIso(parseIso(map['date'])),
        'notes': (map['notes'] ?? '').toString(),
        'courseIds': courseIds,
        'sessions': const [],
        'planifie': asBool(
          map['planifie'],
          map.containsKey('sessions') || map.containsKey('courseIds'),
        ),
      }));
    }

    if (sources.isEmpty && sets.isEmpty && exams.isEmpty) {
      throw const FormatException('Aucun cours, support ou examen trouvé dans ce fichier.');
    }
    return ImportPayload(
      sources: sources,
      sets: sets,
      exams: exams,
      sourceIdMap: sourceIdMap,
    );
  }

  static List<Map<String, Object?>> _extractSetMaps(Map<String, Object?> root) {
    final direct = asMapList(root['sets']);
    if (direct.isNotEmpty) return direct;
    if (root.containsKey('cards') || root.containsKey('questions') || root.containsKey('exercises')) {
      return [root];
    }
    if (root['set'] is Map) {
      return [Map<String, Object?>.from(root['set'] as Map)];
    }
    return const [];
  }

  static StudySet? _parseSet(
    Map<String, Object?> map,
    Map<String, String> sourceIdMap, {
    required bool preserveProgress,
  }) {
    final now = DateTime.now();
    final cards = <FlashcardItem>[];
    for (final cardMap in asMapList(map['cards'])) {
      final front = (cardMap['front'] ?? '').toString().trim();
      final back = (cardMap['back'] ?? '').toString().trim();
      if (front.isEmpty || back.isEmpty) continue;
      if (preserveProgress) {
        final parsed = FlashcardItem.fromMap(cardMap);
        cards.add(FlashcardItem(
          id: _uuid.v4(),
          front: parsed.front,
          back: parsed.back,
          hint: parsed.hint,
          due: parsed.due,
          ease: parsed.ease,
          intervalDays: parsed.intervalDays,
          reps: parsed.reps,
          lapses: parsed.lapses,
          lastReviewed: parsed.lastReviewed,
          suspended: parsed.suspended,
        ));
      } else {
        cards.add(FlashcardItem(
          id: _uuid.v4(),
          front: front,
          back: back,
          hint: cardMap['hint']?.toString(),
          due: now,
        ));
      }
    }

    final questions = <QuizItem>[];
    for (final questionMap in asMapList(map['questions'])) {
      final question = (questionMap['question'] ?? '').toString().trim();
      final options = asStringList(questionMap['options']);
      final correct = asIntList(questionMap['correct']).where((index) => index < options.length).toList();
      if (question.isEmpty || options.length < 2 || correct.isEmpty) continue;
      questions.add(QuizItem(
        id: _uuid.v4(),
        type: (questionMap['type'] ?? 'unique').toString(),
        question: question,
        options: options,
        correct: correct,
        explanation: (questionMap['explanation'] ?? '').toString(),
        difficulty: (questionMap['difficulty'] ?? 'moyen').toString(),
      ));
    }

    final exercises = <ExerciseItem>[];
    for (final exerciseMap in asMapList(map['exercises'])) {
      final question = (exerciseMap['question'] ?? '').toString().trim();
      final answer = (exerciseMap['answer'] ?? '').toString().trim();
      if (question.isEmpty || answer.isEmpty) continue;
      exercises.add(ExerciseItem(
        id: _uuid.v4(),
        question: question,
        answer: answer,
        difficulty: (exerciseMap['difficulty'] ?? 'moyen').toString(),
      ));
    }

    var kind = studyKindFrom(map['kind']?.toString());
    if (map['kind'] == null) {
      if (cards.isNotEmpty) {
        kind = StudyKind.flashcards;
      } else if (questions.isNotEmpty) {
        kind = StudyKind.quiz;
      } else if (exercises.isNotEmpty) {
        kind = StudyKind.exercises;
      } else {
        kind = StudyKind.summary;
      }
    }

    if (cards.isEmpty && questions.isEmpty && exercises.isEmpty && (map['content'] ?? '').toString().trim().isEmpty) {
      return null;
    }

    final oldSource = (map['sourceId'] ?? '').toString();
    final attempts = preserveProgress
        ? asMapList(map['attempts']).map(QuizAttempt.fromMap).toList()
        : <QuizAttempt>[];

    return StudySet(
      id: _uuid.v4(),
      kind: kind,
      title: (map['title'] ?? 'Support importé').toString(),
      subject: (map['subject'] ?? 'Général').toString(),
      sourceId: sourceIdMap[oldSource],
      content: map['content']?.toString(),
      keyPoints: asStringList(map['keyPoints']),
      cards: cards,
      questions: questions,
      exercises: exercises,
      attempts: attempts,
      difficulty: (map['difficulty'] ?? 'moyen').toString(),
      demo: asBool(map['demo']),
      createdAt: now,
      updatedAt: now,
    );
  }
}
