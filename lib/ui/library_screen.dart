import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/theme.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import '../services/figure_store.dart';
import '../services/import_service.dart';
import '../services/source_file_store.dart';
import '../services/stockage.dart';
import '../state/app_state.dart';
import 'error_handling.dart';
import 'explorateur_screen.dart';
import 'format.dart';
import 'set_screen.dart';
import 'source_detail_screen.dart';
import 'widgets/barre_titre.dart';
import 'widgets/common.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  String? _subject;
  String? _busyLabel;

  @override
  void initState() {
    super.initState();
    RechercheGlobale.controleur.addListener(_surRechercheGlobale);
  }

  @override
  void dispose() {
    RechercheGlobale.controleur.removeListener(_surRechercheGlobale);
    _search.dispose();
    super.dispose();
  }

  void _surRechercheGlobale() {
    if (mounted && estBureau(context)) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final bureau = estBureau(context);
    final champ = bureau ? RechercheGlobale.controleur : _search;
    final query = champ.text.trim().toLowerCase();
    final subjects = app.subjects;

    var sources = app.sources.where((source) {
      if (_subject != null && source.subject != _subject) return false;
      if (query.isEmpty) return true;
      return source.title.toLowerCase().contains(query) ||
          source.subject.toLowerCase().contains(query) ||
          source.text.toLowerCase().contains(query);
    }).toList();

    final freeSets = app.sets.where((set) {
      if (set.sourceId != null && app.sourceById(set.sourceId) != null) {
        return false;
      }
      if (_subject != null && set.subject != _subject) return false;
      if (query.isEmpty) return true;
      return set.title.toLowerCase().contains(query) ||
          set.subject.toLowerCase().contains(query);
    }).toList();

    final liste = SafeArea(
      bottom: false,
      child: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(
              bureau ? 24 : 20,
              bureau ? 16 : 12,
              bureau ? 24 : 20,
              bureau ? 32 : 104,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cours',
                          style: bureau
                              ? Theme.of(context).textTheme.displaySmall
                                  ?.copyWith(fontSize: 28)
                              : Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Ta bibliothèque de révision',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: MnemoColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (bureau)
                    FilledButton.icon(
                      onPressed: _openAddSheet,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Ajouter'),
                    ),
                ],
              ),
              SizedBox(height: bureau ? 12 : 20),
              if (!bureau)
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Rechercher un cours ou un support',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(color: MnemoColors.border, width: 0),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(color: MnemoColors.border, width: 0),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(color: MnemoColors.primary, width: 2),
                    ),
                  ),
                ),
              if (subjects.isNotEmpty) ...[
                SizedBox(height: bureau ? 6 : 14),
                SizedBox(
                  height: bureau ? 32 : 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _SubjectChip(
                        label: 'Toutes',
                        selected: _subject == null,
                        onTap: () => setState(() => _subject = null),
                      ),
                      for (final subject in subjects)
                        _SubjectChip(
                          label: subject,
                          selected: _subject == subject,
                          onTap: () => setState(
                            () =>
                                _subject = _subject == subject ? null : subject,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              if (app.sources.isEmpty && freeSets.isEmpty)
                EmptyState(
                  icon: Icons.library_books_outlined,
                  title: 'Ta bibliothèque est vide',
                  message:
                      'Importe un PDF, un Word, un PowerPoint ou colle un cours. '
                      'Memora Prime s\'occupe ensuite de créer tes supports.',
                  action: FilledButton(
                    onPressed: _openAddSheet,
                    child: const Text('Ajouter un premier cours'),
                  ),
                )
              else ...[
                if (app.sources.isNotEmpty) ...[
                  SectionHeader(
                    title: 'Mes cours',
                    subtitle: sources.isEmpty
                        ? 'Aucun cours ne correspond à la recherche'
                        : '${sources.length} cours',
                  ),
                  if (sources.isEmpty)
                    AppCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Essaie un autre mot-clé ou retire le filtre de matière.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  else
                    for (final source in sources) ...[
                      _SourceCard(
                        source: source,
                        setCount: app.setsForSource(source.id).length,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                SourceDetailScreen(sourceId: source.id),
                          ),
                        ),
                        onContextMenu: (position) =>
                            _menuCours(context, app, source, position),
                      ),
                      const SizedBox(height: 8),
                    ],
                ],
                if (freeSets.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const SectionHeader(
                    title: 'Supports libres',
                    subtitle: 'Créés sans cours source ou importés',
                  ),
                  for (final set in freeSets) ...[
                    _FreeSetCard(
                      set: set,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SetScreen(setId: set.id),
                        ),
                      ),
                      onContextMenu: (position) =>
                          _menuSupport(context, app, set, position),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ],
          ),
          if (_busyLabel != null) _BusyOverlay(label: _busyLabel!),
        ],
      ),
    );
    if (bureau) return liste;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: liste,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ajouter'),
      ),
    );
  }

  /// Menu d'actions mobile en feuille basse (le clic droit n'existe pas au doigt).
  Future<String?> _ouvrirActions(
    BuildContext context, {
    required String titre,
    required List<(String, IconData, String)> actions,
  }) {
    return ouvrirFeuille<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 24, 8),
                child: Text(
                  titre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              for (final action in actions)
                ListTile(
                  leading: Icon(
                    action.$2,
                    color: action.$1 == 'delete' ? MnemoColors.danger : null,
                  ),
                  title: Text(
                    action.$3,
                    style: action.$1 == 'delete'
                        ? TextStyle(color: MnemoColors.danger)
                        : null,
                  ),
                  onTap: () => Navigator.pop(ctx, action.$1),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Menu contextuel (clic droit) sur un cours de la liste ; sur mobile,
  /// appui long qui ouvre la feuille d'actions.
  Future<void> _menuCours(
    BuildContext context,
    AppState app,
    SourceDoc source,
    Offset position,
  ) async {
    final actions = <(String, IconData, String)>[
      ('open', Icons.open_in_new_rounded, 'Ouvrir'),
      ('edit', Icons.drive_file_rename_outline_rounded, 'Modifier le titre'),
      ('delete', Icons.delete_outline_rounded, 'Supprimer'),
    ];
    final Future<String?> choix;
    if (estBureau(context)) {
      choix = _ouvrirMenu(context, position, [
        for (final action in actions)
          _entreeMenu(action.$1, action.$2, action.$3),
      ]);
    } else {
      choix = _ouvrirActions(context, titre: source.title, actions: actions);
    }
    final resultat = await choix;
    if (resultat == null || !context.mounted) return;
    switch (resultat) {
      case 'open':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SourceDetailScreen(sourceId: source.id),
          ),
        );
      case 'edit':
        await _modifierCours(context, app, source);
      case 'delete':
        final ok = await _confirmerSuppression(
          context,
          titre: 'Supprimer ce cours ?',
          message:
              'Le texte du cours et tous les supports générés à partir de lui seront supprimés. '
              'Cette action ne peut pas être annulée.',
        );
        if (ok && context.mounted) {
          await app.deleteSource(source.id);
          if (context.mounted) showToast(context, 'Cours supprimé.');
        }
    }
  }

  /// Menu contextuel (clic droit) sur un support libre ; sur mobile, appui
  /// long qui ouvre la feuille d'actions.
  Future<void> _menuSupport(
    BuildContext context,
    AppState app,
    StudySet set,
    Offset position,
  ) async {
    final actions = <(String, IconData, String)>[
      ('open', Icons.open_in_new_rounded, 'Ouvrir'),
      ('rename', Icons.drive_file_rename_outline_rounded, 'Renommer'),
      ('delete', Icons.delete_outline_rounded, 'Supprimer'),
    ];
    final Future<String?> choix;
    if (estBureau(context)) {
      choix = _ouvrirMenu(context, position, [
        for (final action in actions)
          _entreeMenu(action.$1, action.$2, action.$3),
      ]);
    } else {
      choix = _ouvrirActions(context, titre: set.title, actions: actions);
    }
    final resultat = await choix;
    if (resultat == null || !context.mounted) return;
    switch (resultat) {
      case 'open':
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SetScreen(setId: set.id)),
        );
      case 'rename':
        await _renommerSupport(context, app, set);
      case 'delete':
        final ok = await _confirmerSuppression(
          context,
          titre: 'Supprimer ce support ?',
          message:
              'Le support et sa progression de révision seront définitivement supprimés.',
        );
        if (ok && context.mounted) {
          await app.deleteSet(set.id);
          if (context.mounted) showToast(context, 'Support supprimé.');
        }
    }
  }

  Future<String?> _ouvrirMenu(
    BuildContext context,
    Offset position,
    List<PopupMenuEntry<String>> items,
  ) {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    final taille = overlay?.size ?? MediaQuery.of(context).size;
    return showMenu<String>(
      context: context,
      color: MnemoColors.surface,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        math.max(0, taille.width - position.dx),
        math.max(0, taille.height - position.dy),
      ),
      items: items,
    );
  }

  PopupMenuItem<String> _entreeMenu(
    String valeur,
    IconData icone,
    String libelle,
  ) {
    return PopupMenuItem<String>(
      value: valeur,
      height: 34,
      child: Row(
        children: [
          Icon(icone, size: 16, color: MnemoColors.textMuted),
          const SizedBox(width: 10),
          Text(libelle),
        ],
      ),
    );
  }

  Future<void> _modifierCours(
    BuildContext context,
    AppState app,
    SourceDoc source,
  ) async {
    final titre = TextEditingController(text: source.title);
    final matiere = TextEditingController(text: source.subject);
    final enregistre = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifier le cours'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titre,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Titre'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: matiere,
              decoration: const InputDecoration(labelText: 'Matière'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (enregistre == true && titre.text.trim().isNotEmpty) {
      await app.updateSource(
        source.copyWith(
          title: titre.text.trim(),
          subject: matiere.text.trim().isEmpty ? 'Général' : matiere.text.trim(),
          updatedAt: DateTime.now(),
        ),
      );
    }
    titre.dispose();
    matiere.dispose();
  }

  Future<void> _renommerSupport(
    BuildContext context,
    AppState app,
    StudySet set,
  ) async {
    final titre = TextEditingController(text: set.title);
    final enregistre = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Renommer le support'),
        content: TextField(
          controller: titre,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Titre'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (enregistre == true && titre.text.trim().isNotEmpty) {
      await app.renameSet(set.id, titre.text.trim());
    }
    titre.dispose();
  }

  Future<bool> _confirmerSuppression(
    BuildContext context, {
    required String titre,
    required String message,
  }) async {
    final resultat = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titre),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: MnemoColors.danger),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    return resultat ?? false;
  }

  void _openAddSheet() {
    ouvrirFeuille<void>(
      context: context,
      showDragHandle: true,
      // ⚠️ Sur un petit écran (ou clavier ouvert), les trois options ne tiennent
      // pas : sans défilement la feuille déborde. On la rend donc glissable.
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ajouter un cours',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Le texte reste sur ton appareil. Seuls les extraits nécessaires sont envoyés à l\'IA.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(height: 1.45),
              ),
              const SizedBox(height: 18),
              if (explorateurStockageSupported) ...[
                _AddOption(
                  icon: Icons.folder_open_rounded,
                  title: 'Parcourir l\'appareil',
                  subtitle:
                      'Tout le stockage : Téléchargements, Documents, WhatsApp…',
                  onTap: () {
                    Navigator.pop(context);
                    _parcourirStockage();
                  },
                ),
                const SizedBox(height: 10),
              ],
              _AddOption(
                icon: Icons.upload_file_outlined,
                title: 'Importer un fichier',
                subtitle: 'PDF, Word, PowerPoint ou TXT',
                onTap: () {
                  Navigator.pop(context);
                  _importerAvecSelecteur();
                },
              ),
              const SizedBox(height: 10),
              _AddOption(
                icon: Icons.keyboard_alt_outlined,
                title: 'Coller un texte',
                subtitle: 'Un cours tapé ou copié depuis n\'importe où',
                onTap: () {
                  Navigator.pop(context);
                  _addText();
                },
              ),
              const SizedBox(height: 10),
              _AddOption(
                icon: Icons.inventory_2_outlined,
                title: 'Importer un support ou une sauvegarde',
                subtitle: 'QCM, flashcards, sauvegarde ou archive ZIP',
                onTap: () {
                  Navigator.pop(context);
                  _importJson();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _parcourirStockage() async {
    final choix = await ouvrirExplorateur(
      context,
      extensions: extensionsCours,
      filtres: filtresCours,
      titre: 'Choisir des cours',
    );
    if (choix == null || !mounted) return;
    if (choix.versSelecteur) {
      await _importerAvecSelecteur();
      return;
    }
    await _importerFichiersChoisis(choix.fichiers);
  }

  Future<void> _importerAvecSelecteur() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Choisir un cours',
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx', 'pptx', 'txt'],
    );
    if (picked == null || !mounted) return;
    final app = context.read<AppState>();
    final ext = _extensionOf(picked.name);
    final defaultTitle = _titreDepuisNom(picked.name);

    if (!sourceFileStorageSupported) {
      await _importFileOnline(app, picked, ext);
      return;
    }

    final info = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _SourceInfoDialog(
        defaultTitle: defaultTitle,
        note: ext == 'txt'
            ? null
            : 'Le fichier est copié dans l\'application, sans connexion. '
                  'Son texte sera extrait une seule fois sur ton appareil, à la '
                  'première génération de support.',
      ),
    );
    if (info == null || !mounted) return;

    setState(() => _busyLabel = 'Copie du fichier…');
    try {
      final source = await _creerSource(
        app,
        nom: picked.name,
        titre: info.$1,
        subject: info.$2,
        chemin: picked.path,
        bytes: ext == 'txt' ? await picked.readAsBytes() : null,
      );
      if (source == null) {
        if (mounted) {
          showToast(
            context,
            'Impossible de copier ce fichier dans l\'application.',
          );
        }
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SourceDetailScreen(sourceId: source.id),
        ),
      );
    } catch (error) {
      if (mounted) await handleAppError(context, app, error);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }

  Future<void> _importerFichiersChoisis(List<ElementStockage> fichiers) async {
    if (fichiers.isEmpty) return;
    final app = context.read<AppState>();

    if (fichiers.length == 1) {
      final fichier = fichiers.first;
      final info = await showDialog<(String, String)>(
        context: context,
        builder: (_) => _SourceInfoDialog(
          defaultTitle: _titreDepuisNom(fichier.nom),
          note: _extensionOf(fichier.nom) == 'txt'
              ? null
              : 'Le fichier est copié dans l\'application, sans connexion. '
                    'Son texte sera extrait une seule fois sur ton appareil, à la '
                    'première génération de support.',
        ),
      );
      if (info == null || !mounted) return;
      setState(() => _busyLabel = 'Copie du fichier…');
      try {
        final source = await _creerSource(
          app,
          nom: fichier.nom,
          titre: info.$1,
          subject: info.$2,
          chemin: fichier.chemin,
        );
        if (source == null) {
          if (mounted) {
            showToast(
              context,
              'Impossible de copier ce fichier dans l\'application.',
            );
          }
          return;
        }
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SourceDetailScreen(sourceId: source.id),
          ),
        );
      } catch (error) {
        if (mounted) await handleAppError(context, app, error);
      } finally {
        if (mounted) setState(() => _busyLabel = null);
      }
      return;
    }

    final subject = await showDialog<String>(
      context: context,
      builder: (_) => _BatchSourceInfoDialog(count: fichiers.length),
    );
    if (subject == null || !mounted) return;

    var ajoutes = 0;
    var ignores = 0;
    try {
      for (var i = 0; i < fichiers.length; i++) {
        if (!mounted) return;
        setState(() => _busyLabel = 'Copie ${i + 1} sur ${fichiers.length}…');
        final fichier = fichiers[i];
        final dejaVu = app.sources.any(
          (source) =>
              (source.fileName ?? '').toLowerCase() ==
              fichier.nom.toLowerCase(),
        );
        if (dejaVu) {
          ignores++;
          continue;
        }
        final source = await _creerSource(
          app,
          nom: fichier.nom,
          titre: _titreDepuisNom(fichier.nom),
          subject: subject,
          chemin: fichier.chemin,
        );
        if (source != null) ajoutes++;
      }
      if (!mounted) return;
      final morceaux = <String>[
        '$ajoutes cours ajouté${ajoutes > 1 ? 's' : ''}',
        if (ignores > 0) '$ignores déjà présent${ignores > 1 ? 's' : ''}',
      ];
      showToast(context, morceaux.join(' · '));
    } catch (error) {
      if (mounted) await handleAppError(context, app, error);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }

  /// Copie un fichier choisi dans le stockage privé et crée le cours associé.
  Future<SourceDoc?> _creerSource(
    AppState app, {
    required String nom,
    required String titre,
    required String subject,
    String? chemin,
    Uint8List? bytes,
  }) async {
    final ext = _extensionOf(nom);
    var text = '';
    if (ext == 'txt' && bytes != null) text = _texteDepuis(bytes);
    final sourceId = const Uuid().v4();
    final filePath = await saveSourceFile(
      sourceId: sourceId,
      fileName: nom,
      sourcePath: chemin,
      bytes: ext == 'txt' ? bytes : null,
    );
    if (filePath == null) return null;
    if (ext == 'txt' && text.isEmpty) {
      final copie = await readSourceFile(filePath);
      if (copie != null) text = _texteDepuis(copie);
    }
    final now = DateTime.now();
    final source = SourceDoc(
      id: sourceId,
      title: titre,
      subject: subject,
      text: text,
      origin: ext,
      fileName: nom,
      filePath: filePath,
      partsKind: ext == 'txt' ? 'part' : '',
      createdAt: now,
      updatedAt: now,
    );
    await app.addSource(source);
    return source;
  }

  String _texteDepuis(Uint8List bytes) {
    return utf8.decode(bytes, allowMalformed: true).trim();
  }

  String _titreDepuisNom(String nom) {
    final titre = nom.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    return titre.isEmpty ? 'Cours importé' : titre;
  }

  /// Version web : pas de dossier privé ni de copie possible, donc on garde
  /// l'ancien import immédiat via le serveur.
  Future<void> _importFileOnline(
    AppState app,
    PlatformFile picked,
    String ext,
  ) async {
    final api = app.api;
    if (api == null) {
      showToast(context, 'Session expirée. Reconnecte-toi.');
      await app.lock();
      return;
    }
    setState(() => _busyLabel = 'Extraction du texte et des schémas…');
    try {
      final chemin = picked.path;
      final contenu = chemin == null ? await picked.readAsBytes() : null;
      final result = chemin != null
          ? await api.extractPath(picked.name, chemin)
          : await api.extract(picked.name, contenu!);
      if (!mounted) return;
      final sourceId = const Uuid().v4();
      final figures = <FigureRef>[];
      for (final figure in result.figures) {
        final path = await saveFigure(
          sourceId: sourceId,
          page: figure.page,
          bytes: figure.bytes,
        );
        if (path != null) {
          figures.add(
            FigureRef(page: figure.page, caption: figure.caption, path: path),
          );
        }
      }
      if (!mounted) return;
      final defaultTitle = picked.name
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .trim();
      final info = await showDialog<(String, String)>(
        context: context,
        builder: (_) => _SourceInfoDialog(
          defaultTitle: defaultTitle.isEmpty ? 'Cours importé' : defaultTitle,
        ),
      );
      if (info == null || !mounted) return;
      final now = DateTime.now();
      final parts = [
        for (final part in result.usableParts)
          SourcePart(index: part.index, label: part.label, text: part.text),
      ];
      await app.saveParts(sourceId, parts);
      final source = SourceDoc(
        id: sourceId,
        title: info.$1,
        subject: info.$2,
        text: result.text,
        origin: ext,
        fileName: picked.name,
        figures: figures,
        partsKind: result.kind,
        partsTotal: parts.length,
        createdAt: now,
        updatedAt: now,
      );
      await app.addSource(source);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SourceDetailScreen(sourceId: source.id),
        ),
      );
    } catch (error) {
      if (mounted) await handleAppError(context, app, error);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }

  String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot == -1) return 'txt';
    return name.substring(dot + 1).toLowerCase();
  }

  Future<void> _addText() async {
    final draft = await ouvrirFeuille<(String, String, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _TextSourceSheet(),
    );
    if (draft == null || !mounted) return;
    final app = context.read<AppState>();
    final now = DateTime.now();
    final source = SourceDoc(
      id: const Uuid().v4(),
      title: draft.$1,
      subject: draft.$2,
      text: draft.$3,
      origin: 'saisie',
      createdAt: now,
      updatedAt: now,
    );
    await app.addSource(source);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SourceDetailScreen(sourceId: source.id),
      ),
    );
  }

  Future<void> _importJson() async {
    if (!explorateurStockageSupported) {
      await _importJsonAvecSelecteur();
      return;
    }
    final choix = await ouvrirExplorateur(
      context,
      extensions: extensionsJson,
      titre: 'Choisir un support ou une sauvegarde',
      detail: 'import dans Memora Prime',
    );
    if (choix == null || !mounted) return;
    if (choix.versSelecteur) {
      await _importJsonAvecSelecteur();
      return;
    }
    if (choix.fichiers.isEmpty) return;

    final app = context.read<AppState>();
    setState(() => _busyLabel = 'Import du support…');
    try {
      var sets = 0;
      var sources = 0;
      var exams = 0;
      var files = 0;
      for (final fichier in choix.fichiers) {
        final bytes = await lireFichierLocal(fichier.chemin);
        if (bytes == null) continue;
        final parsed = await ImportService.parseBytes(bytes);
        final payload = await ImportService.restoreFiles(parsed);
        await app.importPayload(payload);
        sets += payload.sets.length;
        sources += payload.sources.length;
        exams += payload.exams.length;
        files += parsed.files.length;
      }
      if (!mounted) return;
      showToast(
        context,
        'Import terminé : $sets ${plural(sets, 'support')}'
        '${sources == 0 ? '' : ' et $sources ${plural(sources, 'cours')}'}'
        '${exams == 0 ? '' : ' et $exams examen${exams > 1 ? 's' : ''}'}'
        '${files == 0 ? '' : ' ($files ${plural(files, 'fichier')} joint${files > 1 ? 's' : ''})'}.',
      );
    } catch (error) {
      if (mounted) await handleAppError(context, app, error);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }

  Future<void> _importJsonAvecSelecteur() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Choisir un support ou une sauvegarde',
      type: FileType.custom,
      allowedExtensions: const ['json', 'zip'],
    );
    if (picked == null || !mounted) return;
    final app = context.read<AppState>();
    setState(() => _busyLabel = 'Import du support…');
    try {
      final bytes = await picked.readAsBytes();
      final parsed = await ImportService.parseBytes(bytes);
      final payload = await ImportService.restoreFiles(parsed);
      await app.importPayload(payload);
      if (!mounted) return;
      showToast(
        context,
        'Import terminé : ${payload.sets.length} support${payload.sets.length > 1 ? 's' : ''}'
        '${payload.sources.isEmpty ? '' : ' et ${payload.sources.length} cours'}.',
      );
    } catch (error) {
      if (mounted) await handleAppError(context, app, error);
    } finally {
      if (mounted) setState(() => _busyLabel = null);
    }
  }
}

