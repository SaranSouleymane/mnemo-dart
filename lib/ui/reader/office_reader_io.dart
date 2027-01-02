import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme.dart';
import '../widgets/common.dart';

/// webview_flutter n'a pas d'implémentation bureau : sur PC, les documents
/// Office s'affichent via le texte extrait (repli de source_reader_screen).
final bool officeReaderSupported =
    !Platform.isWindows && !Platform.isLinux && !Platform.isMacOS;

/// Le pont JS reçoit le fichier par morceaux de 48 Ko bruts (64 Ko en base64),
/// ce qui reste loin de la limite des canaux de plateforme.
const int _chunkBytes = 48 * 1024;
const int _maxFileBytes = 128 * 1024 * 1024;

const String _mammothThemeCss = '''
:root{
  --bg:#F7F8F6;--desk:#F0F2EF;--paper:#FFFFFF;--surface:#FFFFFF;
  --surface2:#E6F2EE;--ink:#18211E;--muted:#67716D;--line:#E6E9E5;
  --accent:#166B5A;--accent-ink:#FFFFFF;--mark:#F6E3B8;--mark-on:#E7B96B;
}
html[data-theme="sombre"],html[data-theme="dark"]{
  --bg:#0F1714;--desk:#0B120F;--paper:#141D19;--surface:#18231F;
  --surface2:#1E2B26;--ink:#E9F1ED;--muted:#98A8A1;--line:#2A3833;
  --accent:#3FA88F;--accent-ink:#08110E;--mark:#5C4720;--mark-on:#C69A4B;
}
#editeur,#onglet-carte,#panneau-carte{display:none!important;}
''';

const String _slidesThemeCss = '''
:root{
  --color-bg:#F0F2EF;--color-stage:#F0F2EF;--color-fg:#18211E;
  --color-surface:#FFFFFF;--color-line:#E6E9E5;--color-muted:#67716D;
  --color-accent:#166B5A;--color-accent-ink:#FFFFFF;
}
html[data-theme="sombre"]{
  --color-bg:#0B120F;--color-stage:#0B120F;--color-fg:#E9F1ED;
  --color-surface:#141D19;--color-line:#2A3833;--color-muted:#98A8A1;
  --color-accent:#3FA88F;--color-accent-ink:#08110E;
}
''';

/// Bouton flottant « Flashcard IA » ajouté au lecteur PowerPoint quand un
/// passage est sélectionné (son interface ne propose que « Copier »).
const String _scriptSelectionPptx = r'''
(function(){
  if (window.__mnemoSelection) return;
  window.__mnemoSelection = true;
  var style = document.createElement('style');
  style.textContent =
    '#mnemo-flashcard{position:fixed;left:50%;bottom:168px;transform:translateX(-50%);' +
    'z-index:2147483000;display:none;align-items:center;gap:6px;padding:9px 14px;border:0;' +
    'border-radius:999px;background:var(--color-accent,#166B5A);color:var(--color-accent-ink,#fff);' +
    'font:600 13px/1.2 system-ui,-apple-system,Segoe UI,sans-serif;box-shadow:0 8px 22px rgba(0,0,0,.28);' +
    'cursor:pointer;white-space:nowrap}' +
    '#mnemo-flashcard svg{width:16px;height:16px;flex:none}';
  document.head.appendChild(style);
  var bouton = document.createElement('button');
  bouton.id = 'mnemo-flashcard';
  bouton.type = 'button';
  bouton.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" ' +
    'stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"></path></svg>' +
    '<span>Flashcard IA</span>';
  document.body.appendChild(bouton);
  var dernier = '';
  var minuteur = null;
  function selection() {
    var sel = window.getSelection();
    if (!sel || sel.isCollapsed) return '';
    var root = document.getElementById('root');
    if (!root || !sel.anchorNode || !root.contains(sel.anchorNode)) return '';
    return String(sel.toString() || '').replace(/\s+/g, ' ').trim();
  }
  function afficher(visible) { bouton.style.display = visible ? 'inline-flex' : 'none'; }
  function maj() {
    var texte = selection();
    if (texte.length >= 2) {
      if (minuteur) { clearTimeout(minuteur); minuteur = null; }
      dernier = texte;
      afficher(true);
    } else if (dernier) {
      if (minuteur) clearTimeout(minuteur);
      minuteur = setTimeout(function(){
        minuteur = null;
        if (selection().length >= 2) return;
        dernier = '';
        afficher(false);
      }, 450);
    }
  }
  function envoyer(e) {
    if (e) { e.preventDefault(); e.stopPropagation(); }
    var texte = selection() || dernier;
    if (!texte) return;
    try { console.log('ARDOISE:' + JSON.stringify({type:'carte', texte: texte})); } catch (err) {}
    try { window.getSelection().removeAllRanges(); } catch (err) {}
    dernier = '';
    afficher(false);
  }
  bouton.addEventListener('pointerdown', envoyer);
  bouton.addEventListener('touchstart', envoyer, {passive:false});
  bouton.addEventListener('click', envoyer);
  document.addEventListener('selectionchange', maj);
  maj();
})();
''';

