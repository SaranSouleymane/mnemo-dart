import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/card_ref.dart';
import '../../models/session_progress.dart';
import '../../models/study_set.dart';
import '../../services/minuteur_etude.dart';
import '../../services/session_resume.dart';
import '../../services/srs.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/figure_view.dart';

class FlashcardSessionScreen extends StatefulWidget {
  const FlashcardSessionScreen({
    super.key,
    required this.setId,
    this.allCards = false,
    this.resume,
  });

  final String setId;
  final bool allCards;
  final SessionProgress? resume;

  @override
  State<FlashcardSessionScreen> createState() => _FlashcardSessionScreenState();
}

class _FlashcardSessionScreenState extends State<FlashcardSessionScreen> {
  final List<CardRef> _queue = [];
  final Map<ReviewGrade, int> _counts = {
    ReviewGrade.again: 0,
    ReviewGrade.hard: 0,
    ReviewGrade.good: 0,
    ReviewGrade.easy: 0,
  };
  int _position = 0;
  bool _flipped = false;
  bool _showHint = false;
  bool _busy = false;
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
    final saved = widget.resume;
    if (saved != null) {
      final restored = restoreFlashQueue(set, saved);
      final byId = {for (final card in set.cards) card.id: card};
      for (final id in restored.cardIds) {
        final card = byId[id];
        if (card != null) _queue.add(CardRef(set, card));
      }
      _position = restored.position;
      for (final entry in saved.grades.entries) {
        for (final grade in ReviewGrade.values) {
          if (grade.name == entry.key) _counts[grade] = entry.value;
        }
      }
    } else {
      final now = DateTime.now();
      final cards = widget.allCards
          ? set.cards
          : set.cards.where((card) => card.isDueAt(now)).toList();
      for (final card in cards) {
        _queue.add(CardRef(set, card));
      }
    }
    if (_queue.isEmpty || _position >= _queue.length) {
      _finished = true;
    }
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
      return const Scaffold(
        body: Center(child: Text('Ce support n\'existe plus.')),
      );
    }
    if (_finished || _queue.isEmpty) {
      return _SummaryScreen(
        set: set,
        reviewed: _counts.values.fold(0, (total, count) => total + count),
        counts: _counts,
        onClose: () => Navigator.of(context).pop(),
      );
    }

    final ref = _queue[_position];
    final card = _resolve(app, set, ref) ?? ref.card;
    final progress = _position / _queue.length;
    final bureau = estBureau(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(
          set.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${_position + 1} / ${_queue.length}',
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
                  value: progress,
                  minHeight: 5,
                  backgroundColor: MnemoColors.primarySoft,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 20, bureau ? 24 : 20, 12),
                child: GestureDetector(
                  onTap: () => setState(() => _flipped = !_flipped),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.03),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Container(
                      key: ValueKey('${card.id}-$_flipped'),
                      width: double.infinity,
                      padding: EdgeInsets.all(bureau ? 20 : 24),
                      decoration: BoxDecoration(
                        color: bureau
                            ? MnemoColors.surface
                            : MnemoColors.surfaceLow,
                        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
                        border: bureau
                            ? Border.all(
                                color: _flipped
                                    ? MnemoColors.primary.withValues(alpha: 0.35)
                                    : MnemoColors.border,
                              )
                            : null,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  _flipped ? 'RÉPONSE' : 'QUESTION',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.w700,
                                    color: MnemoColors.textMuted,
                                  ),
                                ),
                                const Spacer(),
                                if (!_flipped &&
                                    card.hint != null &&
                                    card.hint!.trim().isNotEmpty)
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _showHint = !_showHint),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 0,
                                      ),
                                      minimumSize: const Size(0, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Indice',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _flipped ? card.back : card.front,
                              style: TextStyle(
                                fontSize: _flipped ? 17 : 20,
                                height: 1.5,
                                fontWeight: _flipped
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                                color: MnemoColors.text,
                              ),
                            ),
                            if (_flipped && card.figurePath != null) ...[
                              const SizedBox(height: 16),
                              FigureView(path: card.figurePath!, height: 170),
                            ],
                            if (!_flipped &&
                                _showHint &&
                                card.hint != null) ...[
                              const SizedBox(height: 18),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: MnemoColors.sandSoft,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  card.hint!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: MnemoColors.sandInk,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 26),
                            if (!_flipped)
                              Row(
                                children: [
                                  Icon(
                                    Icons.touch_app_outlined,
                                    size: 15,
                                    color: MnemoColors.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Touche la carte pour révéler la réponse',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontSize: 11.5),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_flipped)
              Padding(
                padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 0, bureau ? 24 : 20, bureau ? 16 : 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: bureau ? 560 : double.infinity),
                    child: Row(
                      children: [
                        _GradeButton(
                          grade: ReviewGrade.again,
                          interval: SrsScheduler.preview(card, ReviewGrade.again),
                          color: MnemoColors.danger,
                          background: MnemoColors.dangerSoft,
                          onTap: _busy ? null : () => _grade(ReviewGrade.again),
                        ),
                        const SizedBox(width: 8),
                        _GradeButton(
                          grade: ReviewGrade.hard,
                          interval: SrsScheduler.preview(card, ReviewGrade.hard),
                          color: MnemoColors.sandIcon,
                          background: MnemoColors.sandSoft,
                          onTap: _busy ? null : () => _grade(ReviewGrade.hard),
                        ),
                        const SizedBox(width: 8),
                        _GradeButton(
                          grade: ReviewGrade.good,
                          interval: SrsScheduler.preview(card, ReviewGrade.good),
                          color: MnemoColors.primary,
                          background: MnemoColors.primarySoft,
                          onTap: _busy ? null : () => _grade(ReviewGrade.good),
                        ),
                        const SizedBox(width: 8),
                        _GradeButton(
                          grade: ReviewGrade.easy,
                          interval: SrsScheduler.preview(card, ReviewGrade.easy),
                          color: MnemoColors.onPrimary,
                          background: MnemoColors.primary,
                          onTap: _busy ? null : () => _grade(ReviewGrade.easy),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 0, bureau ? 24 : 20, bureau ? 16 : 12),
                child: bureau
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: () => setState(() => _flipped = true),
                          child: const Text('Afficher la réponse'),
                        ),
                      )
                    : SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => setState(() => _flipped = true),
                          child: const Text('Afficher la réponse'),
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

  FlashcardItem? _resolve(AppState app, StudySet set, CardRef ref) {
    for (final card in set.cards) {
      if (card.id == ref.card.id) return card;
    }
    return null;
  }

  Future<void> _grade(ReviewGrade grade) async {
    final ref = _queue[_position];
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _counts[grade] = (_counts[grade] ?? 0) + 1;
    });
    await app.gradeCard(ref.set.id, ref.card.id, grade);
    if (grade == ReviewGrade.again) {
      // La carte revient en fin de file : on la retravaille dans la même session.
      _queue.add(ref);
    }
    if (!mounted) return;
    final next = _position + 1;
    setState(() {
      _position = next;
      _flipped = false;
      _showHint = false;
      _busy = false;
      if (_position >= _queue.length) {
        _finished = true;
      }
    });
    if (_finished) {
      _arreterMinuteur();
      await app.clearProgress(widget.setId);
      await app.finishReviewSession(subject: ref.set.subject);
    } else {
      await app.saveProgress(
        SessionProgress(
          setId: widget.setId,
          kind: 'flashcards',
          position: _position,
          total: _queue.length,
          queue: [for (final item in _queue) item.card.id],
          grades: {
            for (final entry in _counts.entries) entry.key.name: entry.value,
          },
          updatedAt: DateTime.now(),
        ),
      );
    }
  }
}

