import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../state/app_state.dart';
import 'format.dart';
import 'set_screen.dart';
import 'settings_screen.dart';
import 'source_detail_screen.dart';
import 'widgets/common.dart';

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
    final dayTasks = app.tasksForDay(_selected);
    final dayExams = app.exams.where((exam) => isSameDay(exam.date, _selected)).toList();
    final upcoming = app.exams.where((exam) => !dateOnly(exam.date).isBefore(dateOnly(DateTime.now()))).toList();
    final upcomingTasks = app.tasks.where((task) => !task.done && !task.date.isBefore(dateOnly(DateTime.now()))).length;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Calendrier',
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 32),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Ton programme de révision',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MnemoColors.textMuted),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _addExam(app),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Examen'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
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
          const SizedBox(height: 20),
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
          if (dayTasks.isEmpty && dayExams.isEmpty)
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
                      'Ajoute une date d\'examen : Mnemo répartira des sessions de préparation '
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
                orphan: !app.courseSubjects.contains(exam.subject),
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
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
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
      final hasTasks = app.tasks.any((task) => isSameDay(task.date, date));
      final hasExam = app.exams.any((exam) => isSameDay(exam.date, date));
      cells.add(Expanded(child: _DayCell(
        day: day,
        date: date,
        selected: isSameDay(date, _selected),
        today: isSameDay(date, DateTime.now()),
        hasTasks: hasTasks,
        hasExam: hasExam,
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
    final subjects = app.courseSubjects;
    if (subjects.isEmpty) {
      final goToLibrary = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Aucun cours à réviser'),
          content: const Text(
            'Un examen doit être rattaché à une matière déjà présente dans tes cours. '
            'Ajoute d\'abord un cours, puis reviens programmer la date.',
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

    final exam = await showDialog<Exam>(
      context: context,
      builder: (_) => _ExamDialog(
        subjects: subjects,
        coursesForSubject: app.coursesForSubject,
      ),
    );
    if (exam == null) return;
    await app.addExam(exam);
    if (!mounted) return;
    setState(() {
      _selected = dateOnly(exam.date);
      _month = DateTime(exam.date.year, exam.date.month);
    });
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
    required this.onTap,
  });

  final int day;
  final DateTime date;
  final bool selected;
  final bool today;
  final bool hasTasks;
  final bool hasExam;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = selected ? MnemoColors.onPrimary : MnemoColors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 46,
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: selected ? MnemoColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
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
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: selected
                            ? MnemoColors.onPrimary
                            : MnemoColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (hasTasks && hasExam) const SizedBox(width: 2),
                  if (hasExam)
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: selected ? MnemoColors.sand : MnemoColors.sand,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.onToggle, this.onOpen});

  final PlanTask task;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    final isExam = task.kind == 'exam';
    return AppCard(
      onTap: onOpen,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          IconButton(
            onPressed: isExam ? null : onToggle,
            icon: Icon(
              isExam
                  ? Icons.event_busy_outlined
                  : done
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: isExam
                  ? MnemoColors.sand
                  : done
                      ? MnemoColors.success
                      : MnemoColors.textMuted,
            ),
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
      borderColor: MnemoColors.sand.withValues(alpha: 0.5),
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
  const _ExamCard({required this.exam, required this.orphan, required this.onDelete});

  final Exam exam;
  final bool orphan;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final days = daysBetween(DateTime.now(), exam.date);
    final label = switch (days) {
      0 => 'Aujourd\'hui',
      1 => 'Demain',
      _ => 'Dans $days jours',
    };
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
                if (orphan) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Matière absente de tes cours : supprime et recrée cet examen.',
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
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, size: 20, color: MnemoColors.textMuted),
            onSelected: (value) {
              if (value == 'delete') onDelete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExamDialog extends StatefulWidget {
  const _ExamDialog({required this.subjects, required this.coursesForSubject});

  final List<String> subjects;
  final int Function(String subject) coursesForSubject;

  @override
  State<_ExamDialog> createState() => _ExamDialogState();
}

class _ExamDialogState extends State<_ExamDialog> {
  final TextEditingController _title = TextEditingController();
  DateTime _date = addDays(DateTime.now(), 14);
  String? _subject;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final courses = _subject == null ? 0 : widget.coursesForSubject(_subject!);
    return AlertDialog(
      title: const Text('Nouvel examen'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Intitulé', hintText: 'Ex. : Partiel de cardiologie'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _subject,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Matière',
                prefixIcon: Icon(Icons.menu_book_outlined, size: 20),
              ),
              hint: const Text('Choisir une matière'),
              items: [
                for (final subject in widget.subjects)
                  DropdownMenuItem(
                    value: subject,
                    child: Text(subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() {
                _subject = value;
                _error = null;
              }),
            ),
            if (_subject != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '$courses cours · Mnemo planifiera des sessions dessus.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: dateOnly(DateTime.now()),
                  lastDate: addDays(DateTime.now(), 365 * 3),
                );
                if (picked != null) setState(() => _date = dateOnly(picked));
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date',
                  prefixIcon: Icon(Icons.calendar_today_outlined, size: 19),
                ),
                child: Text(capitalize(longDate(_date))),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            if (title.isEmpty) {
              setState(() => _error = 'Donne un intitulé à cet examen.');
              return;
            }
            final subject = _subject;
            if (subject == null) {
              setState(() => _error = 'Choisis une matière parmi tes cours.');
              return;
            }
            Navigator.pop(
              context,
              Exam(
                id: const Uuid().v4(),
                title: title,
                subject: subject,
                date: _date,
              ),
            );
          },
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}
