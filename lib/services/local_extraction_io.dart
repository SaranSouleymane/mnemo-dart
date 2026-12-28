import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

import '../core/api_client.dart';
import 'document_parser.dart';

/// L'extraction se fait sur l'appareil : le fichier ne quitte jamais le
/// téléphone, seul le texte coché part ensuite à l'IA.
const bool extractionLocaleSupported = true;

const int _maxCaracteres = 500000;
const int _taillePartie = 8000;
const int _minCaracteres = 40;
const int _maxFigures = 30;
const int _maxOctetsFigures = 3500000;
const double _couvertureFigure = 0.10;
const double _partMinImage = 0.02;
const int _largeurCible = 900;
const int _qualiteJpeg = 60;
const int _maxLegende = 160;
const int _maxLegendeSimple = 120;

enum _Format { pdf, docx, pptx, txt }

Future<ExtractResult> extraireLocalement({
  required String path,
  required String filename,
  required String origin,
}) async {
  final file = File(path);
  if (!file.existsSync()) {
    throw ApiException(
      0,
      'FICHIER_ABSENT',
      'Le fichier d\'origine n\'est plus disponible sur cet appareil.',
    );
  }
  final format = _formatDe(filename, origin);
  if (format == null) {
    throw ApiException(
      415,
      'FORMAT_NON_SUPPORTE',
      'Formats acceptés : PDF, DOCX, PPTX, TXT. Convertir les autres formats avant l\'import.',
    );
  }
  if (file.lengthSync() == 0) {
    throw ApiException(422, 'FICHIER_VIDE', 'Le fichier est vide.');
  }
  switch (format) {
    case _Format.pdf:
      return _extrairePdf(path, filename);
    case _Format.docx:
      return _extraireDocx(await file.readAsBytes(), filename);
    case _Format.pptx:
      return _extrairePptx(await file.readAsBytes(), filename);
    case _Format.txt:
      return _extraireTexte(await file.readAsBytes(), filename);
  }
}

_Format? _formatDe(String filename, String origin) {
  final ext = p.extension(filename).replaceFirst('.', '').toLowerCase();
  final cle = ext.isNotEmpty ? ext : origin.toLowerCase();
  return switch (cle) {
    'pdf' => _Format.pdf,
    'docx' => _Format.docx,
    'pptx' => _Format.pptx,
    'txt' || 'md' || 'text' => _Format.txt,
    _ => null,
  };
}

/// Même nettoyage que le serveur : les sauts de ligne superflus et les
/// caractères nuls des PDF ne doivent pas gonfler le texte envoyé à l'IA.
String _nettoyer(String texte) {
  var resultat = texte.replaceAll('\u0000', ' ');
  resultat = resultat.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  resultat = resultat.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  resultat = resultat.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return resultat.trim();
}

String _verifierEtJoindre(List<String> textes) {
  final complet = _nettoyer(
    textes.where((texte) => texte.isNotEmpty).join('\n\n'),
  );
  if (complet.length < _minCaracteres) {
    throw ApiException(
      422,
      'AUCUN_TEXTE',
      'Aucun texte exploitable trouvé. S\'il s\'agit d\'un PDF scanné, copie le texte '
          'manuellement ou utilise un PDF converti en texte.',
    );
  }
  return complet;
}

/// Tronque partie par partie pour garder des morceaux cohérents (une page
/// reste une page) sans dépasser la limite mémoire.
({List<ExtractedPart> parts, String text, bool truncated}) _limiter(
  List<ExtractedPart> parts,
) {
  final total = parts.fold<int>(0, (sum, part) => sum + part.text.length);
  final tronque = total > _maxCaracteres;
  var restant = _maxCaracteres;
  final limitees = <ExtractedPart>[];
  for (final part in parts) {
    final garde = restant < part.text.length ? restant : part.text.length;
    final morceau = garde > 0 ? part.text.substring(0, garde) : '';
    restant -= morceau.length;
    limitees.add(
      ExtractedPart(index: part.index, label: part.label, text: morceau),
    );
  }
  final text = _verifierEtJoindre([for (final part in limitees) part.text]);
  return (parts: limitees, text: text, truncated: tronque);
}

