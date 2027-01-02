import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/study_set.dart';
import '../services/session_resume.dart';
import '../state/app_state.dart';
import 'format.dart';
import 'sessions/exercise_session.dart';
import 'sessions/session_launcher.dart';
import 'set_screen.dart';
import 'widgets/common.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.onOpenCreate});

  final VoidCallback onOpenCreate;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  String? _filter;
  final Set<String> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dueSets =
        app.sets
            .where(
              (set) =>
                  set.kind == StudyKind.flashcards && set.dueCardsAtNow > 0,
            )
            .toList()
          ..sort((a, b) => b.dueCardsAtNow.compareTo(a.dueCardsAtNow));
    final cards = app.setsOfKind(StudyKind.flashcards);
    final quizzes = app.setsOfKind(StudyKind.quiz);
    final exercises = app.setsOfKind(StudyKind.exercises);
    final texts = app.sets
        .where(
          (set) => set.kind == StudyKind.summary || set.kind == StudyKind.fiche,
        )
        .toList();

    final showCards = _filter == null || _filter == 'cards';
    final showQuiz = _filter == null || _filter == 'quiz';
    final showExercises = _filter == null || _filter == 'exercises';
    final showTexts = _filter == null || _filter == 'text';

    final bureau = estBureau(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: bureau
            ? const EdgeInsets.fromLTRB(24, 16, 24, 40)
            : const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Réviser',
            style: bureau
                ? Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 28)
                : Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 3),
          Text(
            'Une session courte vaut mieux qu\'une longue veille',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
          ),
          SizedBox(height: bureau ? 14 : 20),
          _ReviewHero(
            due: app.dueCount,
            goal: app.settings.dailyGoal,
            reviewedToday: app.reviewedToday,
            dueSets: dueSets,
            onStart: () => _startDue(context, dueSets),
          ),
          SizedBox(height: bureau ? 12 : 18),
          SizedBox(
            height: bureau ? 32 : 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'Tout',
                  selected: _filter == null,
                  onTap: () => setState(() => _filter = null),
                ),
                _FilterChip(
                  label: 'Cartes',
                  selected: _filter == 'cards',
                  onTap: () => setState(
                    () => _filter = _filter == 'cards' ? null : 'cards',
                  ),
                ),
                _FilterChip(
                  label: 'QCM',
                  selected: _filter == 'quiz',
                  onTap: () => setState(
                    () => _filter = _filter == 'quiz' ? null : 'quiz',
                  ),
                ),
                _FilterChip(
                  label: 'Exercices',
                  selected: _filter == 'exercises',
                  onTap: () => setState(
                    () => _filter = _filter == 'exercises' ? null : 'exercises',
                  ),
                ),
                _FilterChip(
                  label: 'Fiches',
                  selected: _filter == 'text',
                  onTap: () => setState(
                    () => _filter = _filter == 'text' ? null : 'text',
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: bureau ? 14 : 22),
          if (app.sets.isEmpty)
            EmptyState(
              icon: Icons.style_outlined,
              title: 'Rien à réviser pour l\'instant',
              message:
                  'Génère un premier support à partir d\'un cours : flashcards, QCM '
                  'ou exercices. Ils apparaîtront ici.',
              action: FilledButton(
                onPressed: widget.onOpenCreate,
                child: const Text('Créer un support'),
              ),
            )
          else ...[
            if (showCards) ...[
              _Section(
                title: 'Cartes',
                subtitle: cards.isEmpty
                    ? 'Aucune flashcard'
                    : '${cards.length} paquet${cards.length > 1 ? 's' : ''}',
                count: cards.length,
                expanded: _expanded.contains('cards'),
                onToggle: () => _toggle('cards'),
                emptyMessage: 'Crée des flashcards pour mémoriser activement.',
                children: [
                  for (final set in _visible(cards, 'cards'))
                    _cardsRow(context, app, set),
                ],
              ),
              const SizedBox(height: 26),
            ],
            if (showQuiz) ...[
              _Section(
                title: 'QCM',
                subtitle: quizzes.isEmpty
                    ? 'Aucun QCM'
                    : '${quizzes.length} QCM',
                count: quizzes.length,
                expanded: _expanded.contains('quiz'),
                onToggle: () => _toggle('quiz'),
                emptyMessage: 'Génère un QCM pour te tester avec correction.',
                children: [
                  for (final set in _visible(quizzes, 'quiz'))
                    _quizRow(context, app, set),
                ],
              ),
              const SizedBox(height: 26),
            ],
            if (showExercises) ...[
              _Section(
                title: 'Exercices',
                subtitle: exercises.isEmpty
                    ? 'Aucun exercice'
                    : '${exercises.length} série${exercises.length > 1 ? 's' : ''}',
                count: exercises.length,
                expanded: _expanded.contains('exercises'),
                onToggle: () => _toggle('exercises'),
                emptyMessage:
                    'Génère des exercices corrigés pour t\'entraîner.',
                children: [
                  for (final set in _visible(exercises, 'exercises'))
                    _SetRow(
                      set: set,
                      meta: '${set.exercises.length} exercices',
                      actionLabel: 'Faire',
                      onAction: () => _openExercises(context, set),
                      onTap: () => _openSet(context, set),
                    ),
                ],
              ),
              const SizedBox(height: 26),
            ],
            if (showTexts) ...[
              _Section(
                title: 'Fiches & résumés',
                subtitle: texts.isEmpty
                    ? 'Aucun support'
                    : '${texts.length} support${texts.length > 1 ? 's' : ''}',
                count: texts.length,
                expanded: _expanded.contains('text'),
                onToggle: () => _toggle('text'),
                emptyMessage: 'Résumés et fiches apparaîtront ici.',
                children: [
                  for (final set in _visible(texts, 'text'))
                    _SetRow(
                      set: set,
                      meta: kindLabel(set.kind),
                      actionLabel: 'Lire',
                      onAction: () => _openSet(context, set),
                      onTap: () => _openSet(context, set),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  void _toggle(String key) => setState(() {
    if (!_expanded.remove(key)) _expanded.add(key);
  });

  List<StudySet> _visible(List<StudySet> sets, String key) {
    if (_expanded.contains(key) || sets.length <= 4) return sets;
    return sets.take(4).toList();
  }

  void _openSet(BuildContext context, StudySet set) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => SetScreen(setId: set.id)));
  }

  Future<void> _openFlashcards(BuildContext context, StudySet set) =>
      openFlashcardsSession(context, set, allCards: set.dueCardsAtNow == 0);

  Future<void> _openQuiz(BuildContext context, StudySet set) =>
      openQuizSession(context, set);

  Widget _cardsRow(BuildContext context, AppState app, StudySet set) {
    final progress = app.progressFor(set.id);
    final restored = progress == null ? null : restoreFlashQueue(set, progress);
    final resuming = restored != null && restored.usable;
    final meta =
        '${set.cards.length} cartes · ${set.dueCardsAtNow} à revoir'
        '${resuming ? ' · reprise à ${restored.position}/${restored.cardIds.length}' : ''}';
    return _SetRow(
      set: set,
      meta: meta,
      actionLabel: resuming
          ? 'Reprendre'
          : (set.dueCardsAtNow > 0 ? 'Réviser' : 'Ouvrir'),
      onAction: () => _openFlashcards(context, set),
      onTap: () => _openSet(context, set),
    );
  }

  Widget _quizRow(BuildContext context, AppState app, StudySet set) {
    final progress = app.progressFor(set.id);
    final QuizResume? state = progress == null
        ? null
        : restoreQuizState(progress, set.questions);
    final resuming = state != null && state.usable;
    final last = set.lastAttempt;
    final best = set.bestAttempt;
    final parts = <String>['${set.questions.length} questions'];
    if (resuming) {
      parts.add(
        'en cours (${state.index + (state.validated ? 1 : 0)}/${set.questions.length})',
      );
    }
    if (last != null) {
      parts.add(
        last.completed
            ? 'dernière ${last.score}/${last.total}'
            : 'dernière ${last.score}/${last.answered} (incomplet)',
      );
    }
    if (best != null) parts.add('meilleur ${(best.ratio * 100).round()} %');
    return _SetRow(
      set: set,
      meta: parts.join(' · '),
      actionLabel: resuming ? 'Reprendre' : 'Commencer',
      onAction: () => _openQuiz(context, set),
      onTap: () => _openSet(context, set),
    );
  }

  void _openExercises(BuildContext context, StudySet set) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ExerciseSessionScreen(setId: set.id)),
    );
  }

  Future<void> _startDue(BuildContext context, List<StudySet> dueSets) async {
    if (dueSets.isEmpty) {
      showToast(context, 'Aucune carte n\'est due pour le moment.');
      return;
    }
    if (dueSets.length == 1) {
      _openFlashcards(context, dueSets.first);
      return;
    }
    final choice = await ouvrirFeuille<StudySet>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.75,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text(
                'Choisir un support',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              for (final set in dueSets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () => Navigator.pop(context, set),
                    child: Row(
                      children: [
                        Icon(
                          Icons.style_outlined,
                          size: 20,
                          color: MnemoColors.primary,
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
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                set.subject,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Pill(
                          label: '${set.dueCardsAtNow} dues',
                          background: MnemoColors.primarySoft,
                          foreground: MnemoColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice != null && context.mounted) _openFlashcards(context, choice);
  }
}

class _ReviewHero extends StatelessWidget {
  const _ReviewHero({
    required this.due,
    required this.goal,
    required this.reviewedToday,
    required this.dueSets,
    required this.onStart,
  });

  final int due;
  final int goal;
  final int reviewedToday;
  final List<StudySet> dueSets;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final progress = goal == 0 ? 0.0 : reviewedToday / goal;
    final encre = bureau ? MnemoColors.text : MnemoColors.onPrimaryContainer;
    return Container(
      padding: EdgeInsets.all(bureau ? 16 : 20),
      decoration: BoxDecoration(
        color: bureau ? MnemoColors.surface : MnemoColors.primaryContainer,
        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
        border: bureau ? Border.all(color: MnemoColors.border) : null,
      ),
      child: Row(
        children: [
          ProgressRing(
            value: progress,
            size: bureau ? 64 : 74,
            stroke: bureau ? 6 : 7,
            trackColor: bureau
                ? MnemoColors.primarySoft
                : MnemoColors.onPrimaryContainer.withValues(alpha: 0.18),
            color: MnemoColors.primary,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$due',
                  style: TextStyle(
                    fontSize: bureau ? 20 : 23,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: encre,
                  ),
                ),
                Text(
                  'dues',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: encre.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  due > 0 ? 'Ta session du jour' : 'Tout est à jour',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: encre),
                ),
                const SizedBox(height: 3),
                Text(
                  due > 0
                      ? '$reviewedToday / $goal révisions aujourd\'hui'
                      : 'Reviens demain, ou révise par plaisir.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: encre.withValues(alpha: 0.78),
                  ),
                ),
                SizedBox(height: bureau ? 8 : 12),
                FilledButton(
                  onPressed: onStart,
                  style: bureau
                      ? FilledButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        )
                      : null,
                  child: Text(due > 0 ? 'Commencer' : 'Voir mes cartes'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.children,
    required this.emptyMessage,
  });

  final String title;
  final String subtitle;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, subtitle: subtitle),
        if (count == 0)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              emptyMessage,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          )
        else ...[
          for (final child in children) ...[
            child,
            SizedBox(height: estBureau(context) ? 8 : 10),
          ],
          if (count > 4)
            Center(
              child: TextButton(
                onPressed: onToggle,
                child: Text(expanded ? 'Réduire' : 'Voir les $count supports'),
              ),
            ),
        ],
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.set,
    required this.meta,
    required this.actionLabel,
    required this.onAction,
    required this.onTap,
  });

  final StudySet set;
  final String meta;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.all(bureau ? 10 : 14),
      child: Row(
        children: [
          Container(
            width: bureau ? 36 : 42,
            height: bureau ? 36 : 42,
            decoration: BoxDecoration(
              color: bureau
                  ? MnemoColors.primarySoft
                  : MnemoColors.secondaryContainer,
              borderRadius: BorderRadius.circular(bureau ? 6 : 12),
            ),
            child: Icon(
              kindIcon(set.kind),
              size: bureau ? 18 : 20,
              color: bureau
                  ? MnemoColors.primary
                  : MnemoColors.onSecondaryContainer,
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
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${set.subject} · $meta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: onAction,
            style: bureau
                ? FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    backgroundColor: MnemoColors.background,
                    foregroundColor: MnemoColors.primary,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
