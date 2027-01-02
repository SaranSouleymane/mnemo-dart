import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/theme.dart';
import '../services/stockage.dart';
import 'widgets/common.dart';

/// Ouvre l'explorateur du stockage. Renvoie null si l'utilisateur annule.
Future<ChoixExplorateur?> ouvrirExplorateur(
  BuildContext context, {
  required Set<String> extensions,
  List<(String, String, Set<String>)> filtres = const [],
  String titre = 'Ajouter des fichiers',
  String detail = 'copie dans Memora Prime',
}) {
  return Navigator.of(context).push<ChoixExplorateur>(
    MaterialPageRoute(
      builder: (_) => ExplorateurScreen(
        extensions: extensions,
        filtres: filtres,
        titre: titre,
        detail: detail,
      ),
    ),
  );
}

/// Navigateur intégré du stockage : on parcourt l'appareil (Téléchargements,
/// Documents, WhatsApp…), on recherche partout, on coche ce que l'on veut et
/// l'écran appelant copie la sélection dans Mnemo.
class ExplorateurScreen extends StatefulWidget {
  const ExplorateurScreen({
    super.key,
    required this.extensions,
    this.filtres = const [],
    this.titre = 'Ajouter des fichiers',
    this.detail = 'copie dans Memora Prime',
  });

  final Set<String> extensions;
  final List<(String, String, Set<String>)> filtres;
  final String titre;
  final String detail;

  @override
  State<ExplorateurScreen> createState() => _ExplorateurScreenState();
}

class _ExplorateurScreenState extends State<ExplorateurScreen> {
  static const _maxLignes = 400;
  static const _pageResultats = 100;

  bool? _autorise;
  bool _echecDemande = false;
  List<(String, String)> _racines = const [];
  String? _racine;
  String? _dossier;
  final List<String> _historique = [];

  List<ElementStockage> _dossiers = [];
  List<ElementStockage> _elements = [];
  String _filtre = 'tout';
  String _periode = 'tout';
  String _tri = 'nom';
  bool _triInverse = false;

  final _recherche = TextEditingController();
  final FocusNode _focusClavier = FocusNode(debugLabel: 'explorateur');
  final FocusNode _focusRecherche = FocusNode(debugLabel: 'recherche-stockage');
  List<ElementStockage> _resultats = [];
  bool _rechercheEnCours = false;
  int _trouves = 0;
  int _affiche = _pageResultats;
  int _scanId = 0;
  bool _arretScan = false;
  Timer? _debounce;
  AppLifecycleListener? _cycle;

  final Map<String, ElementStockage> _selection = {};
  String? _ancreSelection;
  bool _chargementDossier = false;

  Set<String> get _extensionsFiltre {
    for (final (cle, _, extensions) in widget.filtres) {
      if (cle == _filtre) return extensions;
    }
    return widget.extensions;
  }

