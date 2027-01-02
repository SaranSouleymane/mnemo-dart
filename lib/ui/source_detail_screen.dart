import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/source.dart';
import '../models/study_set.dart';
import '../services/export_service.dart';
import '../services/source_file_store.dart';
import '../state/app_state.dart';
import 'create_screen.dart';
import 'format.dart';
import 'reader/source_reader_screen.dart';
import 'set_screen.dart';
import 'widgets/common.dart';

class SourceDetailScreen extends StatelessWidget {
  const SourceDetailScreen({super.key, required this.sourceId});

  final String sourceId;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final source = app.sourceById(sourceId);
    if (source == null) {
      return const Scaffold(
        body: Center(child: Text('Ce cours n\'existe plus.')),
      );
    }
    final sets = app.setsForSource(sourceId);
    final hasFile = sourceFileExists(source.filePath);
    final lecture = app.readingFor(sourceId);
    final bureau = estBureau(context);

    final boutonPrincipal = FilledButton.icon(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CreateScreen(initialSource: source)),
      ),
      icon: Icon(
        source.needsPreparation
            ? Icons.download_outlined
            : Icons.auto_awesome_outlined,
        size: bureau ? 16 : 18,
      ),
      label: Text(
        source.needsPreparation ? 'Préparer le cours' : 'Générer un support',
      ),
    );
    final boutonPartage = OutlinedButton(
      onPressed: () async {
        try {
          await ExportService.shareSourceFile(source);
        } catch (_) {
          if (context.mounted) {
            showToast(
              context,
              'Export impossible : ce cours n\'a plus de fichier à partager.',
            );
          }
        }
      },
      style: bureau
          ? OutlinedButton.styleFrom(
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
            )
          : OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
      child: const Icon(Icons.ios_share_rounded, size: 19),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cours'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (value) async {
              switch (value) {
                case 'edit':
                  await _edit(context, app, source);
                  break;
                case 'export':
                  try {
                    await ExportService.shareSourceFile(source);
                  } catch (_) {
                    if (context.mounted) {
                      showToast(
                        context,
                        'Export impossible : ce cours n\'a plus de fichier à partager.',
                      );
                    }
                  }
                  break;
                case 'delete':
                  final confirmed = await _confirmDelete(context);
                  if (confirmed && context.mounted) {
                    await app.deleteSource(source.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Modifier le titre')),
              PopupMenuItem(value: 'export', child: Text('Exporter ce cours')),
              PopupMenuItem(value: 'delete', child: Text('Supprimer le cours')),
            ],
          ),
        ],
      ),
      body: colonneBureau(
        context,
        ListView(
          padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, bureau ? 8 : 4, bureau ? 24 : 20, 28),
          children: [
            Row(
              crossAxisAlignment: bureau
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  width: bureau ? 42 : 48,
                  height: bureau ? 42 : 48,
                  decoration: BoxDecoration(
                    color: bureau
                        ? MnemoColors.primarySoft
                        : MnemoColors.secondaryContainer,
                    borderRadius: BorderRadius.circular(bureau ? 11 : 12),
                  ),
                  child: Icon(
                    Icons.description_outlined,
                    color: bureau
                        ? MnemoColors.primary
                        : MnemoColors.onSecondaryContainer,
                    size: bureau ? 21 : 24,
                  ),
                ),
                SizedBox(width: bureau ? 12 : 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        source.title,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontSize: bureau ? 28 : 24,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Pill(
                            label: _originLabel(source.origin),
                            background: MnemoColors.primarySoft,
                            foreground: MnemoColors.primary,
                            icon: Icons.upload_file_outlined,
                          ),
                          Pill(label: source.subject),
                          Pill(
                            label: source.needsPreparation
                                ? 'Texte à extraire'
                                : charsLabel(source.characters),
                          ),
                          if (lecture != null && lecture.fraction > 0)
                            Pill(
                              label: lecture.termine
                                  ? 'Cours lu'
                                  : 'Lu à ${lecture.pourcent} %',
                              background: lecture.termine
                                  ? MnemoColors.primarySoft
                                  : null,
                              foreground: lecture.termine
                                  ? MnemoColors.primary
                                  : null,
                              icon: lecture.termine
                                  ? Icons.check_circle_rounded
                                  : Icons.menu_book_rounded,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (bureau) ...[
                  const SizedBox(width: 16),
                  boutonPrincipal,
                  const SizedBox(width: 8),
                  boutonPartage,
                ],
              ],
            ),
            if (bureau) const SizedBox(height: 16) else ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: boutonPrincipal),
                  const SizedBox(width: 10),
                  boutonPartage,
                ],
              ),
            ],
            const SizedBox(height: 12),
          AppCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SourceReaderScreen(sourceId: source.id),
              ),
            ),
            padding: EdgeInsets.all(bureau ? 10 : 14),
            child: Row(
              children: [
                Container(
                  width: bureau ? 36 : 40,
                  height: bureau ? 36 : 40,
                  decoration: BoxDecoration(
                    color: MnemoColors.sandSoft,
                    borderRadius: BorderRadius.circular(bureau ? 6 : 12),
                  ),
                  child: Icon(
                    Icons.menu_book_outlined,
                    color: MnemoColors.sandIcon,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasFile ? 'Ouvrir le document' : 'Lire le texte extrait',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasFile
                            ? (source.fileName ?? source.title)
                            : 'Le fichier d\'origine n\'est pas disponible',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: MnemoColors.textMuted,
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          SectionHeader(
            title: 'Supports générés',
            subtitle: sets.isEmpty ? 'Aucun support pour ce cours' : '${sets.length} support${sets.length > 1 ? 's' : ''}',
          ),
          if (sets.isEmpty)
            AppCard(
              padding: EdgeInsets.all(bureau ? 14 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transforme ce cours en fiche, flashcards, QCM ou exercices.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => CreateScreen(initialSource: source)),
                    ),
                    child: const Text('Choisir un format'),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                for (final set in sets) ...[
                  _SetRow(set: set),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Contenu du cours',
            subtitle: source.needsPreparation
                ? 'Texte pas encore extrait'
                : 'Texte masqué',
          ),
          AppCard(
            padding: EdgeInsets.all(bureau ? 14 : 18),
            child: source.needsPreparation
                ? Text(
                    'Le fichier est enregistré sur cet appareil. Son texte sera '
                    'extrait une seule fois, à la première génération de support, '
                    'puis conservé page par page pour les générations suivantes.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                  )
                : _SourceText(text: source.text),
          ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, AppState app, SourceDoc source) async {
    final titleController = TextEditingController(text: source.title);
    final subjectController = TextEditingController(text: source.subject);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifier le cours'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Titre'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: subjectController,
              decoration: const InputDecoration(labelText: 'Matière'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (saved == true && titleController.text.trim().isNotEmpty) {
      await app.updateSource(source.copyWith(
        title: titleController.text.trim(),
        subject: subjectController.text.trim().isEmpty ? 'Général' : subjectController.text.trim(),
        updatedAt: DateTime.now(),
      ));
    }
    titleController.dispose();
    subjectController.dispose();
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce cours ?'),
        content: const Text(
          'Le texte du cours et tous les supports générés à partir de lui seront supprimés. '
          'Cette action ne peut pas être annulée.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: MnemoColors.danger),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  String _originLabel(String origin) => switch (origin) {
        'pdf' => 'PDF',
        'docx' => 'Word',
        'pptx' => 'PowerPoint',
        'txt' => 'Texte',
        'saisie' => 'Saisie manuelle',
        'import' => 'Import',
        _ => 'Cours',
      };
}

class _SourceText extends StatefulWidget {
  const _SourceText({required this.text});

  final String text;

  @override
  State<_SourceText> createState() => _SourceTextState();
}

class _SourceTextState extends State<_SourceText> {
  static const _limit = 1400;
  bool _open = false;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      final bouton = OutlinedButton.icon(
        onPressed: () => setState(() => _open = true),
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: const Text('Afficher le texte du cours'),
      );
      if (estBureau(context)) {
        return Align(alignment: Alignment.centerLeft, child: bouton);
      }
      return SizedBox(width: double.infinity, child: bouton);
    }
    final full = widget.text.trim();
    final shown = _expanded || full.length <= _limit
        ? full
        : '${full.substring(0, _limit)}…';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          shown,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 13,
            height: 1.6,
            color: MnemoColors.text,
          ),
        ),
        Row(
          children: [
            if (full.length > _limit)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(_expanded ? 'Réduire' : 'Afficher tout le cours'),
              ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _open = false;
                _expanded = false;
              }),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Masquer'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({required this.set});

  final StudySet set;

  @override
  Widget build(BuildContext context) {
    final meta = switch (set.kind) {
      StudyKind.flashcards => '${set.cards.length} cartes · ${set.dueCardsAtNow} à revoir',
      StudyKind.quiz => '${set.questions.length} questions',
      StudyKind.exercises => '${set.exercises.length} exercices',
      _ => 'Support de révision',
    };
    final bureau = estBureau(context);
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SetScreen(setId: set.id)),
      ),
      padding: EdgeInsets.all(bureau ? 10 : 14),
      child: Row(
        children: [
          Container(
            width: bureau ? 36 : 40,
            height: bureau ? 36 : 40,
            decoration: BoxDecoration(
              color: bureau
                  ? MnemoColors.primarySoft
                  : MnemoColors.secondaryContainer,
              borderRadius: BorderRadius.circular(bureau ? 6 : 12),
            ),
            child: Icon(
              kindIcon(set.kind),
              color: bureau
                  ? MnemoColors.primary
                  : MnemoColors.onSecondaryContainer,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  set.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text('${kindLabel(set.kind)} · $meta', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: MnemoColors.textMuted),
        ],
      ),
    );
  }
}
