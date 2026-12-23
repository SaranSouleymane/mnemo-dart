import '../models/study_set.dart';

class CardRef {
  const CardRef(this.set, this.card);
  final StudySet set;
  final FlashcardItem card;
}
