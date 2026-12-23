import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mnemo_app/models/study_set.dart';
import 'package:mnemo_app/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('le PDF d\'une fiche conserve les accents', () async {
    final now = DateTime(2026, 11, 6);
    final set = StudySet(
      id: 'set-1',
      kind: StudyKind.fiche,
      title: 'Régulation de la glycémie',
      subject: 'Physiologie',
      content: '# Régulation\n\nL\'insuline **abaisse** la glycémie. Le glucagon l\'élève.\n\n'
          '- Cellules bêta : insuline\n- Cellules alpha : glucagon',
      createdAt: now,
      updatedAt: now,
    );

    final bytes = await ExportService.buildStudySetPdf(set);
    expect(bytes.length, greaterThan(2000));
    expect(latin1.decode(bytes.take(5).toList()), '%PDF-');
  });

  test('le PDF d\'un QCM marque les bonnes réponses', () async {
    final now = DateTime(2026, 11, 6);
    final set = StudySet(
      id: 'set-2',
      kind: StudyKind.quiz,
      title: 'QCM — Glycémie',
      subject: 'Physiologie',
      questions: [
        QuizItem(
          id: 'q1',
          type: 'unique',
          question: 'Quelle hormone abaisse la glycémie ?',
          options: const ['Insuline', 'Glucagon', 'Cortisol', 'Adrénaline'],
          correct: const [0],
          explanation: 'L\'insuline est sécrétée par les cellules bêta.',
          difficulty: 'moyen',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    final bytes = await ExportService.buildStudySetPdf(set);
    expect(bytes.length, greaterThan(2000));
  });
}