class _BusyOverlay extends StatelessWidget {
  const _BusyOverlay({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: MnemoColors.text.withValues(alpha: 0.18),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
            decoration: BoxDecoration(
              color: MnemoColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(height: 14),
                Text(label, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubjectChip extends StatelessWidget {
  const _SubjectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.setCount,
    required this.onTap,
    this.onContextMenu,
  });

  final SourceDoc source;
  final int setCount;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onContextMenu;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final carte = AppCard(
      onTap: onTap,
      padding: EdgeInsets.all(bureau ? 10 : 14),
      child: Row(
        children: [
          Container(
            width: bureau ? 36 : 44,
            height: bureau ? 36 : 44,
            decoration: BoxDecoration(
              color: bureau
                  ? MnemoColors.primarySoft
                  : MnemoColors.secondaryContainer,
              borderRadius: BorderRadius.circular(bureau ? 6 : 12),
            ),
            child: Icon(
              _icon,
              color: bureau
                  ? MnemoColors.primary
                  : MnemoColors.onSecondaryContainer,
              size: bureau ? 18 : 22,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Flexible(child: Pill(label: source.subject)),
                    const SizedBox(width: 8),
                    Text(
                      setCount == 0
                          ? 'Aucun support'
                          : '$setCount support${setCount > 1 ? 's' : ''}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                shortDate(source.updatedAt),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontSize: 10.5),
              ),
              const SizedBox(height: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: MnemoColors.textMuted,
              ),
            ],
          ),
        ],
      ),
    );
    if (onContextMenu == null) return carte;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) => onContextMenu!(details.globalPosition),
      onLongPress: bureau ? null : () => onContextMenu!(Offset.zero),
      child: carte,
    );
  }