  @override
  void initState() {
    super.initState();
    _focusRecherche.addListener(_surFocusRecherche);
    _cycle = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        _reverifierAcces();
      },
    );
    _initialiser();
  }

  @override
  void dispose() {
    _cycle?.dispose();
    _arreterScan();
    _debounce?.cancel();
    _focusRecherche.removeListener(_surFocusRecherche);
    _focusRecherche.dispose();
    _focusClavier.dispose();
    _recherche.dispose();
    super.dispose();
  }

  void _surFocusRecherche() {
    if (mounted) setState(() {});
  }

  bool get _modeRecherche =>
      _recherche.text.trim().isNotEmpty || _filtre != 'tout';

  bool get _estBureau => estBureau(context);

  Future<void> _initialiser() async {
    final accorde = await accesStockageAccorde();
    if (!mounted) return;
    setState(() => _autorise = accorde);
    if (accorde) _preparerRacines();
  }

  Future<void> _reverifierAcces() async {
    final accorde = await accesStockageAccorde();
    if (!mounted) return;
    if (accorde == _autorise) return;
    setState(() => _autorise = accorde);
    if (accorde) {
      _echecDemande = false;
      _preparerRacines();
    }
  }

  Future<void> _demanderAcces() async {
    await demanderAccesStockage();
    final accorde = await accesStockageAccorde();
    if (!mounted) return;
    setState(() {
      _autorise = accorde;
      if (accorde) {
        _echecDemande = false;
        _preparerRacines();
      } else {
        _echecDemande = true;
      }
    });
  }

  Future<void> _verifierManuellement() async {
    final accorde = await accesStockageAccorde();
    if (!mounted) return;
    setState(() {
      _autorise = accorde;
      if (accorde) {
        _echecDemande = false;
        _preparerRacines();
      } else {
        _echecDemande = true;
      }
    });
  }

  void _preparerRacines() {
    _racines = racinesStockage();
    if (_racines.isEmpty) {
      _racine = null;
      _dossier = null;
      _historique.clear();
      return;
    }
    _racine = _racines.first.$2;
    _dossier = _racine;
    _historique
      ..clear()
      ..add(_racine!);
    _recherche.clear();
    _resultats = [];
    _rechercheEnCours = false;
    _trouves = 0;
    _affiche = _pageResultats;
    _arreterScan();
    _chargerDossier();
  }

  void _arreterScan() {
    _arretScan = true;
  }

  Future<void> _chargerDossier() async {
    final chemin = _dossier;
    if (chemin == null) return;
    final jeton = ++_scanId;
    _arretScan = true;
    setState(() => _chargementDossier = true);
    final (dossiers, elements) = await listerDossier(
      chemin,
      extensions: widget.extensions,
    );
    if (!mounted || jeton != _scanId || _dossier != chemin) return;
    setState(() {
      _dossiers = dossiers;
      _elements = elements;
      _chargementDossier = false;
    });
  }

  void _recharger() {
    _scanId += 1;
    _arreterScan();
    _rechercheEnCours = false;
    _resultats = [];
    _trouves = 0;
    _affiche = _pageResultats;
    if (_modeRecherche) {
      _lancerRecherche(immediat: true);
    } else {
      _chargerDossier();
    }
  }

  Future<void> _lancerRecherche({bool immediat = false}) async {
    _scanId += 1;
    final jeton = _scanId;
    _arreterScan();
    _arretScan = false;
    setState(() {
      _rechercheEnCours = true;
      _resultats = [];
      _trouves = 0;
      _affiche = _pageResultats;
    });
    if (!immediat) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (!mounted || jeton != _scanId) return;
    final dossier = _dossier;
    if (dossier == null) return;
    final resultats = await rechercherStockage(
      dossier,
      extensions: _extensionsFiltre,
      recherche: _recherche.text,
      periode: _periode,
      tri: _tri,
      inverse: _triInverse,
      progression: (trouves) {
        if (!mounted || jeton != _scanId) return;
        if (trouves != _trouves) setState(() => _trouves = trouves);
      },
      arret: () => _arretScan || jeton != _scanId,
    );
    if (!mounted || jeton != _scanId || dossier != _dossier) return;
    setState(() {
      _resultats = resultats;
      _trouves = resultats.length;
      _rechercheEnCours = false;
    });
  }

  void _entrer(String chemin) {
    if (_estBureau) _focusClavier.requestFocus();
    _dossier = chemin;
    _historique.add(chemin);
    _recherche.clear();
    _recharger();
    setState(() {});
  }

  void _allerA(String chemin) {
    while (_historique.length > 1 && _historique.last != chemin) {
      _historique.removeLast();
    }
    if (_historique.isEmpty || _historique.last != chemin) {
      _historique.add(chemin);
    }
    _dossier = chemin;
    _recherche.clear();
    _recharger();
    setState(() {});
  }

  void _changerRacine(String chemin) {
    _racine = chemin;
    _dossier = chemin;
    _historique
      ..clear()
      ..add(chemin);
    _recherche.clear();
    _recharger();
    setState(() {});
  }

  void _surRetour() {
    if ((_autorise ?? false) && _historique.length > 1) {
      _historique.removeLast();
      _dossier = _historique.last;
      _recherche.clear();
      _recharger();
      setState(() {});
      return;
    }
    _arreterScan();
    Navigator.of(context).pop();
  }

  void _surRecherche(String texte) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      if (_modeRecherche) {
        _lancerRecherche(immediat: true);
      } else {
        _recharger();
      }
    });
    setState(() {});
  }

  void _choisirFiltre(String cle) {
    if (cle == _filtre) return;
    setState(() => _filtre = cle);
    if (_modeRecherche) {
      _lancerRecherche(immediat: true);
    } else {
      _recharger();
    }
  }

  void _relancerTri() {
    if (_modeRecherche) {
      _lancerRecherche(immediat: true);
    } else {
      _recharger();
    }
  }

  void _surMenuTri(String valeur) {
    if (valeur.startsWith('tri:')) {
      final cle = valeur.substring(4);
      setState(() {
        if (cle == _tri) {
          _triInverse = !_triInverse;
        } else {
          _tri = cle;
          _triInverse = cle == 'date' || cle == 'taille';
        }
      });
      _relancerTri();
      return;
    }
    if (valeur.startsWith('periode:')) {
      final cle = valeur.substring(8);
      if (cle == _periode) return;
      setState(() => _periode = cle);
      _relancerTri();
      return;
    }
    if (valeur == 'inverse') {
      setState(() => _triInverse = !_triInverse);
      _relancerTri();
    }
  }

  List<ElementStockage> _fichiersVisibles() {
    if (_modeRecherche) {
      if (_rechercheEnCours) return const [];
      return _resultats.take(_affiche).toList();
    }
    final elements = trierStockage(
      filtrerStockage(
        _elements,
        extensions: _extensionsFiltre,
        recherche: _recherche.text,
        periode: _periode,
      ),
      tri: _tri,
      inverse: _triInverse,
    );
    return elements.take(_maxLignes).toList();
  }

  void _basculer(ElementStockage element) {
    setState(() {
      if (_selection.containsKey(element.chemin)) {
        _selection.remove(element.chemin);
      } else {
        _selection[element.chemin] = element;
      }
    });
  }

  void _clicFichier(ElementStockage element) {
    if (_estBureau) _focusClavier.requestFocus();
    final clavier = HardwareKeyboard.instance;
    if (clavier.isShiftPressed && _ancreSelection != null) {
      final liste = _fichiersVisibles();
      final iAncre = liste.indexWhere((e) => e.chemin == _ancreSelection);
      final iCible = liste.indexWhere((e) => e.chemin == element.chemin);
      if (iAncre >= 0 && iCible >= 0) {
        final debut = iAncre <= iCible ? iAncre : iCible;
        final fin = iAncre <= iCible ? iCible : iAncre;
        setState(() {
          for (var i = debut; i <= fin; i++) {
            _selection[liste[i].chemin] = liste[i];
          }
        });
        return;
      }
    }
    _ancreSelection = element.chemin;
    _basculer(element);
  }

  void _toutSelectionner() {
    final liste = _fichiersVisibles();
    if (liste.isEmpty) return;
    setState(() {
      for (final element in liste) {
        _selection[element.chemin] = element;
      }
      _ancreSelection = liste.last.chemin;
    });
  }

  void _viderSelection() {
    if (_selection.isEmpty) return;
    setState(() {
      _selection.clear();
      _ancreSelection = null;
    });
  }

  Map<ShortcutActivator, VoidCallback> _raccourcis() {
    if (_focusRecherche.hasFocus) return const {};
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(
        LogicalKeyboardKey.keyA,
        control: true,
      ): _toutSelectionner,
      const SingleActivator(LogicalKeyboardKey.escape): _echapper,
    };
  }

  void _echapper() {
    if (_selection.isNotEmpty) {
      _viderSelection();
      return;
    }
    _surRetour();
  }

  RelativeRect _positionMenu(Offset position) {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    return RelativeRect.fromRect(
      Rect.fromPoints(position, position),
      Offset.zero & overlay.size,
    );
  }

  Future<void> _menuFichier(ElementStockage element, Offset position) async {
    _focusClavier.requestFocus();
    if (!_selection.containsKey(element.chemin)) {
      setState(() {
        _selection
          ..clear()
          ..[element.chemin] = element;
        _ancreSelection = element.chemin;
      });
    }
    final palette = paletteOf(context);
    final nombre = _selection.length;
    final choix = await showMenu<String>(
      context: context,
      position: _positionMenu(position),
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      items: [
        _elementMenu(
          value: 'ajouter',
          icone: Icons.add_rounded,
          libelle: nombre > 1
              ? 'Ajouter ces $nombre fichiers'
              : 'Ajouter à Memora Prime',
          palette: palette,
        ),
        const PopupMenuDivider(height: 8),
        _elementMenu(
          value: 'tout',
          icone: Icons.select_all_rounded,
          libelle: 'Tout sélectionner',
          raccourci: 'Ctrl+A',
          palette: palette,
        ),
        _elementMenu(
          value: 'vider',
          icone: Icons.deselect_rounded,
          libelle: 'Vider la sélection',
          raccourci: 'Échap',
          palette: palette,
        ),
      ],
    );
    if (!mounted || choix == null) return;
    switch (choix) {
      case 'ajouter':
        _ajouter();
      case 'tout':
        _toutSelectionner();
      case 'vider':
        _viderSelection();
    }
  }

  PopupMenuItem<String> _elementMenu({
    required String value,
    required IconData icone,
    required String libelle,
    required MnemoPalette palette,
    String? raccourci,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 42,
      child: Row(
        children: [
          Icon(icone, size: 18, color: palette.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(libelle, style: TextStyle(fontSize: 13.5, color: palette.text)),
          ),
          if (raccourci != null)
            Text(
              raccourci,
              style: TextStyle(fontSize: 10.5, color: palette.textMuted),
            ),
        ],
      ),
    );
  }

  void _ajouter() {
    if (_selection.isEmpty) return;
    Navigator.of(context).pop(ChoixExplorateur.fichiers(_selection.values.toList()));
  }

  @override
  Widget build(BuildContext context) {
    final page = PopScope(
      canPop: (_autorise ?? false) == false || _historique.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _surRetour();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Retour',
            onPressed: _surRetour,
          ),
          title: Text(widget.titre),
          actions: [
            IconButton(
              icon: const Icon(Icons.file_open_outlined),
              tooltip: 'Sélecteur de fichiers',
              color: MnemoColors.textMuted,
              onPressed: () => Navigator.of(
                context,
              ).pop(const ChoixExplorateur.selecteur()),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Actualiser',
              color: MnemoColors.textMuted,
              onPressed: () {
                if ((_autorise ?? false) && _dossier != null) _recharger();
              },
            ),
          ],
        ),
        body: SafeArea(top: false, child: _corps()),
      ),
    );
    if (!_estBureau) return page;
    return CallbackShortcuts(
      bindings: _raccourcis(),
      child: Focus(
        focusNode: _focusClavier,
        autofocus: true,
        child: page,
      ),
    );
  }

  Widget _corps() {
    if (_autorise == null) {
      return const Center(
        child: SizedBox(
          width: 30,
          height: 30,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      );
    }
    if (_autorise == false) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _carteAutorisation(),
      );
    }
    if (_racines.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _carteVide(
          'Aucun stockage accessible',
          "Aucun emplacement de fichiers n'a été trouvé sur cet appareil.",
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: _entete(),
        ),
        Expanded(child: _liste()),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: _barreAction(),
        ),
      ],
    );
  }

  Widget _carteAutorisation() {
    final palette = paletteOf(context);
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconePastille(
                Icons.folder_shared_rounded,
                palette.primary,
                palette.primarySoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accès aux fichiers',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                    Text(
                      "Requis pour parcourir l'appareil",
                      style: TextStyle(fontSize: 11, color: palette.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Memora Prime a besoin de lire le stockage pour trouver tes PDF, Word, '
            'PowerPoint, TXT et fichiers JSON — y compris ceux reçus par '
            'WhatsApp ou enregistrés dans Téléchargements.',
            style: TextStyle(fontSize: 12.5, color: palette.textMuted),
          ),
          const SizedBox(height: 10),
          Text(
            "L'application n'ouvre que les fichiers que tu choisis d'importer. "
            "Rien n'est envoyé sur Internet.",
            style: TextStyle(fontSize: 11.5, color: palette.textMuted),
          ),
          if (_echecDemande) ...[
            const SizedBox(height: 10),
            Text(
              'Active « Autoriser la gestion de tous les fichiers » pour '
              'Memora Prime, puis reviens ici : la page se débloque toute seule. '
              'Sinon : Paramètres Android > Applications > Accès spécial.',
              style: TextStyle(fontSize: 11.5, color: palette.danger),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _demanderAcces,
              icon: const Icon(Icons.security_rounded, size: 18),
              label: const Text("Autoriser l'accès"),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: _verifierManuellement,
              child: const Text("J'ai déjà autorisé — vérifier"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _carteVide(String titre, String message) {
    final palette = paletteOf(context);
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _iconePastille(
            Icons.insert_drive_file_outlined,
            palette.textMuted,
            palette.background,
          ),
          const SizedBox(height: 8),
          Text(
            titre,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _entete() {
    final chercheTout = _dossier == _racine;
    final libelleTri = trisStockage
        .firstWhere((t) => t.$1 == _tri, orElse: () => ('nom', 'Nom'))
        .$2;
    final suffixe = switch (_periode) {
      'jour' => 'auj.',
      'semaine' => '7 j',
      'mois' => '30 j',
      _ => null,
    };
    final titreTri = suffixe == null ? libelleTri : '$libelleTri · $suffixe';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_racines.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _racines.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  _puce(
                    _racines[i].$1,
                    actif: _racine == _racines[i].$2,
                    onTap: () => _changerRacine(_racines[i].$2),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: _filAriane()),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: CallbackShortcuts(
                bindings: {
                  if (_estBureau)
                    const SingleActivator(LogicalKeyboardKey.escape): () {
                      _recherche.clear();
                      _focusRecherche.unfocus();
                      _focusClavier.requestFocus();
                      _surRecherche('');
                    },
                },
                child: TextField(
                  controller: _recherche,
                  focusNode: _focusRecherche,
                  onChanged: _surRecherche,
                  decoration: InputDecoration(
                    hintText: chercheTout
                        ? 'Rechercher dans tout le stockage'
                        : 'Rechercher ici et dans les sous-dossiers',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _boutonTri(titreTri, suffixe != null),
          ],
        ),
        if (widget.filtres.length > 1) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (cle, libelle, _) in widget.filtres) ...[
                  _puce(
                    libelle,
                    actif: _filtre == cle,
                    onTap: () => _choisirFiltre(cle),
                  ),
                  if (cle != widget.filtres.last.$1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _puce(
    String libelle, {
    required bool actif,
    required VoidCallback onTap,
  }) {
    final palette = paletteOf(context);
    final bureau = _estBureau;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: actif
              ? (bureau
                  ? palette.primarySoft
                  : palette.secondaryContainer)
              : (bureau ? palette.surface : palette.surfaceContainer),
          borderRadius: BorderRadius.circular(20),
          border: bureau
              ? Border.all(
                  color: actif
                      ? palette.primary.withValues(alpha: 0.35)
                      : palette.border,
                )
              : null,
        ),
        child: Text(
          libelle,
          style: TextStyle(
            fontSize: 12,
            fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
            color: actif
                ? (bureau ? palette.primaryDark : palette.onSecondaryContainer)
                : palette.text,
          ),
        ),
      ),
    );
  }

  List<Widget> _filAriane() {
    final palette = paletteOf(context);
    final racine = _racine;
    final dossier = _dossier;
    if (racine == null || dossier == null) return const [];
    final segments = filArianeStockage(racine, dossier);
    final morceaux = <Widget>[];
    for (var i = 0; i < segments.length; i++) {
      final dernier = i == segments.length - 1;
      if (i > 0) {
        morceaux.add(
          Icon(
            Icons.chevron_right_rounded,
            size: 14,
            color: palette.textMuted,
          ),
        );
      }
      final texte = Text(
        segments[i].$1,
        style: TextStyle(
          fontSize: 12,
          fontWeight: dernier ? FontWeight.w700 : FontWeight.w500,
          color: dernier ? palette.text : palette.primary,
        ),
      );
      morceaux.add(
        dernier
            ? texte
            : InkWell(
                onTap: () => _allerA(segments[i].$2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: texte,
                ),
              ),
      );
    }
    return morceaux;
  }

  Widget _boutonTri(String libelle, bool actif) {
    final palette = paletteOf(context);
    return PopupMenuButton<String>(
      tooltip: 'Trier et filtrer',
      onSelected: _surMenuTri,
      itemBuilder: (context) => [
        const PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text(
            'TRIER PAR',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ),
        for (final (cle, nom) in trisStockage)
          PopupMenuItem<String>(
            value: 'tri:$cle',
            height: 40,
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: _tri == cle
                      ? Icon(Icons.check_rounded, size: 16, color: palette.primary)
                      : null,
                ),
                Text(nom, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          value: 'inverse',
          height: 40,
          child: const Row(
            children: [
              Icon(Icons.swap_vert_rounded, size: 18),
              SizedBox(width: 10),
              Text("Inverser l'ordre", style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        const PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text(
            'PÉRIODE',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ),
        for (final (cle, nom) in periodesStockage)
          PopupMenuItem<String>(
            value: 'periode:$cle',
            height: 40,
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: _periode == cle
                      ? Icon(Icons.check_rounded, size: 16, color: palette.primary)
                      : null,
                ),
                Text(nom, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _estBureau ? palette.surface : palette.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
          border: _estBureau
              ? Border.all(
                  color: actif
                      ? palette.primary.withValues(alpha: 0.35)
                      : palette.border,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune_rounded, size: 18, color: palette.primary),
            const SizedBox(width: 4),
            Text(
              libelle,
              style: TextStyle(fontSize: 11.5, color: palette.text),
            ),
            const SizedBox(width: 4),
            Icon(
              _triInverse
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              size: 14,
              color: palette.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _liste() {
    if (_chargementDossier && !_modeRecherche) {
      return const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      );
    }
    final controles = <Widget>[];
    if (_modeRecherche) {
      controles.addAll(_listeRecherche());
    } else {
      controles.addAll(_listeDossier());
    }
    final vue = ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      itemCount: controles.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, index) => controles[index],
    );
    if (!_estBureau) return vue;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => _focusClavier.requestFocus(),
      child: vue,
    );
  }

  List<Widget> _listeRecherche() {
    final palette = paletteOf(context);
    final controles = <Widget>[];
    if (_rechercheEnCours) {
      final compte = _trouves > 0 ? '$_trouves fichier(s) trouvé(s) — ' : '';
      controles.add(
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  compte +
                      (_dossier == _racine
                          ? 'recherche dans tout le stockage…'
                          : 'recherche dans ce dossier et ses sous-dossiers…'),
                  style: TextStyle(fontSize: 12.5, color: palette.textMuted),
                ),
              ),
            ],
          ),
        ),
      );
      return controles;
    }
    final visibles = _resultats.take(_affiche).toList();
    for (final element in visibles) {
      controles.add(_ligneFichier(element, _sousDossier(element)));
    }
    if (_resultats.isEmpty) {
      controles.add(
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Aucun fichier trouvé',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'La recherche couvre tous les sous-dossiers : essaie un autre '
                'mot ou un autre filtre.',
                style: TextStyle(fontSize: 11, color: palette.textMuted),
              ),
            ],
          ),
        ),
      );
      return controles;
    }
    final affiches = _resultats.length < _affiche
        ? _resultats.length
        : _affiche;
    final reste = _resultats.length - affiches;
    if (reste > 0) {
      controles.add(
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _affiche += _pageResultats),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Afficher ${reste < _pageResultats ? reste : _pageResultats} '
                    'résultats de plus',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.primary,
                    ),
                  ),
                ),
                Text(
                  '$affiches / ${_resultats.length}',
                  style: TextStyle(fontSize: 11, color: palette.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return controles;
  }

  List<Widget> _listeDossier() {
    final palette = paletteOf(context);
    final controles = <Widget>[];
    final requete = _recherche.text.trim().toLowerCase();
    var dossiers = _dossiers.where(
      (d) => requete.isEmpty || d.nom.toLowerCase().contains(requete),
    );
    dossiers = trierStockage(
      dossiers.toList(),
      tri: _tri,
      inverse: _triInverse,
    );
    for (final dossier in dossiers) {
      controles.add(_ligneDossier(dossier));
    }
    final elements = trierStockage(
      filtrerStockage(
        _elements,
        extensions: _extensionsFiltre,
        recherche: _recherche.text,
        periode: _periode,
      ),
      tri: _tri,
      inverse: _triInverse,
    );
    for (final element in elements.take(_maxLignes)) {
      controles.add(_ligneFichier(element, ''));
    }
    if (dossiers.isEmpty && elements.isEmpty) {
      controles.add(
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Aucun fichier compatible ici.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Les fichiers acceptés apparaissent dans cette liste ; la '
                'recherche explorera aussi les sous-dossiers.',
                style: TextStyle(fontSize: 11, color: palette.textMuted),
              ),
            ],
          ),
        ),
      );
    } else if (elements.length > _maxLignes) {
      controles.add(
        Text(
          'Affichage limité aux $_maxLignes premiers fichiers : utilise la '
          'recherche pour affiner.',
          style: TextStyle(fontSize: 11, color: palette.textMuted),
        ),
      );
    }
    return controles;
  }

  String _sousDossier(ElementStockage element) {
    final dossierFichier = p.dirname(element.chemin);
    final dossier = _dossier;
    if (dossier == null || dossierFichier == dossier) return '';
    final relatif = p.relative(dossierFichier, from: dossier);
    if (relatif == '.' || relatif.isEmpty) return '';
    return p
        .split(relatif)
        .where((partie) => partie.isNotEmpty && partie != '..')
        .join(' › ');
  }

  Widget _ligneDossier(ElementStockage element) {
    final palette = paletteOf(context);
    return AppCard(
      radius: _estBureau ? 14 : 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => _entrer(element.chemin),
      child: Row(
        children: [
          _iconePastille(Icons.folder_rounded, palette.sandIcon, palette.sandSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              element.nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: palette.text,
              ),
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: palette.textMuted),
        ],
      ),
    );
  }

  Widget _ligneFichier(ElementStockage element, String sousDossier) {
    final palette = paletteOf(context);
    final selectionne = _selection.containsKey(element.chemin);
    final (icone, couleur) = _iconePour(element.extension, palette);
    var detail =
        '${element.extension.replaceFirst('.', '').toUpperCase()} · '
        '${tailleLisibleStockage(element.taille)}';
    if (_tri == 'date' || _periode != 'tout') {
      final jour = dateLisibleStockage(element.modifie);
      if (jour.isNotEmpty) detail += ' · $jour';
    }
    if (sousDossier.isNotEmpty) detail += ' · $sousDossier';
    final bureau = _estBureau;
    final rayon = BorderRadius.circular(bureau ? 14 : 16);
    final ligne = InkWell(
      borderRadius: rayon,
      onTap: () => _clicFichier(element),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selectionne
              ? (bureau ? palette.primarySoft : palette.secondaryContainer)
              : (bureau ? palette.surface : palette.surfaceContainer),
          borderRadius: rayon,
          border: bureau
              ? Border.all(
                  color: selectionne
                      ? palette.primary.withValues(alpha: 0.35)
                      : palette.border,
                )
              : null,
        ),
        child: Row(
          children: [
            _pastille(selectionne, palette),
            const SizedBox(width: 12),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: couleur.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icone, size: 20, color: couleur),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    element.nom,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: palette.text,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: palette.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!_estBureau) return ligne;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onSecondaryTapDown: (details) =>
            _menuFichier(element, details.globalPosition),
        child: ligne,
      ),
    );
  }

  Widget _pastille(bool selectionne, MnemoPalette palette) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: selectionne ? palette.primary : Colors.transparent,
        shape: BoxShape.circle,
        border: selectionne
            ? null
            : Border.all(color: palette.border, width: 1.6),
      ),
      alignment: Alignment.center,
      child: selectionne
          ? Icon(Icons.check_rounded, size: 14, color: palette.onPrimary)
          : null,
    );
  }

  Widget _iconePastille(IconData icone, Color couleur, Color fond) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icone, size: 20, color: couleur),
    );
  }

  (IconData, Color) _iconePour(String extension, MnemoPalette palette) {
    switch (extension) {
      case '.pdf':
        return (Icons.picture_as_pdf_rounded, palette.danger);
      case '.doc':
      case '.docx':
        return (Icons.description_rounded, palette.info);
      case '.ppt':
      case '.pptx':
        return (Icons.slideshow_rounded, palette.sandIcon);
      case '.json':
        return (Icons.data_object_rounded, palette.primary);
      case '.txt':
        return (Icons.notes_rounded, palette.textMuted);
    }
    return (Icons.insert_drive_file_rounded, palette.textMuted);
  }

  Widget _barreAction() {
    final palette = paletteOf(context);
    final nombre = _selection.length;
    final total = _selection.values.fold<int>(0, (s, e) => s + e.taille);
    final titre = nombre > 0
        ? "$nombre fichier${nombre > 1 ? 's' : ''}"
        : 'Aucun fichier sélectionné';
    final detail = nombre > 0
        ? '${tailleLisibleStockage(total)} · ${widget.detail}'
        : _estBureau
        ? 'Coche les fichiers · Ctrl+A tout sélectionner'
        : 'Coche les fichiers à ajouter';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _estBureau ? palette.surface : palette.surfaceContainer,
        borderRadius: BorderRadius.circular(_estBureau ? 14 : 16),
        border: _estBureau ? Border.all(color: palette.border) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.text,
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.textMuted),
                ),
              ],
            ),
          ),
          if (nombre > 0) ...[
            TextButton(
              onPressed: _viderSelection,
              child: Text('Vider', style: TextStyle(color: palette.textMuted)),
            ),
            const SizedBox(width: 4),
          ],
          FilledButton.icon(
            onPressed: nombre == 0 ? null : _ajouter,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Ajouter'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
        ],
      ),
    );
  }
}
