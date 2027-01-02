import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/study_set.dart';
import '../../services/minuteur_etude.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../widgets/common.dart';
import '../widgets/figure_view.dart';
import '../widgets/markdown_view.dart';

class ExerciseSessionScreen extends StatefulWidget {
  const ExerciseSessionScreen({super.key, required this.setId});

  final String setId;

  @override
  State<ExerciseSessionScreen> createState() => _ExerciseSessionScreenState();
}

class _ExerciseSessionScreenState extends State<ExerciseSessionScreen> {
  List<ExerciseItem> _exercises = const [];
  int _index = 0;
  int _known = 0;
  bool _revealed = false;
  bool _finished = false;
  bool _loaded = false;
  MinuteurEtude? _minuteur;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final app = context.read<AppState>();
    final sets = app.sets.where((set) => set.id == widget.setId);
    if (sets.isEmpty) {
      _finished = true;
      return;
    }
    final set = sets.first;
    _exercises = set.exercises;
    if (_exercises.isEmpty) _finished = true;
    final sourceId = set.sourceId;
    if (!_finished && sourceId != null && app.sourceById(sourceId) != null) {
      _minuteur = MinuteurEtude(app, sourceId)..demarrer();
    }
  }

  @override
  void dispose() {
    _arreterMinuteur();
    super.dispose();
  }

  void _arreterMinuteur() {
    final minuteur = _minuteur;
    _minuteur = null;
    if (minuteur != null) unawaited(minuteur.arreter());
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final sets = app.sets.where((set) => set.id == widget.setId);
    final set = sets.isEmpty ? null : sets.first;
    if (set == null) {
      return const Scaffold(body: Center(child: Text('Ce support n\'existe plus.')));
    }
    if (_finished) {
      return _ExerciseResult(
        title: set.title,
        total: _exercises.length,
        known: _known,
        onClose: () => Navigator.of(context).pop(),
      );
    }
    final exercise = _exercises[_index];
    final bureau = estBureau(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(set.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${_index + 1} / ${_exercises.length}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: bureau ? 860 : double.infinity),
            child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 4, bureau ? 24 : 20, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (_index + (_revealed ? 1 : 0)) / _exercises.length,
                  minHeight: 5,
                  backgroundColor: MnemoColors.primarySoft,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 20, bureau ? 24 : 20, 12),
                children: [
                  Row(
                    children: [
                      Pill(
                        label: 'Exercice',
                        background: MnemoColors.primarySoft,
                        foreground: MnemoColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Pill(label: difficultyLabel(exercise.difficulty)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  MarkdownView(
                    markdown: exercise.question,
                    baseStyle: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontSize: 18, height: 1.5),
                  ),
                  if (exercise.figurePath != null) ...[
                    const SizedBox(height: 14),
                    FigureView(path: exercise.figurePath!, height: 190),
                  ],
                  if (_revealed) ...[
                    const SizedBox(height: 20),
                    AppCard(
                      color: MnemoColors.primarySoft,
                      borderColor: bureau
                          ? MnemoColors.primary.withValues(alpha: 0.25)
                          : null,
                      padding: EdgeInsets.all(bureau ? 14 : 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.task_alt_rounded, size: 16, color: MnemoColors.primary),
                              const SizedBox(width: 7),
                              Text(
                                'Correction',
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: MnemoColors.primary,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          MarkdownView(
                            markdown: exercise.answer,
                            compact: true,
                            baseStyle: TextStyle(
                              color: MnemoColors.primaryDark,
                              height: 1.55,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 0, bureau ? 24 : 20, bureau ? 16 : 12),
              child: _revealed
                  ? Row(
                      mainAxisAlignment: bureau
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.start,
                      children: [
                        if (bureau) ...[
                          OutlinedButton(
                            onPressed: () => _grade(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: MnemoColors.sandIcon,
                              side: BorderSide(color: MnemoColors.sand),
                            ),
                            child: const Text('À revoir'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => _grade(true),
                            child: const Text('Compris'),
                          ),
                        ] else ...[
                          Expanded(
                            child: FilledButton.tonal(
                              onPressed: () => _grade(false),
                              style: FilledButton.styleFrom(
                                backgroundColor: MnemoColors.sandSoft,
                                foregroundColor: MnemoColors.sandInk,
                              ),
                              child: const Text('À revoir'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _grade(true),
                              child: const Text('Compris'),
                            ),
                          ),
                        ],
                      ],
                    )
                  : bureau
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: () => setState(() => _revealed = true),
                            child: const Text('Voir la correction'),
                          ),
                        )
                      : SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => setState(() => _revealed = true),
                            child: const Text('Voir la correction'),
                          ),
                        ),
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _grade(bool known) async {
    final nextKnown = _known + (known ? 1 : 0);
    if (_index == _exercises.length - 1) {
      await context.read<AppState>().recordExerciseSession(widget.setId, _exercises.length, nextKnown);
      if (!mounted) return;
      setState(() {
        _known = nextKnown;
        _finished = true;
      });
      _arreterMinuteur();
      return;
    }
    setState(() {
      _known = nextKnown;
      _index += 1;
      _revealed = false;
    });
  }
}

class _ExerciseResult extends StatelessWidget {
  const _ExerciseResult({
    required this.title,
    required this.total,
    required this.known,
    required this.onClose,
  });

  final String title;
  final int total;
  final int known;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : known / total;
    final bureau = estBureau(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded)),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        child: colonneBureau(
          context,
          ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          children: [
            Center(
              child: ProgressRing(
                value: ratio,
                size: 140,
                stroke: 10,
                trackColor: MnemoColors.primarySoft,
                color: MnemoColors.primary,
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(ratio * 100).round()} %',
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1),
                    ),
                    Text('$known / $total', style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Exercices terminés',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 24),
            ),
            const SizedBox(height: 6),
            Text(
              'Tu as indiqué avoir compris $known exercice${known > 1 ? 's' : ''} sur $total.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 28),
            if (bureau)
              Center(
                child: FilledButton(onPressed: onClose, child: const Text('Revenir au support')),
              )
            else
              FilledButton(onPressed: onClose, child: const Text('Revenir au support')),
          ],
        ),
        ),
      ),
    );
  }
}
