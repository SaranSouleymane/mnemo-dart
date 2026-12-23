import 'dart:math' as math;

import '../models/study_set.dart';

enum ReviewGrade { again, hard, good, easy }

extension ReviewGradeLabel on ReviewGrade {
  String get label => switch (this) {
        ReviewGrade.again => 'À revoir',
        ReviewGrade.hard => 'Difficile',
        ReviewGrade.good => 'Bien',
        ReviewGrade.easy => 'Facile',
      };
}

/// SM-2 simplifié, proche du comportement d'Anki.
///
/// - « À revoir » remet la carte dans la file 10 minutes plus tard ;
/// - les trois autres notes augmentent l'intervalle ;
/// - la facilité (ease) reste bornée entre 1,3 et 2,8 pour éviter les dérives.
class SrsScheduler {
  static const double _minEase = 1.3;
  static const double _maxEase = 2.8;
  static const int _maxInterval = 365;

  static FlashcardItem apply(FlashcardItem card, ReviewGrade grade, {DateTime? now}) {
    final moment = now ?? DateTime.now();
    var ease = card.ease;
    var interval = card.intervalDays;
    var reps = card.reps;
    var lapses = card.lapses;

    switch (grade) {
      case ReviewGrade.again:
        ease = math.max(_minEase, ease - 0.2);
        interval = 0;
        reps = 0;
        lapses += 1;
        return card.copyWith(
          ease: ease,
          intervalDays: interval,
          reps: reps,
          lapses: lapses,
          due: moment.add(const Duration(minutes: 10)),
          lastReviewed: moment,
        );
      case ReviewGrade.hard:
        ease = math.max(_minEase, ease - 0.15);
        interval = reps == 0 ? 1 : math.max(1, (interval * 1.2).round());
        reps += 1;
        break;
      case ReviewGrade.good:
        if (reps == 0) {
          interval = 1;
        } else if (reps == 1) {
          interval = 6;
        } else {
          interval = (interval * ease).round();
        }
        reps += 1;
        break;
      case ReviewGrade.easy:
        ease = math.min(_maxEase, ease + 0.15);
        if (reps == 0) {
          interval = 4;
        } else if (reps == 1) {
          interval = 8;
        } else {
          interval = (interval * ease * 1.3).round();
        }
        reps += 1;
        break;
    }

    interval = interval.clamp(1, _maxInterval);
    return card.copyWith(
      ease: ease,
      intervalDays: interval,
      reps: reps,
      lapses: lapses,
      due: moment.add(Duration(days: interval)),
      lastReviewed: moment,
    );
  }

  /// Texte affiché sous les boutons avant la réponse.
  static String preview(FlashcardItem card, ReviewGrade grade) {
    switch (grade) {
      case ReviewGrade.again:
        return '10 min';
      case ReviewGrade.hard:
        final days = card.reps == 0 ? 1 : math.max(1, (card.intervalDays * 1.2).round());
        return '$days j';
      case ReviewGrade.good:
        final days = card.reps == 0
            ? 1
            : card.reps == 1
                ? 6
                : (card.intervalDays * card.ease).round();
        return '$days j';
      case ReviewGrade.easy:
        final days = card.reps == 0
            ? 4
            : card.reps == 1
                ? 8
                : (card.intervalDays * card.ease * 1.3).round();
        return '$days j';
    }
  }
}
