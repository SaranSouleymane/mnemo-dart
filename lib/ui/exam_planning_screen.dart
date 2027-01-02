import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import 'format.dart';
import 'source_detail_screen.dart';
import 'widgets/calendrier_mois.dart';
import 'widgets/common.dart';
import 'widgets/exam_session_card.dart';

/// Planning complet d'un examen : entête, calendrier des sessions et liste
/// chronologique des sessions. En mode [apercu], les boutons Modifier et
/// Valider encadrent la validation du formulaire ; sinon c'est la vue
/// « Voir les détails » depuis le calendrier.
///
/// Sur bureau, l'écran est scindé en deux : le calendrier à gauche, le détail
/// des sessions à droite. Cliquer un jour filtre le détail sur ce jour ; un
/// second clic (ou « Toutes les sessions ») revient à la liste complète.
class ExamPlanningScreen extends StatefulWidget {
  const ExamPlanningScreen({super.key, required this.exam, this.apercu = false});

  final Exam exam;
  final bool apercu;

  @override
  State<ExamPlanningScreen> createState() => _ExamPlanningScreenState();
}

class _ExamPlanningScreenState extends State<ExamPlanningScreen> {
  String? _jourSelectionne;

  Exam get exam => widget.exam;
  bool get apercu => widget.apercu;

