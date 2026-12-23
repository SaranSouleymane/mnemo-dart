import 'package:uuid/uuid.dart';

import '../core/api_client.dart';
import '../models/common.dart';
import '../models/source.dart';
import '../models/study_set.dart';

/// Transforme la réponse JSON du serveur en objet local prêt à être enregistré.
class GenerationParser {
  static const Uuid _uuid = Uuid();

  static StudySet parse({
    required GenerateResult result,
    required String subject,
    required String difficulty,
    String? sourceId,
    String? fallbackTitle,
    Map<int, FigureRef> figures = const {},
  }) {
    final data = result.data;
    final now = DateTime.now();
    final rawTitle = (data['title'] ?? '').toString().trim();
    final baseTitle = rawTitle.isNotEmpty ? rawTitle : (fallbackTitle ?? 'Nouveau support');
    final title = switch (result.kind) {
      StudyKind.summary => rawTitle.isNotEmpty ? rawTitle : 'Résumé — $baseTitle',
      StudyKind.fiche => rawTitle.isNotEmpty ? rawTitle : 'Fiche — $baseTitle',
      StudyKind.flashcards => rawTitle.isNotEmpty ? rawTitle : 'Flashcards — $baseTitle',
      StudyKind.quiz => rawTitle.isNotEmpty ? rawTitle : 'QCM — $baseTitle',
      StudyKind.exercises => rawTitle.isNotEmpty ? rawTitle : 'Exercices — $baseTitle',
    };

    var content = data['content_markdown']?.toString();
    final keyPoints = asStringList(data['key_points']);
    final figuresSynthese = <FigureRef>[];
    final cards = <FlashcardItem>[];
    final questions = <QuizItem>[];
    final exercises = <ExerciseItem>[];

    switch (result.kind) {
      case StudyKind.summary:
        content ??= '';
        figuresSynthese.addAll(_pagesFigures(data['figures'], figures));
        break;
      case StudyKind.fiche:
        content = _ficheToMarkdown(data, title);
        figuresSynthese.addAll(_pagesFigures(data['figures'], figures));
        break;
      case StudyKind.flashcards:
        for (final item in asMapList(data['cards'])) {
          final front = (item['front'] ?? '').toString().trim();
          final back = (item['back'] ?? '').toString().trim();
          if (front.isEmpty || back.isEmpty) continue;
          cards.add(FlashcardItem(
            id: _uuid.v4(),
            front: front,
            back: back,
            hint: item['hint']?.toString(),
            figurePath: figures[asInt(item['figure'], -1)]?.path,
            due: now,
          ));
        }
        break;
      case StudyKind.quiz:
        // Un QCM ne reçoit jamais de schéma : la capture peut contenir la réponse.
        for (final item in asMapList(data['questions'])) {
          final question = (item['question'] ?? '').toString().trim();
          final options = asStringList(item['options']);
          final correct = asIntList(item['correct']).where((index) => index < options.length).toList();
          if (question.isEmpty || options.length < 2 || correct.isEmpty) continue;
          final type = (item['type'] ?? 'unique').toString();
          questions.add(QuizItem(
            id: _uuid.v4(),
            type: ['unique', 'multiple', 'vrai_faux'].contains(type) ? type : 'unique',
            question: question,
            options: options,
            correct: correct,
            explanation: (item['explanation'] ?? '').toString(),
            difficulty: (item['difficulty'] ?? difficulty).toString(),
          ));
        }
        break;
      case StudyKind.exercises:
        for (final item in asMapList(data['exercises'])) {
          final question = (item['question'] ?? '').toString().trim();
          final answer = (item['answer'] ?? '').toString().trim();
          if (question.isEmpty || answer.isEmpty) continue;
          exercises.add(ExerciseItem(
            id: _uuid.v4(),
            question: question,
            answer: answer,
            difficulty: (item['difficulty'] ?? difficulty).toString(),
            figurePath: figures[asInt(item['figure'], -1)]?.path,
          ));
        }
        break;
    }

    return StudySet(
      id: _uuid.v4(),
      kind: result.kind,
      title: title,
      subject: subject,
      sourceId: sourceId,
      content: content,
      keyPoints: keyPoints,
      figures: figuresSynthese,
      cards: cards,
      questions: questions,
      exercises: exercises,
      difficulty: difficulty,
      demo: result.provider == 'mock',
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Pages citées par l'IA pour un résumé ou une fiche, dans l'ordre, sans
  /// doublon et uniquement si le schéma existe localement.
  static List<FigureRef> _pagesFigures(Object? raw, Map<int, FigureRef> references) {
    final resultat = <FigureRef>[];
    for (final page in asIntList(raw)) {
      final figure = references[page];
      if (figure != null && resultat.every((f) => f.page != page)) {
        resultat.add(figure);
      }
    }
    return resultat;
  }

  static String _ficheToMarkdown(Map<String, Object?> data, String title) {
    final buffer = StringBuffer('# $title\n\n');
    for (final section in asMapList(data['sections'])) {
      final heading = (section['heading'] ?? '').toString().trim();
      if (heading.isEmpty) continue;
      buffer.writeln('## $heading\n');
      for (final bullet in asStringList(section['bullets'])) {
        buffer.writeln('- $bullet');
      }
      buffer.writeln();
    }
    final mnemonics = asStringList(data['mnemonics']);
    if (mnemonics.isNotEmpty) {
      buffer.writeln('## Moyens mnémotechniques\n');
      for (final mnemonic in mnemonics) {
        buffer.writeln('- $mnemonic');
      }
    }
    return buffer.toString().trim();
  }
}
