import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/session_progress.dart';
import '../../models/study_set.dart';
import '../../services/minuteur_etude.dart';
import '../../services/session_resume.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../widgets/common.dart';

class QuizSessionScreen extends StatefulWidget {
  const QuizSessionScreen({super.key, required this.setId, this.resume});

  final String setId;
  final SessionProgress? resume;

  @override
  State<QuizSessionScreen> createState() => _QuizSessionScreenState();
}

class _QuizSessionScreenState extends State<QuizSessionScreen> {
  List<QuizItem> _questions = const [];
  int _index = 0;
  final Set<int> _selected = {};
  bool _validated = false;
  bool _finished = false;
  bool _loaded = false;
  bool _leaving = false;
  int _score = 0;
  AppState? _app;
  MinuteurEtude? _minuteur;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final app = context.read<AppState>();
    _app = app;
    final sets = app.sets.where((set) => set.id == widget.setId);
    if (sets.isEmpty) {
      _finished = true;
      return;
    }
    final set = sets.first;
    _questions = set.questions;
    if (_questions.isEmpty) {
      _finished = true;
      return;
    }
    final saved = widget.resume;
    if (saved != null) {
      final state = restoreQuizState(saved, _questions);
      _index = state.index;
      _score = state.score;
      _selected.addAll(state.selected);
      _validated = state.validated;
    }
    final sourceId = set.sourceId;
    if (sourceId != null && app.sourceById(sourceId) != null) {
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
      return const Scaffold(
        body: Center(child: Text('Ce support n\'existe plus.')),
      );
    }
    if (_finished) {
      return _ResultScreen(
        set: set,
        score: _score,
        total: _questions.length,
        onClose: () => Navigator.of(context).pop(),
        onRestart: _restart,
      );
    }
    final question = _questions[_index];
    final isMultiple = question.type == 'multiple';
    final bureau = estBureau(context);

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop || _leaving) return;
        _leaving = true;
        _recordUnfinished();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: _exit,
            icon: const Icon(Icons.close_rounded),
          ),
          title: Text(set.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_index + 1} / ${_questions.length}',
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
                    value: (_index + (_validated ? 1 : 0)) / _questions.length,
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
                          label: question.typeLabel,
                          background: MnemoColors.primarySoft,
                          foreground: MnemoColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Pill(label: difficultyLabel(question.difficulty)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      question.question,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: 19,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isMultiple
                          ? 'Plusieurs réponses possibles'
                          : 'Une seule réponse',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 18),
                    for (
                      var option = 0;
                      option < question.options.length;
                      option++
                    )
                      _OptionTile(
                        letter: String.fromCharCode(65 + option),
                        text: question.options[option],
                        state: _optionState(question, option),
                        onTap: _validated
                            ? null
                            : () => setState(() {
                                if (isMultiple) {
                                  if (!_selected.add(option)) {
                                    _selected.remove(option);
                                  }
                                } else {
                                  _selected
                                    ..clear()
                                    ..add(option);
                                }
                              }),
                      ),
                    if (_validated &&
                        question.explanation.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      AppCard(
                        color: MnemoColors.sandSoft,
                        borderColor: bureau
                            ? MnemoColors.sand.withValues(alpha: 0.45)
                            : null,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.lightbulb_outline_rounded,
                                  size: 16,
                                  color: MnemoColors.sandIcon,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Explication',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: MnemoColors.sandInk,
                                      ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              question.explanation,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: MnemoColors.sandInk,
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
                child: bureau
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _validated
                              ? _next
                              : (_selected.isEmpty
                                    ? null
                                    : () => _validate(question)),
                          child: Text(
                            _validated
                                ? (_index == _questions.length - 1
                                      ? 'Voir le résultat'
                                      : 'Question suivante')
                                : 'Valider',
                          ),
                        ),
                      )
                    : SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _validated
                              ? _next
                              : (_selected.isEmpty
                                    ? null
                                    : () => _validate(question)),
                          child: Text(
                            _validated
                                ? (_index == _questions.length - 1
                                      ? 'Voir le résultat'
                                      : 'Question suivante')
                                : 'Valider',
                          ),
                        ),
                      ),
              ),
            ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  _OptionState _optionState(QuizItem question, int option) {
    if (!_validated) {
      return _selected.contains(option)
          ? _OptionState.selected
          : _OptionState.idle;
    }
    final correct = question.correct.contains(option);
    if (correct) return _OptionState.correct;
    if (_selected.contains(option)) return _OptionState.wrong;
    return _OptionState.idle;
  }

  Future<void> _validate(QuizItem question) async {
    final correct = question.isCorrect(_selected);
    setState(() {
      _validated = true;
      if (correct) _score += 1;
    });
    await _saveProgress();
  }

  Future<void> _next() async {
    final app = _app ?? context.read<AppState>();
    if (_index == _questions.length - 1) {
      await app.recordQuizAttempt(
        widget.setId,
        _score,
        _questions.length,
        answered: _questions.length,
      );
      await app.clearProgress(widget.setId);
      if (!mounted) return;
      setState(() => _finished = true);
      _arreterMinuteur();
      return;
    }
    setState(() {
      _index += 1;
      _selected.clear();
      _validated = false;
    });
    await _saveProgress();
  }

  void _restart() {
    setState(() {
      _index = 0;
      _selected.clear();
      _validated = false;
      _score = 0;
      _finished = false;
    });
    final app = _app ?? context.read<AppState>();
    final sets = app.sets.where((set) => set.id == widget.setId);
    final sourceId = sets.isEmpty ? null : sets.first.sourceId;
    if (sourceId != null && app.sourceById(sourceId) != null) {
      _minuteur = MinuteurEtude(app, sourceId)..demarrer();
    }
  }

  Future<void> _saveProgress() async {
    if (_questions.isEmpty) return;
    await (_app ?? context.read<AppState>()).saveProgress(
      SessionProgress(
        setId: widget.setId,
        kind: 'quiz',
        position: _index,
        total: _questions.length,
        score: _score,
        selected: _selected.toList(),
        validated: _validated,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _exit() async {
    if (_leaving) return;
    _leaving = true;
    await _recordUnfinished();
    if (mounted) Navigator.of(context).pop();
  }

  /// Enregistre ce qui a été fait avant de quitter : tentative complète si
  /// toutes les questions ont été répondues, partielle sinon. La progression
  /// reste sauvegardée pour permettre la reprise.
  Future<void> _recordUnfinished() async {
    if (_finished || _questions.isEmpty) return;
    final answered = (_index + (_validated ? 1 : 0)).clamp(
      0,
      _questions.length,
    );
    if (answered == 0) return;
    final app = _app ?? context.read<AppState>();
    if (answered >= _questions.length) {
      await app.recordQuizAttempt(
        widget.setId,
        _score,
        _questions.length,
        answered: answered,
      );
      await app.clearProgress(widget.setId);
    } else {
      await app.recordQuizAttempt(
        widget.setId,
        _score,
        _questions.length,
        answered: answered,
        completed: false,
      );
    }
  }
}

enum _OptionState { idle, selected, correct, wrong }

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.letter,
    required this.text,
    required this.state,
    required this.onTap,
  });

  final String letter;
  final String text;
  final _OptionState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final rayon = BorderRadius.circular(bureau ? 14 : 12);
    final (background, border, foreground) = switch (state) {
      _OptionState.selected => (
        MnemoColors.primarySoft,
        MnemoColors.primary,
        MnemoColors.primaryDark,
      ),
      _OptionState.correct => (
        MnemoColors.primarySoft,
        MnemoColors.primary,
        MnemoColors.primaryDark,
      ),
      _OptionState.wrong => (
        MnemoColors.dangerSoft,
        MnemoColors.danger,
        MnemoColors.danger,
      ),
      _OptionState.idle => (
        bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
        MnemoColors.border,
        MnemoColors.text,
      ),
    };
    final icon = switch (state) {
      _OptionState.selected => Icons.radio_button_checked_rounded,
      _OptionState.correct => Icons.check_circle_rounded,
      _OptionState.wrong => Icons.cancel_rounded,
      _OptionState.idle => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: background,
        borderRadius: rayon,
        child: InkWell(
          borderRadius: rayon,
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: bureau ? 13 : 14),
            decoration: BoxDecoration(
              borderRadius: rayon,
              border: bureau ? Border.all(color: border) : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: state == _OptionState.idle
                        ? (bureau
                            ? MnemoColors.background
                            : MnemoColors.surface)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        fontWeight: state == _OptionState.idle
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(icon, size: 19, color: foreground),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultScreen extends StatelessWidget {
  const _ResultScreen({
    required this.set,
    required this.score,
    required this.total,
    required this.onClose,
    required this.onRestart,
  });

  final StudySet set;
  final int score;
  final int total;
  final VoidCallback onClose;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final double ratio = total == 0 ? 0 : score / total;
    final percent = (ratio * 100).round();
    final message = total == 0
        ? 'Aucune question dans ce QCM.'
        : percent >= 80
        ? 'Très solide. Continue à espacer tes révisions.'
        : percent >= 50
        ? 'Les bases sont là. Revois les points manqués.'
        : 'Relis la fiche du cours avant de refaire ce QCM.';
    final bureau = estBureau(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(set.title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                      '$percent %',
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                      ),
                    ),
                    Text(
                      '$score / $total',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              total == 0 ? 'QCM vide' : 'Résultat',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontSize: 24),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 28),
            if (bureau) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: onRestart,
                    child: const Text('Recommencer le QCM'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onClose,
                    child: const Text('Revenir au support'),
                  ),
                ],
              ),
            ] else ...[
              FilledButton(
                onPressed: onClose,
                child: const Text('Revenir au support'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onRestart,
                child: const Text('Recommencer le QCM'),
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}