  IconData get _icon => switch (source.origin) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'docx' => Icons.article_outlined,
    'pptx' => Icons.slideshow_outlined,
    'saisie' => Icons.edit_note_rounded,
    _ => Icons.description_outlined,
  };
}

class _FreeSetCard extends StatelessWidget {
  const _FreeSetCard({
    required this.set,
    required this.onTap,
    this.onContextMenu,
  });

  final StudySet set;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onContextMenu;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final count = switch (set.kind) {
      StudyKind.flashcards => '${set.cards.length} cartes',
      StudyKind.quiz => '${set.questions.length} questions',
      StudyKind.exercises => '${set.exercises.length} exercices',
      _ => 'Support de révision',
    };
    final carte = AppCard(
      onTap: onTap,
      padding: EdgeInsets.all(bureau ? 10 : 14),
      child: Row(
        children: [
          Container(
            width: bureau ? 36 : 44,
            height: bureau ? 36 : 44,
            decoration: BoxDecoration(
              color: MnemoColors.sandSoft,
              borderRadius: BorderRadius.circular(bureau ? 6 : 12),
            ),
            child: Icon(
              kindIcon(set.kind),
              color: MnemoColors.sandIcon,
              size: bureau ? 18 : 21,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  set.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Flexible(child: Pill(label: set.subject)),
                    const SizedBox(width: 8),
                    Text(
                      '${kindLabel(set.kind)} · $count',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: MnemoColors.textMuted,
          ),
        ],
      ),
    );
    if (onContextMenu == null) return carte;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) => onContextMenu!(details.globalPosition),
      onLongPress: bureau ? null : () => onContextMenu!(Offset.zero),
      child: carte,
    );
  }
}

