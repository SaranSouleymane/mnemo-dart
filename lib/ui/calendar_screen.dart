import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../state/app_state.dart';
import 'exam_form_screen.dart';
import 'exam_planning_screen.dart';
import 'format.dart';
import 'set_screen.dart';
import 'settings_screen.dart';
import 'source_detail_screen.dart';
import 'widgets/common.dart';
import 'widgets/exam_session_card.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.onOpenLibrary});

  final VoidCallback onOpenLibrary;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _selected = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dayTasks = app
        .tasksForDay(_selected)
        .where((task) => task.kind != 'exam')
        .toList();
    final daySessions = app.sessionsDuJour(_selected);
    final dayExams = app.exams.where((exam) => isSameDay(exam.date, _selected)).toList();
    final upcoming = app.exams.where((exam) => !dateOnly(exam.date).isBefore(dateOnly(DateTime.now()))).toList();
    final upcomingTasks = app.tasks.where((task) => !task.done && !task.date.isBefore(dateOnly(DateTime.now()))).length;

    final bureau = estBureau(context);
    final contenu = SafeArea(
      bottom: false,
      child: ListView(
        padding: bureau
            ? const EdgeInsets.fromLTRB(24, 16, 24, 40)
            : const EdgeInsets.fromLTRB(20, 12, 20, 104),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calendrier',
                      style: bureau
                          ? Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 28)
                          : Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Ton programme de révision',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
                    ),
                  ],
                ),
              ),
              if (bureau)
                FilledButton.icon(
                  onPressed: () => _addExam(app),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Examen'),
                ),
            ],
          ),
          SizedBox(height: bureau ? 12 : 20),
          AppCard(
            padding: EdgeInsets.fromLTRB(12, bureau ? 8 : 12, 12, bureau ? 10 : 14),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month - 1);
                      }),
                      icon: const Icon(Icons.chevron_left_rounded),
                      tooltip: 'Mois précédent',
                    ),
                    Expanded(
                      child: Text(
                        capitalize(monthTitle(_month)),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1);
                      }),
                      icon: const Icon(Icons.chevron_right_rounded),
                      tooltip: 'Mois suivant',
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final label in weekdaysShort)
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                ..._buildWeeks(app),
              ],
            ),
          ),
          SizedBox(height: bureau ? 12 : 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  capitalize(fullDate(_selected)),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (!isSameDay(_selected, DateTime.now()))
                TextButton(
                  onPressed: () => setState(() => _selected = dateOnly(DateTime.now())),
                  child: const Text('Aujourd\'hui'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (dayTasks.isEmpty && dayExams.isEmpty && daySessions.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Text(
                'Rien de prévu ce jour-là.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else ...[
            for (final exam in dayExams) ...[
              _ExamDayCard(exam: exam),
              const SizedBox(height: 10),
            ],
            for (final item in daySessions) ...[
              ExamSessionCard(
                exam: item.exam,
                session: item.session,
                onOpenCourse: _openSource,
              ),
              const SizedBox(height: 10),
            ],
            for (final task in dayTasks) ...[
              _TaskCard(
                task: task,
                onToggle: () => app.toggleTask(task.id),
                onOpen: task.sourceId != null
                    ? () => _openSource(task.sourceId!)
                    : task.setId == null
                        ? null
                        : () {
                            final matches = app.sets.where((set) => set.id == task.setId);
                            if (matches.isEmpty) return;
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => SetScreen(setId: matches.first.id)),
                            );
                          },
              ),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Examens à venir',
            subtitle: upcoming.isEmpty ? 'Aucun examen programmé' : '${upcoming.length} échéance${upcoming.length > 1 ? 's' : ''}',
          ),
          if (upcoming.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Icon(Icons.event_available_outlined, size: 20, color: MnemoColors.sand),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Ajoute une date d\'examen : Memora Prime répartira des sessions de préparation '
                      'dans ton planning.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final exam in upcoming) ...[
              _ExamCard(
                exam: exam,
                orphan: exam.planifie
                    ? exam.courseIds.isEmpty
                    : !app.courseSubjects.contains(exam.subject),
                onDetails: () => _openDetails(exam),
                onEdit: () => _editExam(exam),
                onDelete: () => _deleteExam(app, exam),
              ),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 24),
          const SectionHeader(title: 'Planning', subtitle: 'Généré localement, sans IA'),
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${app.settings.planDays} jours · ${app.settings.dailyMinutes} min par jour',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '$upcomingTasks tâche${upcomingTasks > 1 ? 's' : ''} à venir, '
                  'recalculée${upcomingTasks > 1 ? 's' : ''} à chaque nouvelle carte ou examen.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsScreen()),
                      ),
                      style: bureau
                          ? OutlinedButton.styleFrom(minimumSize: const Size(0, 42))
                          : null,
                      child: const Text('Ajuster'),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () async {
                        await app.regeneratePlan();
                        if (context.mounted) showToast(context, 'Planning recalculé.');
                      },
                      child: const Text('Régénérer'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (bureau) return contenu;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: contenu,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addExam(app),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Examen'),
      ),
    );
  }

  List<Widget> _buildWeeks(AppState app) {
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = DateTime(_month.year, _month.month, 1).weekday - 1;
    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const Expanded(child: SizedBox(height: 46)));
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(_month.year, _month.month, day);
      final hasTasks = app.tasks.any(
        (task) => task.kind != 'exam' && isSameDay(task.date, date),
      );
      final hasExam = app.exams.any((exam) => isSameDay(exam.date, date));
      final sessions = app.sessionsDuJour(date);
      final sessionColor = sessions.isEmpty ? null : MnemoColors.sand;
      cells.add(Expanded(child: _DayCell(
        day: day,
        date: date,
        selected: isSameDay(date, _selected),
        today: isSameDay(date, DateTime.now()),
        hasTasks: hasTasks,
        hasExam: hasExam,
        sessionColor: sessionColor,
        onTap: () => setState(() => _selected = date),
      )));
    }
    while (cells.length % 7 != 0) {
      cells.add(const Expanded(child: SizedBox(height: 46)));
    }
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      rows.add(Row(children: cells.sublist(i, i + 7)));
    }
    return rows;
  }

  Future<void> _addExam(AppState app) async {
    if (app.sources.isEmpty) {
      final goToLibrary = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Aucun cours à réviser'),
          content: const Text(
            'Un examen se prépare à partir de tes cours : Memora Prime répartit les '
            'sessions de révision sur le document. Ajoute d\'abord un cours, '
            'puis reviens créer le planning.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Plus tard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Ajouter un cours'),
            ),
          ],
        ),
      );
      if (goToLibrary == true) widget.onOpenLibrary();
      return;
    }
    final exam = await Navigator.of(context).push<Exam>(
      MaterialPageRoute(builder: (_) => const ExamFormScreen()),
    );
    if (exam == null || !mounted) return;
    setState(() {
      _selected = dateOnly(exam.date);
      _month = DateTime(exam.date.year, exam.date.month);
    });
  }

  Future<void> _editExam(Exam exam) async {
    final updated = await Navigator.of(context).push<Exam>(
      MaterialPageRoute(builder: (_) => ExamFormScreen(exam: exam)),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _selected = dateOnly(updated.date);
      _month = DateTime(updated.date.year, updated.date.month);
    });
  }

  void _openDetails(Exam exam) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ExamPlanningScreen(exam: exam)),
    );
  }

  void _openSource(String sourceId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SourceDetailScreen(sourceId: sourceId)),
    );
  }

  Future<void> _deleteExam(AppState app, Exam exam) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cet examen ?'),
        content: Text('Les sessions de préparation liées à « ${exam.title} » seront retirées du planning.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: MnemoColors.danger),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed == true) await app.deleteExam(exam.id);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.date,
    required this.selected,
    required this.today,
    required this.hasTasks,
    required this.hasExam,
    required this.sessionColor,
    required this.onTap,
  });

  final int day;
  final DateTime date;
  final bool selected;
  final bool today;
  final bool hasTasks;
  final bool hasExam;
  final Color? sessionColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = selected ? MnemoColors.onPrimary : MnemoColors.text;
    final bureau = estBureau(context);
    final radius = BorderRadius.circular(bureau ? 6 : 12);
    return InkWell(
      onTap: onTap,
      borderRadius: radius,
      child: Container(
        height: bureau ? 36 : 46,
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: selected ? MnemoColors.primary : Colors.transparent,
          borderRadius: radius,
          border: today && !selected ? Border.all(color: MnemoColors.primary, width: 1.2) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected || today ? FontWeight.w700 : FontWeight.w500,
                color: textColor,
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 5,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (hasTasks)
                    _point(
                      selected ? MnemoColors.onPrimary : MnemoColors.primary,
                    ),
                  if (hasTasks && sessionColor != null)
                    const SizedBox(width: 2),
                  if (sessionColor != null)
                    _point(selected ? MnemoColors.onPrimary : sessionColor!),
                  if ((hasTasks || sessionColor != null) && hasExam)
                    const SizedBox(width: 2),
                  if (hasExam) _point(MnemoColors.sand),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _point(Color color) => Container(
        width: 4,
        height: 4,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.onToggle, this.onOpen});

  final PlanTask task;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    final bureau = estBureau(context);
    return AppCard(
      onTap: onOpen,
      padding: EdgeInsets.fromLTRB(bureau ? 12 : 4, bureau ? 8 : 4, bureau ? 12 : 10, bureau ? 8 : 4),
      child: Row(
        children: [
          if (bureau)
            IconButton(
              onPressed: onToggle,
              icon: Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 22,
                color: done ? MnemoColors.success : MnemoColors.textMuted,
              ),
            )
          else
            Checkbox(
              value: done,
              onChanged: (_) => onToggle(),
              shape: const CircleBorder(),
              semanticLabel: task.title,
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: done ? MnemoColors.textMuted : MnemoColors.text,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${task.subject}${task.minutes > 0 ? ' · ${task.minutes} min' : ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (onOpen != null)
            Icon(Icons.chevron_right_rounded, size: 19, color: MnemoColors.textMuted),
        ],
      ),
    );
  }
}