List<String> _splitText(String text, int max) {
  final morceaux = <String>[];
  var current = <String>[];
  var length = 0;
  void vider() {
    if (current.isNotEmpty) {
      morceaux.add(current.join('\n'));
      current = [];
      length = 0;
    }
  }

  for (var line in text.split(RegExp(r'\r\n|\r|\n'))) {
    while (line.length > max) {
      vider();
      morceaux.add(line.substring(0, max));
      line = line.substring(max);
    }
    if (current.isNotEmpty && length + line.length + 1 > max) {
      vider();
    }
    current.add(line);
    length += line.length + 1;
  }
  vider();
  return morceaux.where((chunk) => chunk.trim().isNotEmpty).toList();
}

List<String> _groupBlocks(List<String> blocks, int max) {
  final groups = <String>[];
  var current = <String>[];
  var length = 0;
  void vider() {
    if (current.isNotEmpty) {
      groups.add(current.join('\n'));
      current = [];
      length = 0;
    }
  }

  for (final block in blocks) {
    if (block.length > max) {
      vider();
      groups.addAll(_splitText(block, max));
      continue;
    }
    if (current.isNotEmpty && length + block.length + 1 > max) {
      vider();
    }
    current.add(block);
    length += block.length + 1;
  }
  vider();
  return groups;
}

ExtractResult _extraireTexte(Uint8List bytes, String filename) {
  var brut = utf8.decode(bytes, allowMalformed: true);
  if (brut.startsWith('\uFEFF')) brut = brut.substring(1);
  final parts = <ExtractedPart>[];
  for (final bloc in _splitText(brut, _taillePartie)) {
    final index = parts.length + 1;
    parts.add(
      ExtractedPart(index: index, label: 'Partie $index', text: _nettoyer(bloc)),
    );
  }
  final limite = _limiter(parts);
  return ExtractResult(
    text: limite.text,
    chars: limite.text.length,
    truncated: limite.truncated,
    filename: filename,
    kind: 'part',
    parts: limite.parts,
  );
}

ExtractResult _extraireDocx(Uint8List bytes, String filename) {
  final ParsedDocument document;
  try {
    document = parseDocx(bytes);
  } catch (_) {
    throw ApiException(
      422,
      'FICHIER_INVALIDE',
      'Ce fichier Office n\'est pas un fichier valide.',
    );
  }
  final blocks = [
    for (final block in document.blocks)
      if (block.text.trim().isNotEmpty) block.text,
  ];
  final parts = <ExtractedPart>[];
  for (final groupe in _groupBlocks(blocks, _taillePartie)) {
    final index = parts.length + 1;
    parts.add(
      ExtractedPart(
        index: index,
        label: 'Partie $index',
        text: _nettoyer(groupe),
      ),
    );
  }
  final limite = _limiter(parts);
  return ExtractResult(
    text: limite.text,
    chars: limite.text.length,
    truncated: limite.truncated,
    filename: filename,
    kind: 'part',
    parts: limite.parts,
  );
}

ExtractResult _extrairePptx(Uint8List bytes, String filename) {
  final ParsedDocument document;
  try {
    document = parsePptx(bytes);
  } catch (_) {
    throw ApiException(
      422,
      'FICHIER_INVALIDE',
      'Ce fichier Office n\'est pas un fichier valide.',
    );
  }
  final slides = document.slides ?? const <SlidePage>[];
  final parts = <ExtractedPart>[];
  for (var i = 0; i < slides.length; i++) {
    final slide = slides[i];
    final lignes = [
      if (slide.title.trim().isNotEmpty) slide.title.trim(),
      for (final ligne in slide.lines)
        if (ligne.trim().isNotEmpty) ligne.trim(),
    ];
    final texte = lignes.isEmpty
        ? ''
        : _nettoyer('--- Diapositive ${i + 1} ---\n${lignes.join('\n')}');
    parts.add(
      ExtractedPart(index: i + 1, label: 'Diapositive ${i + 1}', text: texte),
    );
  }
  final limite = _limiter(parts);
  return ExtractResult(
    text: limite.text,
    chars: limite.text.length,
    truncated: limite.truncated,
    filename: filename,
    pages: slides.length,
    kind: 'slide',
    parts: limite.parts,
  );
}