class _AddOption extends StatelessWidget {
  const _AddOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: estBureau(context)
                  ? MnemoColors.primarySoft
                  : MnemoColors.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 20,
              color: estBureau(context)
                  ? MnemoColors.primary
                  : MnemoColors.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: MnemoColors.textMuted),
        ],
      ),
    );
  }
}

class _SourceInfoDialog extends StatefulWidget {
  const _SourceInfoDialog({required this.defaultTitle, this.note});

  final String defaultTitle;
  final String? note;

  @override
  State<_SourceInfoDialog> createState() => _SourceInfoDialogState();
}

class _SourceInfoDialogState extends State<_SourceInfoDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.defaultTitle,
  );
  final TextEditingController _subject = TextEditingController(text: 'Général');

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nommer ce cours'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Titre'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subject,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Matière'),
          ),
          if (widget.note != null) ...[
            const SizedBox(height: 14),
            Text(
              widget.note!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            if (title.isEmpty) return;
            final subject = _subject.text.trim();
            Navigator.pop(context, (
              title,
              subject.isEmpty ? 'Général' : subject,
            ));
          },
          child: const Text('Continuer'),
        ),
      ],
    );
  }
}

class _BatchSourceInfoDialog extends StatefulWidget {
  const _BatchSourceInfoDialog({required this.count});