  @override
  Widget build(BuildContext context) {
    final sessions = exam.sessionsActives
      ..sort((a, b) {
        final parDate = a.date.compareTo(b.date);
        if (parDate != 0) return parDate;
        final parHeure = (a.intervalleMinutes?.$1 ?? 24 * 60).compareTo(
          b.intervalleMinutes?.$1 ?? 24 * 60,
        );
        if (parHeure != 0) return parHeure;
        return a.numero.compareTo(b.numero);
      });
    final totalMinutes = sessions.fold<int>(
      0,
      (total, session) => total + session.dureeTotaleMinutes,
    );
    final debut = exam.debut;
    final fin = exam.date;
    final bureau = estBureau(context);

    final boutonModifier = OutlinedButton.icon(
      onPressed: () => Navigator.of(context).pop(false),
      icon: const Icon(Icons.edit_outlined, size: 18),
      label: const Text('Modifier'),
    );
    final boutonValider = FilledButton.icon(
      onPressed: () => Navigator.of(context).pop(true),
      icon: const Icon(Icons.check_rounded, size: 19),
      label: const Text('Valider'),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(apercu ? 'Aperçu du planning' : 'Planning de l\'examen'),
        actions: apercu && bureau
            ? [
                boutonModifier,
                const SizedBox(width: 8),
                boutonValider,
                const SizedBox(width: 12),
              ]
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: bureau
            ? _bureau(context, sessions, totalMinutes, debut, fin)
            : colonneBureau(
                context,
                ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  children: [
                    _entete(
                      context,
                      nbSessions: sessions.length,
                      totalMinutes: totalMinutes,
                      debut: debut,
                      fin: fin,
                    ),
                    const SizedBox(height: 14),
                    _legende(),
                    const SizedBox(height: 12),
                    ...moisDeLIntervalle(
                      debut: debut,
                      fin: fin.isAfter(debut) ? fin : debut,
                      marqueurs: _marqueurs(exam),
                      onJour: (iso) => _ouvrirJour(context, iso, sessions),
                    ),
                    const SizedBox(height: 22),
                    _enteteSessions(context, sessions, totalMinutes),
                    ..._corpsSessions(context, sessions, totalMinutes),
                  ],
                ),
              ),
      ),
      bottomNavigationBar: apercu && !bureau
          ? SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: Row(
                      children: [
                        Expanded(child: boutonModifier),
                        const SizedBox(width: 10),
                        Expanded(child: boutonValider),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _bureau(
    BuildContext context,
    List<SessionRevision> sessions,
    int totalMinutes,
    DateTime debut,
    DateTime fin,
  ) {
    final selection = _jourSelectionne;
    final jour = selection == null ? null : DateTime.tryParse(selection);
    final sessionsJour = selection == null
        ? sessions
        : sessions
            .where((session) =>
                session.date == selection && session.coursActifs.isNotEmpty)
            .toList();

    return colonneBureau(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _entete(
                    context,
                    nbSessions: sessions.length,
                    totalMinutes: totalMinutes,
                    debut: debut,
                    fin: fin,
                  ),
                  const SizedBox(height: 14),
                  _legende(),
                  const SizedBox(height: 12),
                  ...moisDeLIntervalle(
                    debut: debut,
                    fin: fin.isAfter(debut) ? fin : debut,
                    selection:
                        selection == null ? const <String>{} : {selection},
                    marqueurs: _marqueurs(exam),
                    onJour: (iso) => setState(() {
                      _jourSelectionne = _jourSelectionne == iso ? null : iso;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 4,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  if (selection == null)
                    _enteteSessions(context, sessions, totalMinutes)
                  else
                    _enteteJour(context, selection, jour),
                  ..._corpsSessions(
                    context,
                    sessionsJour,
                    totalMinutes,
                    jour: selection,
                    estJourExamen:
                        selection != null &&
                        jour != null &&
                        isSameDay(exam.date, jour),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _enteteSessions(
    BuildContext context,
    List<SessionRevision> sessions,
    int totalMinutes,
  ) {
    return SectionHeader(
      title: 'Sessions du planning',
      subtitle: sessions.isEmpty
          ? 'Aucune session générée'
          : '${sessions.length} session${sessions.length > 1 ? 's' : ''} · '
                '$totalMinutes min au total',
    );
  }

  Widget _enteteJour(BuildContext context, String iso, DateTime? jour) {
    final estJourExamen = jour != null && isSameDay(exam.date, jour);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  jour == null ? iso : capitalize(fullDate(jour)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  estJourExamen
                      ? 'Jour de l\'examen · ${exam.title}'
                      : exam.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: () => setState(() => _jourSelectionne = null),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Toutes les sessions'),
          ),
        ],
      ),
    );
  }

  List<Widget> _corpsSessions(
    BuildContext context,
    List<SessionRevision> sessions,
    int totalMinutes, {
    String? jour,
    bool estJourExamen = false,
  }) {
    if (sessions.isEmpty) {
      final message = jour == null
          ? 'Aucune session n\'a pu être placée dans l\'intervalle choisi. '
                'Modifie le planning pour libérer des jours ou du temps.'
          : estJourExamen
              ? 'C\'est le jour de l\'examen : aucune session de révision prévue.'
              : 'Aucune session prévue ce jour-là.';
      return [
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
          ),
        ),
      ];
    }
    return _listeSessions(context, sessions, entetesJour: jour == null);
  }

  Widget _entete(
    BuildContext context, {
    required int nbSessions,
    required int totalMinutes,
    required DateTime debut,
    required DateTime fin,
  }) {
    final periode = isSameDay(debut, fin)
        ? 'Examen le ${shortDate(fin)}'
        : 'Du ${shortDate(debut)} au ${shortDate(fin)} · examen le ${shortDate(fin)}';
    final bureau = estBureau(context);
    return Container(
      padding: EdgeInsets.all(bureau ? 14 : 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(bureau ? 8 : 22),
        color: bureau ? MnemoColors.brandStart : null,
        gradient: bureau
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [MnemoColors.brandStart, MnemoColors.brandEnd],
              ),
      ),
      child: Row(
        children: [
          Container(
            width: bureau ? 36 : 46,
            height: bureau ? 36 : 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(bureau ? 6 : 14),
            ),
            child: Icon(
              apercu ? Icons.preview_rounded : Icons.event_note_rounded,
              color: Colors.white,
              size: bureau ? 18 : 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$nbSessions session${nbSessions > 1 ? 's' : ''} · '
                  '$totalMinutes min au total',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  periode,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legende() {
    Widget item(IconData icone, Color couleur, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 14, color: couleur),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: MnemoColors.textMuted),
        ),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        item(Icons.menu_book_rounded, MnemoColors.sandIcon, 'Session à faire'),
        item(Icons.check_circle_rounded, MnemoColors.success, 'Terminée'),
        item(Icons.menu_book_rounded, MnemoColors.danger, 'À rattraper'),
        item(Icons.flag_rounded, MnemoColors.sandIcon, 'Examen'),
      ],
    );
  }

  Map<String, MarqueurJour> _marqueurs(Exam exam) {
    final aujourdHui = dateOnly(DateTime.now());
    final parJour = <String, List<SessionRevision>>{};
    for (final session in exam.sessions) {
      if (sessionsAnnulees.contains(session.statut)) continue;
      if (session.coursActifs.isEmpty) continue;
      parJour.putIfAbsent(session.date, () => []).add(session);
    }
    final marqueurs = <String, MarqueurJour>{};
    for (final entree in parJour.entries) {
      final date = DateTime.tryParse(entree.key);
      final sessions = entree.value;
      final enRetard =
          date != null &&
          dateOnly(date).isBefore(aujourdHui) &&
          sessions.any((session) => !session.estTerminee);
      final toutesFaites = sessions.every((session) => session.estTerminee);
      if (enRetard) {
        marqueurs[entree.key] = MarqueurJour(
          icone: Icons.menu_book_rounded,
          couleur: MnemoColors.danger,
          fond: MnemoColors.dangerSoft,
        );
      } else if (toutesFaites) {
        marqueurs[entree.key] = MarqueurJour(
          icone: Icons.check_circle_rounded,
          couleur: MnemoColors.success,
          fond: MnemoColors.primarySoft,
        );
      } else {
        marqueurs[entree.key] = MarqueurJour(
          icone: Icons.menu_book_rounded,
          couleur: MnemoColors.sandIcon,
          fond: MnemoColors.sandSoft,
        );
      }
    }
    marqueurs[dayKey(exam.date)] = MarqueurJour(
      icone: Icons.flag_rounded,
      couleur: MnemoColors.sandIcon,
      fond: MnemoColors.sandSoft,
    );
    return marqueurs;
  }

  List<Widget> _listeSessions(
    BuildContext context,
    List<SessionRevision> sessions, {
    bool entetesJour = true,
  }) {
    final widgets = <Widget>[];
    String? jourCourant;
    for (final session in sessions) {
      if (entetesJour && session.date != jourCourant) {
        jourCourant = session.date;
        final date = DateTime.tryParse(session.date);
        if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 16));
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              date == null ? session.date : capitalize(fullDate(date)),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: MnemoColors.text,
              ),
            ),
          ),
        );
      }
      widgets.add(
        ExamSessionCard(
          exam: exam,
          session: session,
          showExam: false,
          onOpenCourse: apercu ? null : (sourceId) => _ouvrirCours(context, sourceId),
        ),
      );
      widgets.add(const SizedBox(height: 10));
    }
    return widgets;
  }

  void _ouvrirCours(BuildContext context, String sourceId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SourceDetailScreen(sourceId: sourceId),
      ),
    );
  }

  Future<void> _ouvrirJour(
    BuildContext context,
    String iso,
    List<SessionRevision> toutes,
  ) async {
    final jour = DateTime.tryParse(iso);
    final sessions = toutes
        .where((session) => session.date == iso && session.coursActifs.isNotEmpty)
        .toList();
    final estJourExamen = isSameDay(exam.date, jour ?? exam.date);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: MnemoColors.surface,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
          ),
          child: _contenuJour(
            sheetContext,
            context,
            jour: jour,
            iso: iso,
            sessions: sessions,
            estJourExamen: estJourExamen,
          ),
        ),
      ),
    );
  }

  Widget _contenuJour(
    BuildContext ctx,
    BuildContext hostContext, {
    required DateTime? jour,
    required String iso,
    required List<SessionRevision> sessions,
    required bool estJourExamen,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      jour == null ? iso : capitalize(fullDate(jour)),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      estJourExamen
                          ? 'Jour de l\'examen · ${exam.title}'
                          : exam.title,
                      style: Theme.of(
                        ctx,
                      ).textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (sessions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                estJourExamen
                    ? 'C\'est le jour de l\'examen : aucune session de révision prévue.'
                    : 'Aucune session prévue ce jour-là.',
                style: Theme.of(
                  ctx,
                ).textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final session in sessions) ...[
                      ExamSessionCard(
                        exam: exam,
                        session: session,
                        showExam: false,
                        onOpenCourse: apercu
                            ? null
                            : (sourceId) {
                                Navigator.of(ctx).pop();
                                _ouvrirCours(hostContext, sourceId);
                              },
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
