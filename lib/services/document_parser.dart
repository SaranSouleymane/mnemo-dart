import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

enum DocumentBlockKind { heading, paragraph, bullet }

class DocumentBlock {
  const DocumentBlock(
    this.text, {
    this.kind = DocumentBlockKind.paragraph,
    this.level = 0,
  });

  final String text;
  final DocumentBlockKind kind;
  final int level;
}

class SlidePage {
  const SlidePage({
    this.title = '',
    this.lines = const [],
    this.images = const [],
  });

  final String title;
  final List<String> lines;
  final List<Uint8List> images;
}

class ParsedDocument {
  const ParsedDocument({this.blocks = const [], this.images = const [], this.slides});

  final List<DocumentBlock> blocks;
  final List<Uint8List> images;
  final List<SlidePage>? slides;

  bool get isPresentation => slides != null;
}

/// Relit le fichier d'origine pour l'afficher dans l'application.
/// La mise en page complexe (colonnes, zones de texte superposées, SmartArt)
/// est simplifiée : titres, paragraphes, listes, tableaux et images.
ParsedDocument parseOfficeDocument(String origin, Uint8List bytes) {
  switch (origin) {
    case 'docx':
      return parseDocx(bytes);
    case 'pptx':
      return parsePptx(bytes);
    default:
      return parsePlainText(utf8.decode(bytes, allowMalformed: true));
  }
}

ParsedDocument parsePlainText(String text) {
  final blocks = <DocumentBlock>[];
  for (final line in text.split(RegExp(r'\r?\n'))) {
    final clean = line.trim();
    if (clean.isNotEmpty) blocks.add(DocumentBlock(clean));
  }
  return ParsedDocument(blocks: blocks);
}

ParsedDocument parseDocx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final document = _archiveText(archive, 'word/document.xml');
  if (document == null) {
    throw const FormatException('Document Word illisible.');
  }
  final xml = XmlDocument.parse(document);
  final body = _firstDescendant(xml.rootElement, 'body');
  if (body == null) throw const FormatException('Document Word vide.');
  return ParsedDocument(
    blocks: _docxBody(body),
    images: _mediaImages(archive, 'word/media/'),
  );
}

ParsedDocument parsePptx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final slideFiles = <({int number, ArchiveFile file})>[];
  for (final file in archive.files) {
    final match = RegExp(r'^ppt/slides/slide(\d+)\.xml$').firstMatch(file.name);
    if (match != null) {
      slideFiles.add((number: int.parse(match.group(1)!), file: file));
    }
  }
  if (slideFiles.isEmpty) {
    throw const FormatException('Présentation PowerPoint illisible.');
  }
  slideFiles.sort((a, b) => a.number.compareTo(b.number));
  var imageBudget = 12;
  final slides = <SlidePage>[];
  for (final slide in slideFiles) {
    final raw = utf8.decode(slide.file.content, allowMalformed: true);
    final xml = XmlDocument.parse(raw);
    var title = '';
    final lines = <String>[];
    for (final shape in _descendants(xml.rootElement, 'sp')) {
      final placeholder = _firstDescendant(shape, 'ph');
      final placeholderType = _attr(placeholder, 'type');
      final isTitle =
          placeholderType == 'title' || placeholderType == 'ctrTitle';
      final paragraphs = <String>[];
      for (final paragraph in _descendants(shape, 'p')) {
        final text = _pptxParagraphText(paragraph);
        if (text.isNotEmpty) paragraphs.add(text);
      }
      if (paragraphs.isEmpty) continue;
      if (isTitle && title.isEmpty) {
        title = paragraphs.join(' ');
        if (paragraphs.length > 1) lines.addAll(paragraphs.skip(1));
      } else {
        lines.addAll(paragraphs);
      }
    }
    final images = _slideImages(archive, slide.number);
    final kept = images.take(imageBudget).toList();
    imageBudget -= kept.length;
    slides.add(SlidePage(title: title, lines: lines, images: kept));
  }
  return ParsedDocument(slides: slides);
}

List<DocumentBlock> _docxBody(XmlElement body) {
  final blocks = <DocumentBlock>[];
  for (final node in body.children) {
    if (node is! XmlElement) continue;
    switch (node.name.local) {
      case 'p':
        final block = _docxParagraph(node);
        if (block != null) blocks.add(block);
        break;
      case 'tbl':
        blocks.addAll(_docxTable(node));
        break;
      case 'sdt':
        final content = _child(node, 'sdtContent');
        if (content != null) blocks.addAll(_docxBody(content));
        break;
    }
  }
  return blocks;
}