  final int count;

  @override
  State<_BatchSourceInfoDialog> createState() => _BatchSourceInfoDialogState();
}

class _BatchSourceInfoDialogState extends State<_BatchSourceInfoDialog> {
  final TextEditingController _subject = TextEditingController(text: 'Général');

  @override
  void dispose() {
    _subject.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ajouter ${widget.count} cours'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _subject,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Matière commune'),
          ),
          const SizedBox(height: 14),
          Text(
            'Chaque cours portera le nom de son fichier. Tu pourras les '
            'renommer ensuite.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final subject = _subject.text.trim();
            Navigator.pop(context, subject.isEmpty ? 'Général' : subject);
          },
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}

class _TextSourceSheet extends StatefulWidget {
  const _TextSourceSheet();

  @override
  State<_TextSourceSheet> createState() => _TextSourceSheetState();
}

class _TextSourceSheetState extends State<_TextSourceSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _subject = TextEditingController(text: 'Général');
  final TextEditingController _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Coller un cours',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Idéal pour un cours copié depuis un document ou tes notes.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Titre du cours'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _subject,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Matière'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              minLines: 6,
              maxLines: 12,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Contenu du cours',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submit,
                child: const Text('Enregistrer le cours'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final title = _title.text.trim();
    final text = _text.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Donne un titre à ce cours.');
      return;
    }
    if (text.length < 40) {
      setState(
        () => _error =
            'Le texte est trop court pour créer un support de qualité.',
      );
      return;
    }
    final subject = _subject.text.trim();
    Navigator.pop(context, (
      title,
      subject.isEmpty ? 'Général' : subject,
      text,
    ));
  }
}
