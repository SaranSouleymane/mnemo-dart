import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/study_set.dart';
import '../services/export_service.dart';
import '../state/app_state.dart';
import 'export_dialogs.dart';
import 'format.dart';
import 'set_screen.dart';
import 'widgets/common.dart';
import 'widgets/set_content.dart';

class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.set, this.note});

  final StudySet set;
  final String? note;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    final set = widget.set;
    final meta = switch (set.kind) {
      StudyKind.flashcards => '${set.cards.length} cartes',
      StudyKind.quiz => '${set.questions.length} questions',
      StudyKind.exercises => '${set.exercises.length} exercices',
      _ => 'Support complet',
    };

    final bureau = estBureau(context);

    final contenu = ListView(
      padding: EdgeInsets.fromLTRB(
        bureau ? 24 : 20,
        bureau ? 8 : 4,
        bureau ? 24 : 20,
        24,
      ),
      children: [
        if (set.demo)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: DemoBanner(),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AiDisclaimer(note: widget.note),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Pill(
              label: kindLabel(set.kind),
              background: MnemoColors.primarySoft,
              foreground: MnemoColors.primary,
              icon: kindIcon(set.kind),
            ),
            Pill(label: difficultyLabel(set.difficulty)),
            Pill(label: meta),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          set.title,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontSize: bureau ? 20 : 24),
        ),
        const SizedBox(height: 4),
        Text(
          set.subject,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
        ),
        const SizedBox(height: 20),
        SetContent(set: set),
      ],
    );

    final page = Scaffold(
      appBar: AppBar(
        title: const Text('Aperçu'),
        actions: [
          IconButton(
            tooltip: 'Exporter en PDF',
            onPressed: () async {
              try {
                await ExportService.shareStudySetPdf(set);
              } catch (_) {
                if (context.mounted) showToast(context, 'Export PDF impossible.');
              }
            },
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      // Bureau : barre de commandes compacte en haut de la zone de contenu.
      body: bureau
          ? Column(
              children: [
                colonneBureau(
                  context,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                    child: Row(
                      children: [
                        Tooltip(
                          message: 'Partager le support',
                          waitDuration: const Duration(milliseconds: 600),
                          child: OutlinedButton.icon(
                            onPressed: () => _shareJson(context),
                            icon: const Icon(Icons.ios_share_rounded, size: 16),
                            label: const Text('Partager'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: _saved
                              ? 'Ouvrir le support'
                              : 'Enregistrer dans la bibliothèque (Ctrl+S)',
                          waitDuration: const Duration(milliseconds: 600),
                          child: FilledButton.icon(
                            onPressed: _saved ? () => _openSet(context) : _save,
                            icon: Icon(
                              _saved
                                  ? Icons.open_in_new_rounded
                                  : Icons.check_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _saved ? 'Ouvrir le support' : 'Enregistrer',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: colonneBureau(context, contenu)),
              ],
            )
          : colonneBureau(context, contenu),
      bottomNavigationBar: bureau
          ? null
          : SafeArea(
              child: Container(
                decoration: BoxDecoration(
                  color: MnemoColors.surface,
                  border: Border(top: BorderSide(color: MnemoColors.border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _saved ? () => _openSet(context) : _save,
                          child: Text(_saved ? 'Ouvrir le support' : 'Enregistrer'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => _shareJson(context),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(52, 54),
                        ),
                        child: const Icon(Icons.ios_share_rounded, size: 19),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
    if (!bureau) return page;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (!_saved) _save();
        },
      },
      child: Focus(autofocus: true, child: page),
    );
  }

  Future<void> _save() async {
    final app = context.read<AppState>();
    await app.addSet(widget.set);
    if (!mounted) return;
    setState(() => _saved = true);
    showToast(context, 'Support enregistré dans ta bibliothèque.');
  }

  void _openSet(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => SetScreen(setId: widget.set.id)),
    );
  }

  Future<void> _shareJson(BuildContext context) async {
    final app = context.read<AppState>();
    final source = app.sourceById(widget.set.sourceId);
    try {
      var withFile = false;
      if (source != null && ExportService.canShareSourceFile(source)) {
        final info = await ExportService.sourceFilesInfo([source]);
        if (!context.mounted) return;
        final choix = await demanderPartageAvecFichier(
          context,
          titre: widget.set.title,
          fileName: source.fileName?.trim().isNotEmpty == true
              ? source.fileName!
              : source.title,
          bytes: info.bytes,
        );
        if (choix == null) return;
        withFile = choix;
      }
      await ExportService.shareStudySet(
        widget.set,
        source: source,
        withFile: withFile,
      );
    } catch (_) {
      if (!mounted) return;
      showToast(this.context, 'Export impossible.');
    }
  }
}