DocumentBlock? _docxParagraph(XmlElement paragraph) {
  final text = _docxText(paragraph);
  if (text.isEmpty) return null;
  final props = _child(paragraph, 'pPr');
  final level = _docxHeadingLevel(props);
  if (level > 0) {
    return DocumentBlock(text, kind: DocumentBlockKind.heading, level: level);
  }
  if (props != null && _child(props, 'numPr') != null) {
    return DocumentBlock(text, kind: DocumentBlockKind.bullet);
  }
  return DocumentBlock(text);
}

int _docxHeadingLevel(XmlElement? props) {
  if (props == null) return 0;
  final style = _child(props, 'pStyle');
  final value = _attr(style, 'val').toLowerCase().replaceAll(' ', '');
  final numbered = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (value.startsWith('heading') || value.startsWith('titre')) {
    return (int.tryParse(numbered) ?? 1).clamp(1, 3);
  }
  if (value == 'title' || value == 'titre') return 1;
  final outline = _child(props, 'outlineLvl');
  final outlineValue = int.tryParse(_attr(outline, 'val'));
  if (outlineValue != null && outlineValue < 9) return (outlineValue + 1).clamp(1, 3);
  return 0;
}

String _docxText(XmlElement paragraph) {
  final buffer = StringBuffer();
  for (final element in paragraph.descendants.whereType<XmlElement>()) {
    switch (element.name.local) {
      case 't':
        buffer.write(element.innerText);
        break;
      case 'tab':
        buffer.write('    ');
        break;
      case 'br':
      case 'cr':
        buffer.write('\n');
        break;
    }
  }
  return buffer.toString().replaceAll(RegExp(r'[ \t]+\n'), '\n').trim();
}

List<DocumentBlock> _docxTable(XmlElement table) {
  final blocks = <DocumentBlock>[];
  for (final row in _children(table, 'tr')) {
    final cells = <String>[];
    for (final cell in _children(row, 'tc')) {
      final text = _children(cell, 'p')
          .map(_docxText)
          .where((value) => value.isNotEmpty)
          .join(' ');
      if (text.isNotEmpty) cells.add(text);
    }
    if (cells.isNotEmpty) blocks.add(DocumentBlock(cells.join('   ·   ')));
  }
  return blocks;
}

String _pptxParagraphText(XmlElement paragraph) {
  final buffer = StringBuffer();
  for (final element in paragraph.descendants.whereType<XmlElement>()) {
    if (element.name.local == 't') buffer.write(element.innerText);
    if (element.name.local == 'br') buffer.write('\n');
  }
  return buffer.toString().trim();
}

List<Uint8List> _slideImages(Archive archive, int slideNumber) {
  final rels = _archiveText(
    archive,
    'ppt/slides/_rels/slide$slideNumber.xml.rels',
  );
  if (rels == null) return const [];
  final xml = XmlDocument.parse(rels);
  final images = <Uint8List>[];
  for (final relation in _descendants(xml.rootElement, 'Relationship')) {
    final target = _attr(relation, 'Target');
    if (!target.contains('media/')) continue;
    final resolved = p.posix.normalize(p.posix.join('ppt/slides', target));
    final file = _archiveFile(archive, resolved);
    if (file == null || file.content.length > 8 * 1024 * 1024) continue;
    if (!_isImageName(file.name)) continue;
    images.add(Uint8List.fromList(file.content));
    if (images.length >= 3) break;
  }
  return images;
}

List<Uint8List> _mediaImages(Archive archive, String prefix) {
  final images = <Uint8List>[];
  for (final file in archive.files) {
    if (!file.name.startsWith(prefix) || !_isImageName(file.name)) continue;
    if (file.content.length > 8 * 1024 * 1024) continue;
    images.add(Uint8List.fromList(file.content));
    if (images.length >= 12) break;
  }
  return images;
}

bool _isImageName(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.bmp');
}

ArchiveFile? _archiveFile(Archive archive, String name) {
  for (final file in archive.files) {
    if (file.name == name) return file;
  }
  return null;
}

String? _archiveText(Archive archive, String name) {
  final file = _archiveFile(archive, name);
  if (file == null) return null;
  return utf8.decode(file.content, allowMalformed: true);
}

Iterable<XmlElement> _descendants(XmlElement root, String local) {
  return root.descendants
      .whereType<XmlElement>()
      .where((element) => element.name.local == local);
}

Iterable<XmlElement> _children(XmlElement root, String local) {
  return root.children
      .whereType<XmlElement>()
      .where((element) => element.name.local == local);
}

XmlElement? _child(XmlElement root, String local) {
  for (final element in _children(root, local)) {
    return element;
  }
  return null;
}

XmlElement? _firstDescendant(XmlElement root, String local) {
  for (final element in _descendants(root, local)) {
    return element;
  }
  return null;
}

String _attr(XmlElement? element, String name) {
  if (element == null) return '';
  return element.getAttribute(name) ??
      element.getAttribute('w:$name') ??
      element.getAttribute('r:$name') ??
      '';
}