class _GradeButton extends StatelessWidget {
  const _GradeButton({
    required this.grade,
    required this.interval,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final ReviewGrade grade;
  final String interval;
  final Color color;
  final Color background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Text(
                  grade.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  interval,
                  style: TextStyle(
                    fontSize: 10,
                    color: color.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryScreen extends StatelessWidget {
  const _SummaryScreen({
    required this.set,
    required this.reviewed,
    required this.counts,
    required this.onClose,
  });

  final StudySet set;
  final int reviewed;
  final Map<ReviewGrade, int> counts;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final again = counts[ReviewGrade.again] ?? 0;
    final good =
        (counts[ReviewGrade.good] ?? 0) + (counts[ReviewGrade.easy] ?? 0);
    final total = counts.values.fold(0, (sum, value) => sum + value);
    final success = total == 0 ? 0 : ((total - again) / total * 100).round();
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
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          children: [
            Center(
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: MnemoColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 32,
                  color: MnemoColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              reviewed == 0 ? 'Aucune carte à revoir' : 'Session terminée',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontSize: 24),
            ),
            const SizedBox(height: 6),
            Text(
              reviewed == 0
                  ? 'Reviens plus tard : les prochaines révisions seront bientôt dues.'
                  : 'Tu as travaillé $reviewed carte${reviewed > 1 ? 's' : ''}.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 26),
            if (reviewed > 0) ...[
              AppCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            value: '$success %',
                            label: 'Réussite',
                            icon: Icons.insights_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatTile(
                            value: '$good',
                            label: 'Bien / facile',
                            icon: Icons.thumb_up_alt_outlined,
                            accent: MnemoColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          size: 15,
                          color: MnemoColors.textMuted,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '$again carte${again > 1 ? 's' : ''} repasseront dans la prochaine session.',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],
            if (bureau)
              Center(
                child: FilledButton(
                  onPressed: onClose,
                  child: const Text('Revenir au support'),
                ),
              )
            else
              FilledButton(
                onPressed: onClose,
                child: const Text('Revenir au support'),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