bool _pdfrxPret = false;

Future<void> _preparerPdfrx() async {
  if (_pdfrxPret) return;
  await pdfrxFlutterInitialize();
  _pdfrxPret = true;
}

Future<ExtractResult> _extrairePdf(String path, String filename) async {
  final bytes = await File(path).readAsBytes();
  final entete = bytes.length >= 4
      ? String.fromCharCodes(bytes.sublist(0, 4))
      : '';
  if (entete != '%PDF') {
    throw ApiException(
      422,
      'FICHIER_INVALIDE',
      'Ce fichier n\'est pas un PDF valide.',
    );
  }
  await _preparerPdfrx();
  PdfDocument? document;
  try {
    document = await PdfDocument.openFile(path);
  } on PdfPasswordException {
    throw ApiException(
      422,
      'PDF_PROTEGE',
      'Ce PDF est protégé par un mot de passe.',
    );
  } catch (_) {
    throw ApiException(
      422,
      'EXTRACTION_ECHOUEE',
      'Impossible d\'ouvrir ce PDF.',
    );
  }

  try {
    final pages = document.pages;
    final textes = <String>[];
    final parts = <ExtractedPart>[];
    for (var i = 0; i < pages.length; i++) {
      var brut = '';
      try {
        brut = (await pages[i].loadText())?.fullText ?? '';
      } catch (_) {
        brut = '';
      }
      final texte = _nettoyer(brut);
      textes.add(texte);
      parts.add(ExtractedPart(index: i + 1, label: 'Page ${i + 1}', text: texte));
    }
    final limite = _limiter(parts);
    final figures = await _extraireFigures(document, textes, path);
    return ExtractResult(
      text: limite.text,
      chars: limite.text.length,
      truncated: limite.truncated,
      filename: filename,
      pages: pages.length,
      figures: figures.figures,
      figuresTruncated: figures.tronque,
      kind: 'page',
      parts: limite.parts,
    );
  } finally {
    await document.dispose();
  }
}

class _ResultatFigures {
  const _ResultatFigures(this.figures, this.tronque);

  final List<ExtractedFigure> figures;
  final bool tronque;
}

/// Détecte les pages qui contiennent un vrai schéma : une page est retenue
/// quand la surface des images couvre au moins 10 % de la page. Les petites
/// images (logos, puces décoratives) sont ignorées.
List<int> _detecterPagesAvecImages(String path) {
  final bindings = pdfium.getPdfium(modulePath: Pdfrx.pdfiumModulePath);
  final chemin = path.toNativeUtf8();
  final document = bindings.FPDF_LoadDocument(chemin.cast<ffi.Char>(), ffi.nullptr);
  if (document == ffi.nullptr) {
    malloc.free(chemin);
    return const [];
  }
  final left = calloc<ffi.Float>();
  final bottom = calloc<ffi.Float>();
  final right = calloc<ffi.Float>();
  final top = calloc<ffi.Float>();
  try {
    final count = bindings.FPDF_GetPageCount(document);
    final pages = <int>[];
    for (var i = 0; i < count; i++) {
      final page = bindings.FPDF_LoadPage(document, i);
      if (page == ffi.nullptr) continue;
      try {
        final largeur = bindings.FPDF_GetPageWidthF(page);
        final hauteur = bindings.FPDF_GetPageHeightF(page);
        final aire = largeur * hauteur;
        if (aire <= 0) continue;
        var couvert = 0.0;
        final objets = bindings.FPDFPage_CountObjects(page);
        for (var j = 0; j < objets; j++) {
          final objet = bindings.FPDFPage_GetObject(page, j);
          if (objet == ffi.nullptr) continue;
          if (bindings.FPDFPageObj_GetType(objet) !=
              pdfium.FPDF_PAGEOBJ_IMAGE) {
            continue;
          }
          if (bindings.FPDFPageObj_GetBounds(
                objet,
                left,
                bottom,
                right,
                top,
              ) ==
              0) {
            continue;
          }
          final x1 = left.value.clamp(0.0, largeur);
          final x2 = right.value.clamp(0.0, largeur);
          final y1 = bottom.value.clamp(0.0, hauteur);
          final y2 = top.value.clamp(0.0, hauteur);
          final surface = (x2 - x1).abs() * (y2 - y1).abs();
          if (surface < aire * _partMinImage) continue;
          couvert += surface;
          if (couvert / aire >= _couvertureFigure) break;
        }
        if (couvert / aire >= _couvertureFigure) pages.add(i + 1);
      } finally {
        bindings.FPDF_ClosePage(page);
      }
    }
    return pages;
  } finally {
    calloc.free(left);
    calloc.free(bottom);
    calloc.free(right);
    calloc.free(top);
    bindings.FPDF_CloseDocument(document);
    malloc.free(chemin);
  }
}

