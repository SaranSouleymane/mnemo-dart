import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import 'backup_zip.dart';
import 'file_saver.dart';
import 'source_file_store.dart';

/// Export JSON (partage entre appareils), PDF des supports générés et
/// partage du fichier d'origine d'un cours.
class ExportService {
  static pw.Font? _regular;
  static pw.Font? _bold;

  static Future<void> _ensureFonts() async {
    if (_regular != null && _bold != null) return;
    final regular = await rootBundle.load('assets/fonts/Manrope-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Manrope-Bold.ttf');
    _regular = pw.Font.ttf(regular);
    _bold = pw.Font.ttf(bold);
  }

  static String _slug(String value) {
    final cleaned = value
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? 'memora-prime' : cleaned.substring(0, cleaned.length.clamp(0, 48));
  }

  static Future<void> _share({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
    required String text,
  }) async {
    final file = await prepareShareFile(name: filename, bytes: bytes, mimeType: mimeType);
    await SharePlus.instance.share(ShareParams(files: [file], text: text));
  }

  static Future<void> _sharePath({
    required String path,
    required String mimeType,
    required String text,
  }) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path, mimeType: mimeType)], text: text),
    );
  }

  static String _safeFileName(String? raw, String fallback) {
    final clean = (raw ?? '').trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return clean.isEmpty ? fallback : clean;
  }

  /// Taille et nombre de fichiers d'origine réellement présents. Sert à
  /// proposer (ou non) la sauvegarde avec fichiers et à annoncer son poids.
  static Future<({int count, int bytes})> sourceFilesInfo(List<SourceDoc> sources) {
    return localSourceFilesSize([for (final source in sources) source.filePath]);
  }

  static bool canShareSourceFile(SourceDoc source) =>
      sourceFileExists(source.filePath);

  static Future<void> shareStudySet(
    StudySet set, {
    SourceDoc? source,
    bool withFile = false,
  }) async {
    String? embedded;
    final entries = <String, String>{};
    if (withFile && source != null && sourceFileExists(source.filePath)) {
      embedded = _safeFileName(
        source.fileName,
        '${_slug(source.title)}.${source.origin}',
      );
      entries['fichiers/${source.id}/$embedded'] = source.filePath!;
    }
    final payload = <String, Object?>{
      'format': 'mnemo.study',
      'version': 1,
      'exportedAt': toIso(DateTime.now()),
      if (source != null) 'source': _sourcePayload(source, embeddedFile: embedded),
      'sets': [set.toMap()],
    };
    final manifest = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)),
    );
    if (entries.isNotEmpty && backupZipSupported) {
      final zipPath = await buildShareZip(
        zipName: '${_slug(set.title)}.zip',
        manifestName: 'cours.json',
        manifest: manifest,
        files: entries,
      );
      if (zipPath == null) {
        throw StateError('Impossible de préparer l\'archive du cours.');
      }
      await _sharePath(
        path: zipPath,
        mimeType: 'application/zip',
        text: 'Cours Memora Prime — ${set.title} (supports + fichier d\'origine)',
      );
      return;
    }
    await _share(
      filename: '${_slug(set.title)}.json',
      bytes: manifest,
      mimeType: 'application/json',
      text: 'Support Memora Prime — ${set.title}',
    );
  }

  /// Le chemin local du fichier d'origine ne doit pas partir dans un partage
  /// ni dans une sauvegarde : il n'a de sens que sur cet appareil. Quand le
  /// fichier est joint à l'archive, seule son existence est signalée, pour
  /// que l'import sache le rattacher au cours.
  static Map<String, Object?> _sourcePayload(SourceDoc source, {String? embeddedFile}) {
    final map = source.toMap()..remove('filePath');
    if (embeddedFile != null) map['file'] = {'name': embeddedFile};
    return map;
  }

  static Future<void> shareBackup({
    required List<SourceDoc> sources,
    required List<StudySet> sets,
    required List<Exam> exams,
    bool withFiles = false,
  }) async {
    final entries = <String, String>{};
    final sourceMaps = <Map<String, Object?>>[];
    for (final source in sources) {
      String? embedded;
      if (withFiles && sourceFileExists(source.filePath)) {
        embedded = _safeFileName(
          source.fileName,
          '${_slug(source.title)}.${source.origin}',
        );
        entries['fichiers/${source.id}/$embedded'] = source.filePath!;
      }
      sourceMaps.add(_sourcePayload(source, embeddedFile: embedded));
    }
    final payload = <String, Object?>{
      'format': 'mnemo.backup',
      'version': 1,
      'exportedAt': toIso(DateTime.now()),
      'sources': sourceMaps,
      'sets': sets.map((set) => set.toMap()).toList(),
      'exams': exams.map((exam) => exam.toMap()).toList(),
    };
    final manifest = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)),
    );
    if (entries.isNotEmpty && backupZipSupported) {
      final zipPath = await buildShareZip(
        zipName: 'memora-prime-sauvegarde.zip',
        manifestName: 'sauvegarde.json',
        manifest: manifest,
        files: entries,
      );
      if (zipPath == null) {
        throw StateError('Impossible de préparer l\'archive de sauvegarde.');
      }
      await _sharePath(
        path: zipPath,
        mimeType: 'application/zip',
        text: 'Sauvegarde Memora Prime (avec les fichiers des cours)',
      );
      return;
    }
    await _share(
      filename: 'memora-prime-sauvegarde.json',
      bytes: manifest,
      mimeType: 'application/json',
      text: 'Sauvegarde Memora Prime',
    );
  }

  static Future<void> shareStudySetPdf(StudySet set) async {
    final bytes = await buildStudySetPdf(set);
    await _share(
      filename: '${_slug(set.title)}.pdf',
      bytes: bytes,
      mimeType: 'application/pdf',
      text: 'Memora Prime — ${set.title}',
    );
  }

  static const _mimeByOrigin = <String, String>{
    'pdf': 'application/pdf',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'txt': 'text/plain',
  };

  /// Partage le fichier d'origine tel quel : un PowerPoint reste un
  /// PowerPoint, un Word reste un Word. Pas de PDF vide à la sortie.
  static Future<void> shareSourceFile(SourceDoc source) async {
    final path = source.filePath;
    if (sourceFileExists(path)) {
      final bytes = await readSourceFile(path);
      if (bytes != null && bytes.isNotEmpty) {
        final rawName = source.fileName?.trim() ?? '';
        final name = rawName.isEmpty
            ? '${_slug(source.title)}.${source.origin}'
            : rawName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        await _share(
          filename: name,
          bytes: bytes,
          mimeType: _mimeByOrigin[source.origin] ?? 'application/octet-stream',
          text: 'Cours Memora Prime — ${source.title}',
        );
        return;
      }
    }
    // Fichier d'origine absent : on partage au moins le texte extrait,
    // plutôt qu'un document vide.
    final text = source.text.trim();
    if (text.isEmpty) {
      throw StateError('Aucun fichier ni texte à partager pour ce cours.');
    }
    await _share(
      filename: '${_slug(source.title)}.txt',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'text/plain',
      text: 'Cours Memora Prime — ${source.title}',
    );
  }

  static Future<Uint8List> buildStudySetPdf(StudySet set) async {
    await _ensureFonts();
    final document = pw.Document(
      title: set.title,
      author: 'Memora Prime',
      theme: pw.ThemeData.withFont(base: _regular, bold: _bold),
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
        header: (context) => _header(set.title, set.subject),
        footer: _footer,
        build: (context) => _setWidgets(set),
      ),
    );
    return document.save();
  }

  static pw.Widget _header(String title, String subject) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 18),
      padding: const pw.EdgeInsets.only(bottom: 10),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300))),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('MEMORA PRIME', style: pw.TextStyle(fontSize: 9, letterSpacing: 2, color: PdfColors.grey600)),
              pw.SizedBox(height: 4),
              pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Text(subject, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        ],
      ),
    );
  }

  static pw.Widget _footer(pw.Context context) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      margin: const pw.EdgeInsets.only(top: 12),
      child: pw.Text(
        'Memora Prime · ${context.pageNumber}/${context.pagesCount}',
        style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
      ),
    );
  }

  static List<pw.Widget> _setWidgets(StudySet set) {
    switch (set.kind) {
      case StudyKind.summary:
      case StudyKind.fiche:
        return _markdownWidgets(set.content ?? '');
      case StudyKind.flashcards:
        return [
          pw.Text('${set.cards.length} cartes', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey600)),
          pw.SizedBox(height: 12),
          for (var index = 0; index < set.cards.length; index++) ...[
            pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(bottom: 10),
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('${index + 1}. ${set.cards[index].front}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                  pw.SizedBox(height: 4),
                  pw.Text(set.cards[index].back, style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
          ],
        ];
      case StudyKind.quiz:
        return [
          pw.Text('${set.questions.length} questions', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey600)),
          pw.SizedBox(height: 12),
          for (var index = 0; index < set.questions.length; index++) ...[
            pw.Text('${index + 1}. ${set.questions[index].question}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.SizedBox(height: 4),
            for (var option = 0; option < set.questions[index].options.length; option++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 14, bottom: 2),
                child: pw.Text(
                  '${String.fromCharCode(65 + option)}. ${set.questions[index].options[option]}'
                  // ⚠️ Manrope ne contient pas le glyphe « ✓ » : le PDF
                  // l'afficherait vide. Un libellé texte reste lisible partout.
                  '${set.questions[index].correct.contains(option) ? '  (correcte)' : ''}',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: set.questions[index].correct.contains(option) ? pw.FontWeight.bold : pw.FontWeight.normal,
                    color: set.questions[index].correct.contains(option) ? PdfColors.green800 : PdfColors.black,
                  ),
                ),
              ),
            if (set.questions[index].explanation.isNotEmpty) ...[
              pw.SizedBox(height: 4),
              pw.Text(
                set.questions[index].explanation,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            ],
            pw.SizedBox(height: 12),
          ],
        ];
      case StudyKind.exercises:
        return [
          for (var index = 0; index < set.exercises.length; index++) ...[
            pw.Text(
              'Exercice ${index + 1}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
            ),
            pw.SizedBox(height: 3),
            ..._markdownWidgets(set.exercises[index].question),
            pw.SizedBox(height: 4),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(5)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Correction',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
                  ),
                  pw.SizedBox(height: 4),
                  ..._markdownWidgets(set.exercises[index].answer),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
          ],
        ];
    }
  }

  static List<pw.Widget> _markdownWidgets(String markdown) {
    final widgets = <pw.Widget>[];
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(pw.SizedBox(height: 8));
        continue;
      }
      if (trimmed.startsWith('### ')) {
        widgets.add(pw.Text(_cleanInline(trimmed.substring(4)), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)));
      } else if (trimmed.startsWith('## ')) {
        widgets.add(pw.SizedBox(height: 6));
        widgets.add(pw.Text(_cleanInline(trimmed.substring(3)), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)));
        widgets.add(pw.SizedBox(height: 3));
      } else if (trimmed.startsWith('# ')) {
        widgets.add(pw.Text(_cleanInline(trimmed.substring(2)), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18)));
        widgets.add(pw.SizedBox(height: 6));
      } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 6, bottom: 2),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(width: 12, child: pw.Text('•', style: const pw.TextStyle(fontSize: 10))),
                pw.Expanded(child: pw.Text(_cleanInline(trimmed.substring(2)), style: const pw.TextStyle(fontSize: 10.5))),
              ],
            ),
          ),
        );
      } else if (trimmed.startsWith('> ')) {
        widgets.add(
          pw.Container(
            margin: const pw.EdgeInsets.symmetric(vertical: 4),
            padding: const pw.EdgeInsets.only(left: 10),
            decoration: const pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: PdfColors.grey400, width: 2))),
            child: pw.Text(_cleanInline(trimmed.substring(2)), style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700, fontStyle: pw.FontStyle.italic)),
          ),
        );
      } else {
        widgets.add(pw.Text(_cleanInline(trimmed), style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2)));
      }
    }
    return widgets;
  }

  static String _cleanInline(String value) {
    return value
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (match) => match.group(1) ?? '')
        .replaceAll('**', '')
        .replaceAll('__', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'(?<!\w)[*_]|[*_](?!\w)'), '');
  }
}
