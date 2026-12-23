import 'package:flutter/material.dart';

import '../models/study_set.dart';

const List<String> _months = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

const List<String> _monthsLong = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

const List<String> weekdaysShort = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

String capitalize(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

const List<String> _weekdaysLong = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

String fullDate(DateTime date) =>
    '${_weekdaysLong[date.weekday - 1]} ${date.day} ${_monthsLong[date.month - 1]}';

String shortDate(DateTime date) => '${date.day} ${_months[date.month - 1]}';

String longDate(DateTime date) => '${date.day} ${_monthsLong[date.month - 1]} ${date.year}';

String monthTitle(DateTime date) => '${_monthsLong[date.month - 1]} ${date.year}';

String relativeDay(DateTime date, {DateTime? now}) {
  final today = DateTime.now();
  final reference = now ?? today;
  final start = DateTime(reference.year, reference.month, reference.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = target.difference(start).inDays;
  return switch (diff) {
    0 => 'Aujourd\'hui',
    1 => 'Demain',
    -1 => 'Hier',
    _ => shortDate(date),
  };
}

String greeting(DateTime now) {
  if (now.hour < 6) return 'Bonne nuit';
  if (now.hour < 12) return 'Bonjour';
  if (now.hour < 18) return 'Bon après-midi';
  return 'Bonsoir';
}

String kindLabel(StudyKind kind) => switch (kind) {
      StudyKind.summary => 'Résumé',
      StudyKind.fiche => 'Fiche',
      StudyKind.flashcards => 'Flashcards',
      StudyKind.quiz => 'QCM',
      StudyKind.exercises => 'Exercices',
    };

String kindDescription(StudyKind kind) => switch (kind) {
      StudyKind.summary => 'Un cours clair et structuré',
      StudyKind.fiche => 'L\'essentiel en points clés',
      StudyKind.flashcards => 'Mémorisation active',
      StudyKind.quiz => 'Se tester avec correction',
      StudyKind.exercises => 'Cas concrets à résoudre',
    };

IconData kindIcon(StudyKind kind) => switch (kind) {
      StudyKind.summary => Icons.notes_rounded,
      StudyKind.fiche => Icons.article_outlined,
      StudyKind.flashcards => Icons.style_rounded,
      StudyKind.quiz => Icons.quiz_rounded,
      StudyKind.exercises => Icons.edit_note_rounded,
    };

String difficultyLabel(String value) => switch (value) {
      'facile' => 'Facile',
      'difficile' => 'Difficile',
      _ => 'Moyen',
    };

String plural(int count, String singular, [String? plural]) =>
    count > 1 ? (plural ?? '${singular}s') : singular;

String charsLabel(int count) {
  if (count >= 1000) {
    final thousands = count / 1000;
    return '${thousands.toStringAsFixed(thousands >= 10 ? 0 : 1).replaceAll('.', ',')} k caractères';
  }
  return '$count caractères';
}
