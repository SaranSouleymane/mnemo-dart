import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../services/fenetre.dart'
    if (dart.library.io) '../../services/fenetre_io.dart';
import '../../state/app_state.dart';
import '../settings_screen.dart';
import 'common.dart';

/// État partagé entre la barre de titre et la coque : la navigation latérale
/// est déployée (~240 px) ou réduite à ses icônes (~48 px).
class EtatNavigation {
  static final ValueNotifier<bool> reduite = ValueNotifier<bool>(false);
}

/// Recherche globale de la barre de titre, lue par l'écran Cours.
class RechercheGlobale {
  static final TextEditingController controleur = TextEditingController();
  static final FocusNode focus = FocusNode();
}

/// Encadre l'application sur Windows : barre de titre Fluent maison en haut
/// (navigation, recherche globale, profil, boutons système) puis le contenu.
/// Placé au-dessus du Navigator (MaterialApp.builder) pour rester visible sur
/// tous les écrans, y compris les pages poussées et les sessions.
class CadreFenetre extends StatelessWidget {
  const CadreFenetre({super.key, required this.child, required this.navigatorCle});

  final Widget child;
  final GlobalKey<NavigatorState> navigatorCle;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          final app = context.read<AppState>();
          if (app.ready && app.fatalError == null && !app.locked) {
            RechercheGlobale.focus.requestFocus();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Column(
          children: [
            // La barre est au-dessus du Navigator : un Overlay local permet
            // aux info-bulles et au champ de recherche d'afficher leurs
            // superpositions (sans écrêtage, elles débordent sur le contenu).
            SizedBox(
              height: 40,
              width: double.infinity,
              child: Overlay(
                clipBehavior: Clip.none,
                initialEntries: [
                  OverlayEntry(
                    builder: (_) => _BarreTitre(navigatorCle: navigatorCle),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _BarreTitre extends StatefulWidget {
  const _BarreTitre({required this.navigatorCle});

  final GlobalKey<NavigatorState> navigatorCle;

  @override
  State<_BarreTitre> createState() => _BarreTitreState();
}

class _BarreTitreState extends State<_BarreTitre> {
  bool _maximisee = false;
  late final void Function() _ecoute = _majEtat;

  @override
  void initState() {
    super.initState();
    ecouterFenetre(_ecoute);
    _majEtat();
  }

  @override
  void dispose() {
    oublierEcouteFenetre(_ecoute);
    super.dispose();
  }

  void _majEtat() {
    fenetreMaximisee().then((max) {
      if (mounted && max != _maximisee) setState(() => _maximisee = max);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final coque = app.ready && app.fatalError == null && !app.locked;
    return Material(
      color: MnemoColors.background,
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: MnemoColors.border)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 4),
            if (coque)
              ValueListenableBuilder<bool>(
                valueListenable: EtatNavigation.reduite,
                builder: (context, reduite, _) => _BoutonBarre(
                  icone: Icons.menu_rounded,
                  info: reduite
                      ? 'Déployer la navigation'
                      : 'Réduire la navigation',
                  onTap: () => EtatNavigation.reduite.value = !reduite,
                ),
              ),
            ZoneDeplacement(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MnemoMark(size: 18),
                    const SizedBox(width: 7),
                    Text(
                      'Memora Prime',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: MnemoColors.text,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (coque) ...[
              const SizedBox(width: 16),
              const _ChampRecherche(),
            ],
            Expanded(child: ZoneDeplacement(child: const SizedBox.expand())),
            if (coque) ...[
              _BoutonProfil(
                onTap: () => widget.navigatorCle.currentState?.push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 1,
                height: 16,
                color: MnemoColors.border,
              ),
              const SizedBox(width: 4),
            ],
            _BoutonFenetre(
              glyphe: _GlypheFenetre.reduire,
              info: 'Réduire',
              onTap: reduireFenetre,
            ),
            _BoutonFenetre(
              glyphe: _maximisee
                  ? _GlypheFenetre.restaurer
                  : _GlypheFenetre.agrandir,
              info: _maximisee ? 'Restaurer' : 'Agrandir',
              onTap: basculerMaximiseFenetre,
            ),
            _BoutonFenetre(
              glyphe: _GlypheFenetre.fermer,
              info: 'Fermer',
              onTap: fermerFenetre,
            ),
          ],
        ),
      ),
    );
  }
}

/// Zone de glissement de la fenêtre : clic maintenu pour déplacer,
/// double-clic pour agrandir ou restaurer (comme la barre native).
class ZoneDeplacement extends StatelessWidget {
  const ZoneDeplacement({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => deplacerFenetre(),
      onDoubleTap: basculerMaximiseFenetre,
      child: child,
    );
  }
}

class _ChampRecherche extends StatelessWidget {
  const _ChampRecherche();

  @override
  Widget build(BuildContext context) {
    final controleur = RechercheGlobale.controleur;
    return Tooltip(
      message: 'Rechercher dans les cours et supports (Ctrl+F)',
      waitDuration: const Duration(milliseconds: 700),
      child: SizedBox(
        width: 300,
        height: 28,
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controleur,
          builder: (context, valeur, _) => TextField(
            controller: controleur,
            focusNode: RechercheGlobale.focus,
            textAlignVertical: TextAlignVertical.center,
            style: TextStyle(fontSize: 12.5, color: MnemoColors.text),
            decoration: InputDecoration(
              hintText: 'Rechercher  (Ctrl+F)',
              hintStyle: TextStyle(fontSize: 12.5, color: MnemoColors.textMuted),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 15,
                color: MnemoColors.textMuted,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 30,
                minHeight: 28,
              ),
              suffixIcon: valeur.text.isEmpty
                  ? null
                  : InkWell(
                      onTap: () {
                        controleur.clear();
                        RechercheGlobale.focus.requestFocus();
                      },
                      borderRadius: BorderRadius.circular(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: MnemoColors.textMuted,
                      ),
                    ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 26,
                minHeight: 28,
              ),
              isDense: true,
              filled: true,
              fillColor: MnemoColors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(color: MnemoColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(color: MnemoColors.primary, width: 1.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoutonProfil extends StatelessWidget {
  const _BoutonProfil({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Réglages',
      waitDuration: const Duration(milliseconds: 700),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        hoverColor: _survolFond(),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: MnemoColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_outline_rounded,
                size: 14,
                color: MnemoColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _survolFond() =>
    MnemoColors.isDark ? const Color(0x14FFFFFF) : const Color(0x0D000000);

class _BoutonBarre extends StatefulWidget {
  const _BoutonBarre({
    required this.icone,
    required this.info,
    required this.onTap,
  });

  final IconData icone;
  final String info;
  final VoidCallback onTap;

  @override
  State<_BoutonBarre> createState() => _BoutonBarreState();
}

class _BoutonBarreState extends State<_BoutonBarre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.info,
      waitDuration: const Duration(milliseconds: 700),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _survol ? _survolFond() : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              widget.icone,
              size: 17,
              color: MnemoColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

enum _GlypheFenetre { reduire, agrandir, restaurer, fermer }

class _BoutonFenetre extends StatefulWidget {
  const _BoutonFenetre({
    required this.glyphe,
    required this.info,
    required this.onTap,
  });

  final _GlypheFenetre glyphe;
  final String info;
  final VoidCallback onTap;

  @override
  State<_BoutonFenetre> createState() => _BoutonFenetreState();
}

class _BoutonFenetreState extends State<_BoutonFenetre> {
  bool _survol = false;

  @override
  Widget build(BuildContext context) {
    final fermeture = widget.glyphe == _GlypheFenetre.fermer;
    final fond = _survol
        ? (fermeture ? const Color(0xFFC42B1C) : _survolFond())
        : Colors.transparent;
    final teinte = _survol && fermeture
        ? Colors.white
        : (MnemoColors.isDark ? MnemoColors.text : const Color(0xFF1B1B1B));
    return Tooltip(
      message: widget.info,
      waitDuration: const Duration(milliseconds: 700),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _survol = true),
        onExit: (_) => setState(() => _survol = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: 46,
            height: 40,
            color: fond,
            alignment: Alignment.center,
            child: CustomPaint(
              size: const Size(10, 10),
              painter: _PeintreGlyphe(widget.glyphe, teinte),
            ),
          ),
        ),
      ),
    );
  }
}

class _PeintreGlyphe extends CustomPainter {
  _PeintreGlyphe(this.glyphe, this.couleur);

  final _GlypheFenetre glyphe;
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    switch (glyphe) {
      case _GlypheFenetre.reduire:
        canvas.drawLine(const Offset(0, 5), const Offset(10, 5), p);
      case _GlypheFenetre.agrandir:
        canvas.drawRect(
          const Rect.fromLTWH(0.5, 0.5, 9, 9),
          p,
        );
      case _GlypheFenetre.restaurer:
        final chemin = Path()
          ..moveTo(2.5, 1.5)
          ..lineTo(9.5, 1.5)
          ..lineTo(9.5, 7.5);
        canvas.drawPath(chemin, p);
        canvas.drawRect(const Rect.fromLTWH(0.5, 2.5, 7, 7), p);
      case _GlypheFenetre.fermer:
        canvas.drawLine(const Offset(0.5, 0.5), const Offset(9.5, 9.5), p);
        canvas.drawLine(const Offset(9.5, 0.5), const Offset(0.5, 9.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _PeintreGlyphe oldDelegate) =>
      oldDelegate.glyphe != glyphe || oldDelegate.couleur != couleur;
}
