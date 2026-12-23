import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/services/document_parser.dart';

void main() {
  group('Document Word', () {
    test('relit les titres, paragraphes, listes, tableaux et images', () {
      final bytes = _zip({
        'word/document.xml': '''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Anatomie du cœur</w:t></w:r></w:p>
    <w:p><w:r><w:t>Le cœur possède quatre cavités.</w:t></w:r></w:p>
    <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Oreillette droite</w:t></w:r></w:p>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:t>Ventricule</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Paroi épaisse</w:t></w:r></w:p></w:tc>
      </w:tr>
    </w:tbl>
  </w:body>
</w:document>''',
      }, binaries: {
        'word/media/image1.png': <int>[137, 80, 78, 71],
      });

      final document = parseDocx(bytes);

      expect(document.blocks.first.kind, DocumentBlockKind.heading);
      expect(document.blocks.first.level, 1);
      expect(document.blocks.first.text, 'Anatomie du cœur');
      expect(
        document.blocks.any((block) => block.text == 'Le cœur possède quatre cavités.'),
        isTrue,
      );
      expect(
        document.blocks.any(
          (block) =>
              block.kind == DocumentBlockKind.bullet &&
              block.text == 'Oreillette droite',
        ),
        isTrue,
      );
      expect(
        document.blocks.any((block) => block.text == 'Ventricule   ·   Paroi épaisse'),
        isTrue,
      );
      expect(document.images, hasLength(1));
      expect(document.isPresentation, isFalse);
    });

    test('un fichier sans document.xml est refusé', () {
      expect(
        () => parseDocx(_zip({'word/styles.xml': '<w:styles/>'})),
        throwsFormatException,
      );
    });
  });

  group('Document PowerPoint', () {
    test('reconstruit les diapositives et leurs images', () {
      final bytes = _zip(
        {
          'ppt/slides/slide1.xml': '''
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
       xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld>
    <p:spTree>
      <p:sp>
        <p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
        <p:txBody><a:p><a:r><a:t>Le système nerveux</a:t></a:r></a:p></p:txBody>
      </p:sp>
      <p:sp>
        <p:nvSpPr><p:nvPr><p:ph type="body"/></p:nvPr></p:nvSpPr>
        <p:txBody>
          <a:p><a:r><a:t>Neurone</a:t></a:r></a:p>
          <a:p><a:r><a:t>Synapse</a:t></a:r></a:p>
        </p:txBody>
      </p:sp>
    </p:spTree>
  </p:cSld>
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
          'ppt/slides/_rels/slide1.xml.rels': '''
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId2" Target="../media/pic1.png" Type="image"/>
</Relationships>''',
        },
        binaries: {
          'ppt/media/pic1.png': <int>[137, 80, 78, 71],
        },
      );

      final document = parsePptx(bytes);

      expect(document.isPresentation, isTrue);
      expect(document.slides, hasLength(2));
      expect(document.slides!.first.title, 'Le système nerveux');
      expect(document.slides!.first.lines, ['Neurone', 'Synapse']);
      expect(document.slides!.first.images, hasLength(1));
      expect(document.slides!.last.title, 'Réflexe myotatique');
    });

    test('une présentation vide est refusée', () {
      expect(() => parsePptx(_zip({'ppt/presentation.xml': '<p/>'})), throwsFormatException);
    });
  });

  test('le texte brut devient des paragraphes', () {
    final document = parsePlainText('Première ligne\n\nDeuxième ligne');
    expect(document.blocks.map((block) => block.text), ['Première ligne', 'Deuxième ligne']);
  });
}

Uint8List _zip(Map<String, String> textFiles, {Map<String, List<int>> binaries = const {}}) {
  final archive = Archive();
  textFiles.forEach((name, content) {
    archive.addFile(ArchiveFile.string(name, content));
  });
  binaries.forEach((name, content) {
    archive.addFile(ArchiveFile.bytes(name, content));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
