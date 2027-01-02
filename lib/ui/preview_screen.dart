import 'package:flutter/material.dart';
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

    return Scaffold(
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
      body: colonneBureau(
        context,
        ListView(
          padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, bureau ? 12 : 4, bureau ? 24 : 20, 24),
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
          Text(set.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: bureau ? 20 : 24)),
          const SizedBox(height: 4),
          Text(
            set.subject,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
          ),
          const SizedBox(height: 20),
          SetContent(set: set),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: MnemoColors.surface,
            border: Border(top: BorderSide(color: MnemoColors.border)),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bureau ? 860 : double.infinity),
              child: Padding(
                padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 12, bureau ? 24 : 20, bureau ? 16 : 12),
                child: Row(
                  mainAxisAlignment: bureau ? MainAxisAlignment.end : MainAxisAlignment.start,
                  children: [
                    if (bureau) ...[
                      OutlinedButton(
                        onPressed: () => _shareJson(context),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(40, 40),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Icon(Icons.ios_share_rounded, size: 19),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _saved ? () => _openSet(context) : _save,
                        child: Text(_saved ? 'Ouvrir le support' : 'Enregistrer'),
                      ),
                    ] else ...[
                      Expanded(
                        child: FilledButton(
                          onPressed: _saved ? () => _openSet(context) : _save,
                          child: Text(_saved ? 'Ouvrir le support' : 'Enregistrer'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => _shareJson(context),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(52, 54)),
                        child: const Icon(Icons.ios_share_rounded, size: 19),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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
