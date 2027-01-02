import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../models/study_set.dart';
import '../state/app_state.dart';
import 'format.dart';
import 'set_screen.dart';
import 'settings_screen.dart';
import 'source_detail_screen.dart';
import 'widgets/common.dart';
import 'widgets/exam_session_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onOpenLibrary,
    required this.onOpenReview,
    required this.onOpenCalendar,
  });

  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final now = DateTime.now();
    final tasks = app.todayTasks;
    final due = app.dueCount;
    final exam = app.nextExam;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: MnemoColors.primary,
        onRefresh: () async {
          await app.refreshHealth();
          await app.refreshQuota();
          await app.refreshData();
        },
        child: estBureau(context)
            ? _vueBureau(context, app, now, due, exam, tasks)
            : _vueMobile(context, app, now, due, exam, tasks),
      ),
    );
  }

  ListView _vueMobile(
    BuildContext context,
    AppState app,
    DateTime now,
    int due,
    Exam? exam,
    List<PlanTask> tasks,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Row(
          children: [
            const MnemoMark(size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Memora Prime',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: 18,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            if (app.quota != null) ...[
              _QuotaChip(quota: app.quota!),
              const SizedBox(width: 8),
            ],
            _RoundIconButton(
              icon: Icons.settings_outlined,
              tooltip: 'Réglages',
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
        const SizedBox(height: 26),
        _salutation(context, now),
        const SizedBox(height: 20),
        if (app.health?.demo == true) ...[
          const DemoBanner(),
          const SizedBox(height: 16),
        ],
        _hero(context, app, now, due),
        const SizedBox(height: 14),
        _stats(app),
        if (exam != null) ...[
          const SizedBox(height: 18),
          _ExamBanner(exam: exam, onTap: onOpenCalendar),
        ],
        const SizedBox(height: 28),
        ..._taches(context, app, tasks, now),
        if (app.recentSets.isNotEmpty) ...[
          const SizedBox(height: 28),
          ..._reprendre(context, app),
        ],
        if (app.sets.isEmpty) ...[
          const SizedBox(height: 22),
          _commence(context),
        ],
      ],
    );
  }

  ListView _vueBureau(
    BuildContext context,
    AppState app,
    DateTime now,
    int due,
    Exam? exam,
    List<PlanTask> tasks,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Row(
          children: [
            Text(
              'Aujourd\'hui',
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const Spacer(),
            if (app.quota != null) _QuotaChip(quota: app.quota!),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _salutation(context, now),
                  const SizedBox(height: 12),
                  if (app.health?.demo == true) ...[
                    const DemoBanner(),
                    const SizedBox(height: 12),
                  ],
                  _hero(context, app, now, due),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  _stats(app, empile: true),
                  if (exam != null) ...[
                    const SizedBox(height: 14),
                    _ExamBanner(exam: exam, onTap: onOpenCalendar),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        ..._taches(context, app, tasks, now),
        if (app.recentSets.isNotEmpty) ...[
          const SizedBox(height: 28),
          ..._reprendre(context, app),
        ],
        if (app.sets.isEmpty) ...[
          const SizedBox(height: 22),
          _commence(context),
        ],
      ],
    );
  }

  Widget _salutation(BuildContext context, DateTime now) {
    final bureau = estBureau(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${greeting(now)},',
          style: bureau
              ? Theme.of(context).textTheme.headlineSmall
              : Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 2),
        Text(
          capitalize(longDate(now)),
          style:
              (bureau
                      ? Theme.of(context).textTheme.bodySmall
                      : Theme.of(context).textTheme.bodyMedium)
                  ?.copyWith(color: MnemoColors.textMuted),
        ),
      ],
    );
  }

  Widget _hero(BuildContext context, AppState app, DateTime now, int due) {
    return _DueHero(
      due: due,
      goal: app.settings.dailyGoal,
      reviewedToday: app.reviewedToday,
      minutes: app.minutesForDay(now),
      hasContent: app.totalCards > 0 || app.sets.isNotEmpty,
      onReview: onOpenReview,
      onLibrary: onOpenLibrary,
    );
  }

  Widget _stats(AppState app, {bool empile = false}) {
    final serie = StatTile(
      value: '${app.streak} j',
      label: 'Série en cours',
      icon: Icons.local_fire_department_outlined,
      accent: MnemoColors.sandIcon,
    );
    final reussite = StatTile(
      value: app.retention7Days == 0
          ? '—'
          : '${(app.retention7Days * 100).round()} %',
      label: 'Réussite 7 jours',
      icon: Icons.insights_rounded,
      accent: MnemoColors.info,
    );
    final acquises = StatTile(
      value: '${app.masteredCards}',
      label: 'Cartes acquises',
      icon: Icons.verified_outlined,
      accent: MnemoColors.success,
    );
    if (empile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          serie,
          const SizedBox(height: 10),
          reussite,
          const SizedBox(height: 10),
          acquises,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: serie),
        const SizedBox(width: 10),
        Expanded(child: reussite),
        const SizedBox(width: 10),
        Expanded(child: acquises),
      ],
    );
  }

  List<Widget> _taches(
    BuildContext context,
    AppState app,
    List<PlanTask> tasks,
    DateTime now,
  ) {
    final visibles = tasks.where((task) => task.kind != 'exam').toList();
    final sessions = app.sessionsDuJour(now);
    final restantes =
        visibles.where((task) => !task.done).length +
        sessions.where((item) => !item.session.estTerminee).length;
    final vide = visibles.isEmpty && sessions.isEmpty;
    return [
      SectionHeader(
        title: 'Aujourd\'hui',
        subtitle: vide
            ? 'Aucune étape planifiée'
            : '$restantes étape${restantes > 1 ? 's' : ''} · ${app.minutesForDay(now)} min',
      ),
      if (vide)
        AppCard(
          padding: EdgeInsets.all(estBureau(context) ? 12 : 18),
          child: Row(
            children: [
              Icon(Icons.wb_sunny_outlined, size: 20, color: MnemoColors.sand),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Rien de planifié pour l\'instant. Ajoute un cours ou un examen '
                  'et Memora Prime construira ton programme.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ),
            ],
          ),
        )
      else ...[
        for (final item in sessions) ...[
          ExamSessionCard(
            exam: item.exam,
            session: item.session,
            onOpenCourse: (sourceId) => _openSource(context, sourceId),
          ),
          const SizedBox(height: 10),
        ],
        if (visibles.isNotEmpty)
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var index = 0; index < visibles.length; index++) ...[
                  _TaskRow(
                    task: visibles[index],
                    onToggle: () => app.toggleTask(visibles[index].id),
                    onOpen: visibles[index].sourceId != null
                        ? () =>
                            _openSource(context, visibles[index].sourceId!)
                        : visibles[index].setId == null
                        ? null
                        : () =>
                            _openSet(context, app, visibles[index].setId!),
                  ),
                  if (index != visibles.length - 1)
                    const Padding(
                      padding: EdgeInsets.only(left: 56, right: 16),
                      child: Divider(),
                    ),
                ],
              ],
            ),
          ),
      ],
    ];
  }

  List<Widget> _reprendre(BuildContext context, AppState app) {
    final bureau = estBureau(context);
    if (!bureau) {
      final items = app.recentSets.take(3).toList();
      return [
        SectionHeader(
          title: 'Reprendre',
          action: 'Tout voir',
          onAction: onOpenReview,
        ),
        for (var i = 0; i < items.length; i++) ...[
          _RecentTile(
            set: items[i],
            onTap: () => _openSet(context, app, items[i].id),
          ),
          if (i != items.length - 1) const SizedBox(height: 10),
        ],
      ];
    }
    return [
      SectionHeader(
        title: 'Reprendre',
        action: 'Tout voir',
        onAction: onOpenReview,
      ),
      SizedBox(
        height: 160,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: app.recentSets.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final set = app.recentSets[index];
            return _RecentCard(
              set: set,
              onTap: () => _openSet(context, app, set.id),
            );
          },
        ),
      ),
    ];
  }

  Widget _commence(BuildContext context) {
    final bureau = estBureau(context);
    return AppCard(
      color: MnemoColors.primarySoft,
      borderColor: bureau ? MnemoColors.primarySoft : null,
      padding: EdgeInsets.all(bureau ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            color: bureau ? MnemoColors.primary : MnemoColors.onSecondaryContainer,
            size: bureau ? 20 : 24,
          ),
          SizedBox(height: bureau ? 8 : 12),
          Text(
            'Commence par un cours',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Importe un PDF ou colle ton cours : Memora Prime en tire des fiches, '
            'flashcards et QCM prêts à réviser.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
          ),
          SizedBox(height: bureau ? 10 : 14),
          bureau
              ? OutlinedButton(
                  onPressed: onOpenLibrary,
                  child: const Text('Ajouter un cours'),
                )
              : FilledButton(
                  onPressed: onOpenLibrary,
                  child: const Text('Ajouter un cours'),
                ),
        ],
      ),
    );
  }

  void _openSet(BuildContext context, AppState app, String setId) {
    final matches = app.sets.where((set) => set.id == setId);
    if (matches.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SetScreen(setId: matches.first.id)),
    );
  }

  void _openSource(BuildContext context, String sourceId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SourceDetailScreen(sourceId: sourceId)),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    return Material(
      color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
      shape: bureau
          ? CircleBorder(side: BorderSide(color: MnemoColors.border))
          : const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Icon(icon, size: 22, color: MnemoColors.textMuted),
      ),
    );
  }
}

