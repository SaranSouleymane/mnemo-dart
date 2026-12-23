import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/srs.dart';

FlashcardItem card({int reps = 0, double ease = 2.5, int interval = 0}) => FlashcardItem(
      id: 'c1',
      front: 'Question',
      back: 'Réponse',
      due: DateTime(2026, 1, 1),
      reps: reps,
      ease: ease,
      intervalDays: interval,
    );

void main() {
  final now = DateTime(2026, 1, 1, 10);

  test('« À revoir » replanifie la carte dix minutes plus tard', () {
    final result = SrsScheduler.apply(card(reps: 3, interval: 20), ReviewGrade.again, now: now);
    expect(result.intervalDays, 0);
    expect(result.reps, 0);
    expect(result.lapses, 1);
    expect(result.due, now.add(const Duration(minutes: 10)));
    expect(result.ease, lessThan(2.5));
  });

  test('« Bien » suit les intervalles 1 jour puis 6 jours', () {
    final first = SrsScheduler.apply(card(), ReviewGrade.good, now: now);
    expect(first.intervalDays, 1);
    expect(first.due, now.add(const Duration(days: 1)));

    final second = SrsScheduler.apply(first, ReviewGrade.good, now: now);
    expect(second.intervalDays, 6);
    expect(second.reps, 2);
  });

  test('« Facile » démarre à 4 jours et augmente la facilité', () {
    final result = SrsScheduler.apply(card(), ReviewGrade.easy, now: now);
    expect(result.intervalDays, 4);
    expect(result.ease, greaterThan(2.5));
  });

  test('la facilité reste bornée', () {
    final result = SrsScheduler.apply(card(ease: 1.3), ReviewGrade.again, now: now);
    expect(result.ease, 1.3);
  });

  test('l\'intervalle ne dépasse pas un an', () {
    final result = SrsScheduler.apply(card(reps: 8, interval: 300, ease: 2.8), ReviewGrade.easy, now: now);
    expect(result.intervalDays, 365);
  });

  test('un aperçu d\'intervalle est fourni pour chaque note', () {
    for (final grade in ReviewGrade.values) {
      expect(SrsScheduler.preview(card(), grade), isNotEmpty);
    }
  });
}
