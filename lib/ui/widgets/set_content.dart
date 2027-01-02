import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/study_set.dart';
import '../format.dart';
import 'common.dart';
import 'figure_view.dart';
import 'markdown_view.dart';

/// Affichage statique d'un support : sert à l'aperçu après génération
/// et à la consultation depuis la bibliothèque.
class SetContent extends StatelessWidget {
  const SetContent({super.key, required this.set});

  final StudySet set;

  @override
  Widget build(BuildContext context) {
    return switch (set.kind) {
      StudyKind.summary || StudyKind.fiche => _textual(context),
      StudyKind.flashcards => _flashcards(context),
      StudyKind.quiz => _quiz(context),
      StudyKind.exercises => _exercises(context),
    };
  }

  Widget _textual(BuildContext context) {
    final content = set.content?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (content.isNotEmpty)
          AppCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: MarkdownView(markdown: content),
          ),
        if (set.figures.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.image_outlined, size: 16, color: MnemoColors.textMuted),
                    const SizedBox(width: 7),
                    Text(
                      'Schémas du cours',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                for (final figure in set.figures) ...[
                  const SizedBox(height: 12),
                  FigureView(path: figure.path, caption: figure.caption, height: 190),
                ],
              ],
            ),
          ),
        ],
        if (set.keyPoints.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppCard(
            color: MnemoColors.sandSoft,
            borderColor: estBureau(context)
                ? MnemoColors.sand.withValues(alpha: 0.45)
                : null,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.push_pin_outlined, size: 17, color: MnemoColors.sandIcon),
                    const SizedBox(width: 8),
                    Text(
                      'À retenir',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: MnemoColors.sandInk,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final point in set.keyPoints)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: 7, right: 8),
                          child: SizedBox(
                            width: 5,
                            height: 5,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: MnemoColors.sandIcon, shape: BoxShape.circle),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            point,
                            style: TextStyle(fontSize: 13, height: 1.5, color: MnemoColors.sandInk),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _flashcards(BuildContext context) {
    if (set.cards.isEmpty) return const _EmptyContent();
    return Column(
      children: [
        for (var index = 0; index < set.cards.length; index++) ...[
          _FlashcardPreview(index: index, card: set.cards[index]),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _quiz(BuildContext context) {
    if (set.questions.isEmpty) return const _EmptyContent();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.checklist_rounded, size: 16, color: MnemoColors.textMuted),
            const SizedBox(width: 7),
            Text(
              'Correction affichée',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var index = 0; index < set.questions.length; index++) ...[
          _QuizPreview(index: index, question: set.questions[index]),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _exercises(BuildContext context) {
    if (set.exercises.isEmpty) return const _EmptyContent();
    return Column(
      children: [
        for (var index = 0; index < set.exercises.length; index++) ...[
          _ExercisePreview(index: index, exercise: set.exercises[index]),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _EmptyContent extends StatelessWidget {
  const _EmptyContent();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Text(
        'Ce support ne contient aucun élément. Tu peux le supprimer et en générer un nouveau.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _FlashcardPreview extends StatelessWidget {
  const _FlashcardPreview({required this.index, required this.card});

  final int index;
  final FlashcardItem card;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${index + 1}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: MnemoColors.textMuted,
                ),
              ),
              const Spacer(),
              Pill(
                label: card.mastered ? 'Acquise' : (card.reps == 0 ? 'Nouvelle' : 'En cours'),
                background: card.mastered ? MnemoColors.primarySoft : MnemoColors.background,
                foreground: card.mastered ? MnemoColors.primary : MnemoColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            card.front,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.4),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 9),
            child: Divider(height: 1),
          ),
          Text(
            card.back,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 13, height: 1.5),
          ),
          if (card.hint != null && card.hint!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Indice : ${card.hint}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuizPreview extends StatelessWidget {
  const _QuizPreview({required this.index, required this.question});

  final int index;
  final QuizItem question;

  @override
  Widget build(BuildContext context) {
    final correct = question.correct.toSet();
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Question ${index + 1}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: MnemoColors.primary),
              ),
              const SizedBox(width: 8),
              Pill(label: question.typeLabel),
              const Spacer(),
              Pill(label: difficultyLabel(question.difficulty)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            question.question,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (var option = 0; option < question.options.length; option++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: correct.contains(option) ? MnemoColors.primarySoft : MnemoColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    correct.contains(option) ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 15,
                    color: correct.contains(option) ? MnemoColors.primary : MnemoColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      question.options[option],
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: correct.contains(option) ? MnemoColors.primaryDark : MnemoColors.text,
                        fontWeight: correct.contains(option) ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (question.explanation.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MnemoColors.sandSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                question.explanation,
                style: TextStyle(fontSize: 12, height: 1.5, color: MnemoColors.sandInk),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExercisePreview extends StatelessWidget {
  const _ExercisePreview({required this.index, required this.exercise});

  final int index;
  final ExerciseItem exercise;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Row(
            children: [
              Text(
                'Exercice ${index + 1}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: MnemoColors.primary),
              ),
              const Spacer(),
              Pill(label: difficultyLabel(exercise.difficulty)),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: MarkdownView(
              markdown: exercise.question,
              compact: true,
              baseStyle: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.45,
                color: MnemoColors.text,
              ),
            ),
          ),
          children: [
            if (exercise.figurePath != null) ...[
              FigureView(path: exercise.figurePath!, height: 170),
              const SizedBox(height: 10),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MnemoColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: MarkdownView(
                markdown: exercise.answer,
                compact: true,
                baseStyle: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: MnemoColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