class _QuotaChip extends StatelessWidget {
  const _QuotaChip({required this.quota});

  final QuotaInfo quota;

  @override
  Widget build(BuildContext context) {
    final low = quota.remaining <= 5;
    final bureau = estBureau(context);
    final color = low ? MnemoColors.danger : MnemoColors.textMuted;
    return Tooltip(
      message:
          '${quota.used} génération${quota.used > 1 ? 's' : ''} utilisée${quota.used > 1 ? 's' : ''} '
          'sur ${quota.limit} (24 h glissantes)',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: bureau ? 8 : 10,
          vertical: bureau ? 4 : 7,
        ),
        decoration: BoxDecoration(
          color: low
              ? MnemoColors.dangerSoft
              : (bureau ? MnemoColors.background : MnemoColors.surfaceContainer),
          borderRadius: BorderRadius.circular(bureau ? 4 : 999),
          border: bureau
              ? Border.all(
                  color: low
                      ? MnemoColors.danger.withValues(alpha: 0.3)
                      : MnemoColors.border,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_outlined, size: 13, color: color),
            const SizedBox(width: 3),
            Text(
              '${quota.remaining}/${quota.limit}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DueHero extends StatelessWidget {
  const _DueHero({
    required this.due,
    required this.goal,
    required this.reviewedToday,
    required this.minutes,
    required this.hasContent,
    required this.onReview,
    required this.onLibrary,
  });

  final int due;
  final int goal;
  final int reviewedToday;
  final int minutes;
  final bool hasContent;
  final VoidCallback onReview;
  final VoidCallback onLibrary;

  @override
  Widget build(BuildContext context) {
    final progress = goal == 0 ? 0.0 : reviewedToday / goal;
    final bureau = estBureau(context);
    // Bureau : aplat sarcelle sobre, coins 8 px. Mobile : carte tonale
    // primaryContainer (Material You), sans dégradé ni ornement.
    final fond = bureau ? MnemoColors.brandStart : MnemoColors.primaryContainer;
    final encre = bureau ? Colors.white : MnemoColors.onPrimaryContainer;
    return Container(
      padding: bureau
          ? const EdgeInsets.fromLTRB(18, 16, 16, 16)
          : const EdgeInsets.fromLTRB(20, 20, 16, 20),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(bureau ? 8 : 16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  due > 0 ? 'À REVOIR' : 'PROGRAMME',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                    color: encre.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  due > 0 ? '$due' : 'À jour',
                  style: TextStyle(
                    fontSize: due > 0
                        ? (bureau ? 36 : 44)
                        : (bureau ? 28 : 34),
                    height: 1.05,
                    fontWeight: FontWeight.w700,
                    letterSpacing: bureau ? -0.6 : -1.4,
                    color: encre,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  due > 0
                      ? 'carte${due > 1 ? 's' : ''} prête${due > 1 ? 's' : ''} à réviser'
                      : hasContent
                      ? 'Rien n\'est dû pour le moment'
                      : 'Crée ton premier support',
                  style: TextStyle(
                    fontSize: 14,
                    color: encre.withValues(alpha: 0.82),
                  ),
                ),
                if (minutes > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    '≈ $minutes min prévues',
                    style: TextStyle(
                      fontSize: 12,
                      color: encre.withValues(alpha: 0.65),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: due > 0
                      ? onReview
                      : (hasContent ? onReview : onLibrary),
                  style: bureau
                      ? FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: MnemoColors.brandStart,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        )
                      : null,
                  child: Text(
                    due > 0
                        ? 'Réviser maintenant'
                        : (hasContent
                              ? 'Voir mes supports'
                              : 'Ajouter un cours'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ProgressRing(
            value: progress,
            size: bureau ? 64 : 84,
            stroke: bureau ? 6 : 7,
            trackColor: bureau
                ? Colors.white24
                : MnemoColors.onPrimaryContainer.withValues(alpha: 0.18),
            color: bureau ? MnemoColors.sand : MnemoColors.primary,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$reviewedToday',
                  style: TextStyle(
                    color: encre,
                    fontSize: bureau ? 17 : 21,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                Text(
                  '/ $goal',
                  style: TextStyle(
                    color: encre.withValues(alpha: 0.65),
                    fontSize: bureau ? 10 : 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamBanner extends StatelessWidget {
  const _ExamBanner({required this.exam, required this.onTap});

  final Exam exam;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final days = daysBetween(DateTime.now(), exam.date);
    final label = switch (days) {
      0 => 'Examen aujourd\'hui',
      1 => 'Examen demain',
      _ => 'Examen dans $days jours',
    };
    return AppCard(
      color: MnemoColors.sandSoft,
      borderColor: bureau
          ? MnemoColors.sand.withValues(alpha: 0.55)
          : null,
      padding: EdgeInsets.symmetric(
        horizontal: bureau ? 14 : 18,
        vertical: bureau ? 10 : 14,
      ),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: bureau ? 34 : 38,
            height: bureau ? 34 : 38,
            decoration: BoxDecoration(
              color: MnemoColors.sand.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(bureau ? 6 : 12),
            ),
            child: Icon(
              Icons.event_outlined,
              size: 20,
              color: MnemoColors.sandIcon,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: MnemoColors.sandIcon,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${exam.title} · ${shortDate(exam.date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: MnemoColors.sandIcon),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.onToggle, this.onOpen});

  final PlanTask task;
  final VoidCallback onToggle;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final done = task.done;
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
        child: Row(
          children: [
            Checkbox(
              value: done,
              onChanged: (_) => onToggle(),
              shape: const CircleBorder(),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: done ? MnemoColors.textMuted : MnemoColors.text,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${task.subject}${task.minutes > 0 ? ' · ${task.minutes} min' : ''}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
            if (onOpen != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: MnemoColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.set, required this.onTap});

  final StudySet set;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bureau = estBureau(context);
    final meta = switch (set.kind) {
      StudyKind.flashcards =>
        '${set.cards.length} cartes · ${set.dueCardsAtNow} à revoir',
      StudyKind.quiz => '${set.questions.length} questions',
      StudyKind.exercises => '${set.exercises.length} exercices',
      _ => 'Support de révision',
    };
    return SizedBox(
      width: bureau ? 200 : 220,
      child: AppCard(
        onTap: onTap,
        padding: EdgeInsets.all(bureau ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: bureau ? 30 : 32,
                  height: bureau ? 30 : 32,
                  decoration: BoxDecoration(
                    color: MnemoColors.primarySoft,
                    borderRadius: BorderRadius.circular(bureau ? 6 : 10),
                  ),
                  child: Icon(
                    kindIcon(set.kind),
                    size: 17,
                    color: MnemoColors.primary,
                  ),
                ),
                const Spacer(),
                Pill(label: kindLabel(set.kind)),
              ],
            ),
            SizedBox(height: bureau ? 8 : 12),
            Text(
              set.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
            const Spacer(),
            Text(
              set.subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
            const SizedBox(height: 3),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ligne de la liste verticale « Reprendre » (mobile, Material 3).
class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.set, required this.onTap});

  final StudySet set;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = switch (set.kind) {
      StudyKind.flashcards =>
        '${set.cards.length} cartes · ${set.dueCardsAtNow} à revoir',
      StudyKind.quiz => '${set.questions.length} questions',
      StudyKind.exercises => '${set.exercises.length} exercices',
      _ => 'Support de révision',
    };
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: MnemoColors.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              kindIcon(set.kind),
              size: 22,
              color: MnemoColors.onSecondaryContainer,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  set.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${set.subject} · $meta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: MnemoColors.textMuted),
        ],
      ),
    );
  }
}