class _ExamDayCard extends StatelessWidget {
  const _ExamDayCard({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: MnemoColors.sandSoft,
      borderColor: estBureau(context)
          ? MnemoColors.sand.withValues(alpha: 0.5)
          : null,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(Icons.flag_outlined, color: MnemoColors.sandIcon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Examen · ${exam.title}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(exam.subject, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.orphan,
    required this.onDetails,
    required this.onEdit,
    required this.onDelete,
  });

  final Exam exam;
  final bool orphan;
  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final days = daysBetween(DateTime.now(), exam.date);
    final label = switch (days) {
      0 => 'Aujourd\'hui',
      1 => 'Demain',
      _ => 'Dans $days jours',
    };
    final sessions = exam.sessions
        .where((session) => !sessionsAnnulees.contains(session.statut))
        .toList();
    final faites = sessions.where((session) => session.estTerminee).length;
    final String? planning;
    if (!exam.planifie) {
      planning = null;
    } else if (sessions.isEmpty) {
      planning = 'Aucune session générée · ${exam.dailyMinutes} min par jour';
    } else {
      planning =
          '$faites/${sessions.length} session${sessions.length > 1 ? 's' : ''} '
          'terminée${sessions.length > 1 ? 's' : ''} · ${exam.dailyMinutes} min par jour';
    }
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: MnemoColors.sandSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.event_outlined, color: MnemoColors.sandIcon, size: 20),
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
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${exam.subject} · ${shortDate(exam.date)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
                if (planning != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    planning,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ],
                if (orphan) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Plus aucun cours rattaché : modifie ou supprime cet examen.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: MnemoColors.danger,
                        ),
                  ),
                ],
              ],
            ),
          ),
          Pill(
            label: label,
            background: MnemoColors.sandSoft,
            foreground: MnemoColors.sandIcon,
          ),
          if (estBureau(context))
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, size: 20, color: MnemoColors.textMuted),
              onSelected: (value) {
                if (value == 'details') onDetails();
                if (value == 'edit') onEdit();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'details', child: Text('Voir les détails')),
                PopupMenuItem(value: 'edit', child: Text('Modifier')),
                PopupMenuItem(value: 'delete', child: Text('Supprimer')),
              ],
            )
          else
            IconButton(
              onPressed: () => ouvrirFeuille(
                context: context,
                builder: (_) => _FeuilleActionsExamen(
                  onDetails: onDetails,
                  onEdit: onEdit,
                  onDelete: onDelete,
                ),
              ),
              icon: Icon(Icons.more_vert_rounded, size: 20, color: MnemoColors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Menu d'actions d'un examen en feuille basse (mobile) : mêmes actions que
/// le menu contextuel du bureau.
class _FeuilleActionsExamen extends StatelessWidget {
  const _FeuilleActionsExamen({
    required this.onDetails,
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('Voir les détails'),
              onTap: () {
                Navigator.pop(context);
                onDetails();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Modifier'),
              onTap: () {
                Navigator.pop(context);
                onEdit();
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: MnemoColors.danger),
              title: Text('Supprimer', style: TextStyle(color: MnemoColors.danger)),
              onTap: () {
                Navigator.pop(context);
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}