Future<_ResultatFigures> _extraireFigures(
  PdfDocument document,
  List<String> textes,
  String path,
) async {
  List<int> pages;
  try {
    pages = await PdfrxEntryFunctions.instance.compute<String, List<int>>(
      _detecterPagesAvecImages,
      path,
    );
  } catch (_) {
    return const _ResultatFigures([], false);
  }
  if (pages.isEmpty) return const _ResultatFigures([], false);

  final figures = <ExtractedFigure>[];
  var octets = 0;
  var tronque = false;
  for (final numero in pages) {
    if (figures.length >= _maxFigures) {
      tronque = true;
      break;
    }
    if (numero < 1 || numero > document.pages.length) continue;
    final page = document.pages[numero - 1];
    final echelle = (_largeurCible / page.width).clamp(0.5, 1.6);
    final largeur = (page.width * echelle).round();
    final hauteur = (page.height * echelle).round();
    PdfImage? rendu;
    try {
      rendu = await page.render(
        fullWidth: largeur.toDouble(),
        fullHeight: hauteur.toDouble(),
      );
      if (rendu == null) continue;
      final jpeg = await compute(_encoderJpeg, (
        width: rendu.width,
        height: rendu.height,
        pixels: rendu.pixels,
      ));
      if (octets + jpeg.length > _maxOctetsFigures) {
        tronque = true;
        break;
      }
      octets += jpeg.length;
      figures.add(
        ExtractedFigure(
          page: numero,
          caption: _legende(textes[numero - 1]),
          mime: 'image/jpeg',
          bytes: jpeg,
        ),
      );
    } catch (_) {
      continue;
    } finally {
      rendu?.dispose();
    }
  }
  return _ResultatFigures(figures, tronque);
}

Uint8List _encoderJpeg(({int width, int height, Uint8List pixels}) args) {
  final image = img.Image.fromBytes(
    width: args.width,
    height: args.height,
    bytes: args.pixels.buffer,
    bytesOffset: args.pixels.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.bgra,
  );
  return img.encodeJpg(image, quality: _qualiteJpeg);
}

String _legende(String texte) {
  final lignes = [
    for (final ligne in texte.split('\n'))
      if (ligne.trim().isNotEmpty) ligne.trim(),
  ];
  final motCle = RegExp(
    r'^(figure|fig\.?|planche|tableau)\b',
    caseSensitive: false,
  );
  for (final ligne in lignes) {
    if (motCle.hasMatch(ligne)) {
      return ligne.length > _maxLegende
          ? ligne.substring(0, _maxLegende)
          : ligne;
    }
  }
  final schema = RegExp(r'^sch[ée]ma\b', caseSensitive: false);
  for (final ligne in lignes) {
    if (schema.hasMatch(ligne)) {
      return ligne.length > _maxLegende
          ? ligne.substring(0, _maxLegende)
          : ligne;
    }
  }
  if (lignes.isEmpty) return '';
  final premiere = lignes.first;
  return premiere.length > _maxLegendeSimple
      ? premiere.substring(0, _maxLegendeSimple)
      : premiere;
}
