import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/common.dart';
import '../../models/planning.dart';
import '../../models/source.dart';
import '../../state/app_state.dart';
import 'common.dart';

/// Carte d'une session de révision d'examen : horaire, statut, avancement
/// et détail des cours, avec accès direct au lecteur du cours.
class ExamSessionCard extends StatelessWidget {
  const ExamSessionCard({
    super.key,
    required this.exam,
    required this.session,
    this.onOpenCourse,
    this.showExam = true,
  });

  final Exam exam;
  final SessionRevision session;
  final ValueChanged<String>? onOpenCourse;
  final bool showExam;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final actifs = session.coursActifs;
    final fractions = <String, double>{
      for (final cours in actifs)
        cours.courseId: app.readingFor(cours.courseId)?.fraction ?? 0,
    };
    final (lu, besoin) = session.progression(fractions);
    final aujourdHui = dayKey(DateTime.now());
    final estPasse = session.date.compareTo(aujourdHui) < 0;
    final estAujourdHui = session.date == aujourdHui;
    final terminee = session.estTerminee;
    final enRetard = !terminee && estPasse;
    // Une session à venir n'est jamais « en cours », même si certains de ses
    // cours ont déjà été lus auparavant.
    final commencee =
        !terminee &&
        estAujourdHui &&
        (lu > 0 || session.statut == 'partielle');
    final (luAffiche, _) = session.progression(
      estPasse || estAujourdHui ? fractions : const {},
    );
    final progress = besoin == 0
        ? 0.0
        : (luAffiche / besoin).clamp(0.0, 1.0).toDouble();

    final Color accent;
    final Color fond;
    final String statut;
    if (terminee) {
      accent = MnemoColors.success;
      fond = MnemoColors.primarySoft;
      statut = 'Terminée';
    } else if (enRetard) {
      accent = MnemoColors.danger;
      fond = MnemoColors.dangerSoft;
      statut = 'À rattraper';
    } else if (commencee) {
      accent = MnemoColors.sandIcon;
      fond = MnemoColors.sandSoft;
      statut = 'En cours';
    } else {
      accent = MnemoColors.primary;
      fond = MnemoColors.primarySoft;
      statut = 'À faire';
    }

    final sousTitre = [
      session.intervalle,
      '${session.dureeTotaleMinutes} min',
      if (showExam) exam.title,
    ].join(' · ');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: fond,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  session.estRevisionGenerale
                      ? Icons.autorenew_rounded
                      : Icons.menu_book_rounded,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.nom,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sousTitre,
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
              Pill(label: statut, background: fond, foreground: accent),
            ],
          ),
          if (actifs.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                color: accent,
                backgroundColor: MnemoColors.border,
              ),
            ),
            const SizedBox(height: 6),
            for (final cours in actifs)
              _CourseLine(
                cours: cours,
                source: app.sourceById(cours.courseId),
                fraction: fractions[cours.courseId] ?? 0,
                onTap: onOpenCourse == null
                    ? null
                    : () => onOpenCourse!(cours.courseId),
              ),
          ],
        ],
      ),
    );
  }
}

class _CourseLine extends StatelessWidget {
  const _CourseLine({
    required this.cours,
    required this.source,
    required this.fraction,
    this.onTap,
  });

  final SessionCours cours;
  final SourceDoc? source;
  final double fraction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titre = source?.title ?? 'Cours supprimé';
    final pourcent = (fraction * 100).round().clamp(0, 99);
    final details = [
      '${cours.heureDebut} – ${cours.heureFin}',
      '${cours.dureeMinutes} min',
      if (!cours.estLu && pourcent > 0) 'lu à $pourcent %',
    ].join(' · ');
    return InkWell(
      onTap: source == null ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(
              cours.estLu
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 17,
              color: cours.estLu ? MnemoColors.success : MnemoColors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: source == null ? MnemoColors.textMuted : MnemoColors.text,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    details,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            if (source != null && onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: MnemoColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}