/// Affiche un .docx ou un .pptx avec le même lecteur hors-ligne que Memora :
/// une page HTML autonome (mammoth / rendu pptx embarqués) chargée depuis les
/// assets, alimentée en base64 via `window.ardoise`.
class OfficeReader extends StatefulWidget {
  const OfficeReader({
    super.key,
    required this.asset,
    required this.fileName,
    required this.bytes,
    required this.fallback,
    this.dark = false,
    this.onFlashcard,
  });

  /// `assets/readers/docx.html` ou `assets/readers/pptx.html`.
  final String asset;
  final String fileName;
  final Uint8List bytes;

  /// Affiché si le lecteur n'arrive pas à démarrer.
  final Widget fallback;
  final bool dark;

  /// Reçoit le passage sélectionné pour générer des flashcards avec l'IA.
  final void Function(String texte)? onFlashcard;

  @override
  State<OfficeReader> createState() => _OfficeReaderState();
}

class _OfficeReaderState extends State<OfficeReader> {
  late final WebViewController _controller;
  bool _sent = false;
  double _progress = 0;
  String? _error;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setOnConsoleMessage(_surConsole)
      ..setBackgroundColor(
        widget.dark ? const Color(0xFF0B120F) : const Color(0xFFF0F2EF),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) {
              _fail('Impossible d\'ouvrir le lecteur.');
            }
          },
        ),
      );
    _start();
  }

  /// Le lecteur HTML signale la sélection par `ARDOISE:{"type":"carte",…}`.
  void _surConsole(JavaScriptConsoleMessage message) {
    const prefixe = 'ARDOISE:';
    final texte = message.message;
    if (!texte.startsWith(prefixe)) return;
    try {
      final data = jsonDecode(texte.substring(prefixe.length));
      if (data is! Map || data['type'] != 'carte') return;
      final selection = (data['texte'] as String?)?.trim() ?? '';
      if (selection.isEmpty) return;
      try {
        _controller.runJavaScript('window.getSelection().removeAllRanges();');
      } catch (_) {}
      widget.onFlashcard?.call(selection);
    } catch (_) {}
  }

  Future<void> _start() async {
    if (widget.bytes.length > _maxFileBytes) {
      _fail(
        'Ce fichier dépasse 128 Mo. Allège les images ou scinde le document.',
      );
      return;
    }
    try {
      // Un fichier local (et non file:///android_asset) : les WebView
      // récentes refusent les URL d'assets par défaut sur Android.
      final html = await rootBundle.loadString(widget.asset);
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, 'mnemo_${p.basename(widget.asset)}'));
      await file.writeAsString(html, flush: true);
      await _controller.loadFile(file.path);
    } catch (_) {
      _fail('Le lecteur n\'est pas disponible sur cet appareil.');
      return;
    }
    for (var attempt = 0; attempt < 100 && mounted && !_failed; attempt++) {
      if (await _bridgeReady()) {
        await _injectTheme();
        await _sendFile();
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (mounted && !_failed) _fail('Le lecteur n\'a pas pu démarrer.');
  }

  Future<bool> _bridgeReady() async {
    try {
      final result = await _controller.runJavaScriptReturningResult(
        'typeof window.ardoise',
      );
      return result.toString().contains('object');
    } catch (_) {
      return false;
    }
  }

  Future<void> _injectTheme() async {
    final pptx = widget.asset.contains('pptx');
    final css = pptx ? _slidesThemeCss : _mammothThemeCss;
    try {
      await _controller.runJavaScript('''
(function(){
  var style = document.createElement('style');
  style.textContent = ${jsonEncode(css)};
  document.head.appendChild(style);
})();
''');
      if (pptx) {
        await _controller.runJavaScript(_scriptSelectionPptx);
      } else {
        await _controller.runJavaScript('''
(function(){
  var bouton = document.getElementById('carte');
  if (bouton) bouton.textContent = 'Flashcard IA';
})();
''');
      }
    } catch (_) {}
  }

  Future<void> _sendFile() async {
    try {
      await _controller.runJavaScript(
        'window.ardoise.begin(${jsonEncode(widget.fileName)}, ${widget.dark}, ${widget.bytes.length})',
      );
      final total = widget.bytes.length;
      for (var offset = 0; offset < total; offset += _chunkBytes) {
        final end = math.min(offset + _chunkBytes, total);
        final chunk = base64Encode(
          Uint8List.sublistView(widget.bytes, offset, end),
        );
        await _controller.runJavaScript('window.ardoise.push("$chunk")');
        if (!mounted) return;
        setState(() => _progress = end / total);
      }
      await _controller.runJavaScript('window.ardoise.end()');
      if (mounted) setState(() => _sent = true);
    } catch (_) {
      _fail('La lecture du document a échoué.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _failed = true;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: MnemoColors.sandSoft,
            child: Text(
              _error ?? 'Lecteur indisponible.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: MnemoColors.sandInk,
              ),
            ),
          ),
          Expanded(child: widget.fallback),
        ],
      );
    }
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _controller)),
        if (!_sent)
          Positioned.fill(
            child: ColoredBox(
              color: estBureau(context)
                  ? MnemoColors.background
                  : MnemoColors.surface,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(strokeWidth: 2.6),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Ouverture du document…',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (_progress > 0) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: 180,
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
