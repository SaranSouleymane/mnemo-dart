import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mnemo_app/core/api_client.dart';
import 'package:mnemo_app/services/local_extraction.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('mnemo_extraction_');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  File write(String name, List<int> bytes) {
    final file = File(p.join(temp.path, name))..writeAsBytesSync(bytes);
    return file;
  }

  test('un TXT est découpé en parties de 8 000 caractères', () async {
    final lignes = List.generate(
      400,
      (i) => 'Ligne ${i + 1} : contenu du cours de biologie cellulaire.',
    );
    final file = write('cours.txt', utf8.encode(lignes.join('\n')));

    final result = await extraireLocalement(
      path: file.path,
      filename: 'cours.txt',
      origin: 'txt',
    );

    expect(result.kind, 'part');
    expect(result.parts.length, greaterThan(1));
    expect(result.parts.first.label, 'Partie 1');
    expect(result.parts.every((part) => part.text.length <= 8000), isTrue);
    expect(result.text, contains('Ligne 400'));
    expect(result.truncated, isFalse);
  });

  test('un TXT de plus de 500 000 caractères est conservé en entier', () async {
    final contenu = List.generate(
      14000,
      (i) => 'Ligne ${i + 1} : contenu du cours de biologie.',
    ).join('\n');
    expect(contenu.length, greaterThan(500000));
    final file = write('enorme.txt', utf8.encode(contenu));

    final result = await extraireLocalement(
      path: file.path,
      filename: 'enorme.txt',
      origin: 'txt',
    );

    expect(result.truncated, isFalse);
    expect(result.text.length, greaterThan(500000));
    expect(result.text, contains('Ligne 14000'));
    expect(result.parts.length, greaterThan(60));
  });

  test('un DOCX est relu localement en parties', () async {
    final bytes = _zip({
      'word/document.xml': '''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>La membrane plasmique sépare la cellule du milieu extérieur.</w:t></w:r></w:p>
    <w:p><w:r><w:t>Elle contrôle les échanges par transport actif et passif.</w:t></w:r></w:p>
  </w:body>
</w:document>''',
    });
    final file = write('cours.docx', bytes);

    final result = await extraireLocalement(
      path: file.path,
      filename: 'cours.docx',
      origin: 'docx',
    );

    expect(result.kind, 'part');
    expect(result.parts, hasLength(1));
    expect(result.parts.first.label, 'Partie 1');
    expect(result.text, contains('membrane plasmique'));
    expect(result.text, contains('transport actif'));
  });

  test('un PPTX est relu localement en diapositives', () async {
    final bytes = _zip({
      'ppt/slides/slide1.xml': '''
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
       xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree>
    <p:sp>
      <p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
      <p:txBody><a:p><a:r><a:t>Le système nerveux</a:t></a:r></a:p></p:txBody>
    </p:sp>
    <p:sp>
      <p:nvSpPr><p:nvPr><p:ph type="body"/></p:nvPr></p:nvSpPr>
      <p:txBody><a:p><a:r><a:t>Neurone et synapse</a:t></a:r></a:p></p:txBody>
    </p:sp>
  </p:spTree></p:cSld>
</p:sld>''',
      'ppt/slides/slide2.xml': '''
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
       xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree>
    <p:sp>
      <p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
      <p:txBody><a:p><a:r><a:t>Réflexe myotatique</a:t></a:r></a:p></p:txBody>
    </p:sp>
  </p:spTree></p:cSld>
</p:sld>''',
    });
    final file = write('cours.pptx', bytes);

    final result = await extraireLocalement(
      path: file.path,
      filename: 'cours.pptx',
      origin: 'pptx',
    );

    expect(result.kind, 'slide');
    expect(result.pages, 2);
    expect(result.parts, hasLength(2));
    expect(result.parts.first.label, 'Diapositive 1');
    expect(result.parts.first.text, contains('--- Diapositive 1 ---'));
    expect(result.parts.first.text, contains('Le système nerveux'));
    expect(result.parts.last.label, 'Diapositive 2');
    expect(result.parts.last.text, contains('Réflexe myotatique'));
  });

  test('un fichier vide, un faux PDF ou un texte trop court sont refusés', () async {
    final vide = write('vide.txt', const []);
    await _expectApiError(
      () => extraireLocalement(path: vide.path, filename: 'vide.txt', origin: 'txt'),
      'FICHIER_VIDE',
    );

    final court = write('court.txt', utf8.encode('Trop court'));
    await _expectApiError(
      () => extraireLocalement(path: court.path, filename: 'court.txt', origin: 'txt'),
      'AUCUN_TEXTE',
    );

    final fauxPdf = write('faux.pdf', utf8.encode('Ceci n\'est pas un PDF du tout.'));
    await _expectApiError(
      () => extraireLocalement(path: fauxPdf.path, filename: 'faux.pdf', origin: 'pdf'),
      'FICHIER_INVALIDE',
    );

    final tableau = write('notes.xlsx', utf8.encode('Peu importe le contenu ici.'));
    await _expectApiError(
      () => extraireLocalement(path: tableau.path, filename: 'notes.xlsx', origin: 'xlsx'),
      'FORMAT_NON_SUPPORTE',
    );
  });

  test('un PDF est extrait page par page avec son schéma', () async {
    final pdfium = File(
      p.join(
        Directory.current.path,
        '.dart_tool',
        'hooks_runner',
        'shared',
        'pdfium_dart',
        'build',
        'chromium_7811',
        'win-x64',
        'pdfium.dll',
      ),
    );
    if (!Platform.isWindows || !pdfium.existsSync()) {
      markTestSkipped('PDFium local indisponible pour ce test.');
      return;
    }
    Pdfrx.cacheDirectoryPath = temp.path;
    Pdfrx.pdfiumModulePath = pdfium.path;

    final image = img.Image(width: 400, height: 300);
    img.fill(image, color: img.ColorRgb8(180, 40, 60));
    final png = Uint8List.fromList(img.encodePng(image));

    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Padding(
          padding: const pw.EdgeInsets.all(24),
          child: pw.Text(
            'Chapitre un de biologie cellulaire : la membrane plasmique et ses transports.',
          ),
        ),
      ),
    );
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Schéma de la cellule avec ses organites principaux.'),
            pw.SizedBox(height: 12),
            pw.Image(pw.MemoryImage(png), width: 400, height: 300),
            pw.SizedBox(height: 12),
            pw.Text('Suite du cours sur les transports membranaires actifs et passifs.'),
          ],
        ),
      ),
    );
    final file = write('cours.pdf', await document.save());

    final result = await extraireLocalement(
      path: file.path,
      filename: 'cours.pdf',
      origin: 'pdf',
    );

    expect(result.kind, 'page');
    expect(result.pages, 2);
    expect(result.parts, hasLength(2));
    expect(result.parts.first.label, 'Page 1');
    expect(result.parts.first.text, contains('membrane plasmique'));
    expect(result.parts.last.label, 'Page 2');
    expect(result.parts.last.text, contains('transports membranaires'));
    expect(result.figures.map((figure) => figure.page), contains(2));
    expect(result.figures.map((figure) => figure.page), isNot(contains(1)));
    expect(result.figures.first.bytes.length, greaterThan(500));
    expect(result.figures.first.bytes[0], 0xFF);
    expect(result.figures.first.bytes[1], 0xD8);
  });
}

Future<void> _expectApiError(Future<void> Function() action, String code) async {
  try {
    await action();
    fail('Une ApiException $code était attendue.');
  } on ApiException catch (error) {
    expect(error.code, code);
  }
}

Uint8List _zip(Map<String, String> textFiles) {
  final archive = Archive();
  textFiles.forEach((name, content) {
    archive.addFile(ArchiveFile.string(name, content));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
