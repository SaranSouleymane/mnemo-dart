import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';
import '../services/exam_scheduler.dart';
import '../state/app_state.dart';
import 'exam_planning_screen.dart';
import 'format.dart';
import 'widgets/calendrier_mois.dart';
import 'widgets/common.dart';

/// Formulaire de création et de modification d'un examen en trois étapes
/// (informations, cours, planning), sur le modèle de Memora. Le temps
/// d'étude est un budget quotidien prélevé sur l'objectif quotidien de Mnemo.
class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({super.key, this.exam});

  final Exam? exam;

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  static const int _minMinutes = 10;
  static const int _maxHeures = 4;

  late final TextEditingController _nom;
  late DateTime _debut;
  late DateTime _fin;
  late Set<String> _exclus;
  late List<String> _heures;
  late int _minutes;
  int _etape = 1;
  String _mode = 'matieres';
  final Set<String> _cours = {};
  bool _initialise = false;
  bool _enregistrement = false;

  bool get _edition => widget.exam != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.exam;
    final today = dateOnly(DateTime.now());
    _nom = TextEditingController(text: existing?.title ?? '');
    _debut = existing != null ? dateOnly(existing.debut) : today;
    _fin = existing != null ? dateOnly(existing.date) : addDays(today, 14);
    _exclus = {...?existing?.datesExclues};
    _heures =
        existing != null && existing.heures.isNotEmpty
            ? [...existing.heures]
            : ['18:00'];
    _minutes = existing?.dailyMinutes ?? 30;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialise) return;
    _initialise = true;
    final app = context.read<AppState>();
    final existing = widget.exam;
    if (existing != null) {
      _cours.addAll(
        existing.courseIds.where((id) => app.sourceById(id) != null),
      );
    }
    final dispo = _maxDisponible(app);
    if (_minutes > dispo) _minutes = dispo;
    if (_minutes < _minMinutes) _minutes = _minMinutes;
  }

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  Map<String, List<SourceDoc>> _sourcesParMatiere(AppState app) {
    final map = <String, List<SourceDoc>>{};
    for (final source in app.sources) {
      final sujet =
          source.subject.trim().isEmpty ? 'Général' : source.subject.trim();
      map.putIfAbsent(sujet, () => <SourceDoc>[]).add(source);
    }
    for (final list in map.values) {
      list.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }
    return map;
  }

  int _autresReserves(AppState app) {
    final today = dateOnly(DateTime.now());
    var total = 0;
    for (final other in app.exams) {
      if (other.id == widget.exam?.id) continue;
      if (!other.planifie) continue;
      if (dateOnly(other.date).isBefore(today)) continue;
      total += other.dailyMinutes;
    }
    return total;
  }

  int _maxDisponible(AppState app) {
    final reste = app.settings.dailyMinutes - _autresReserves(app);
    if (reste <= _minMinutes) return _minMinutes;
    return (reste ~/ 5) * 5;
  }

  List<DateTime> get _joursPossibles {
    final jours = <DateTime>[];
    var courant = dateOnly(_debut);
    final dernier = addDays(_fin, -1);
    while (!courant.isAfter(dernier)) {
      jours.add(courant);
      courant = addDays(courant, 1);
    }
    return jours;
  }

  List<String> _datesExcluesActives() {
    final possibles = _joursPossibles.map(dayKey).toSet();
    return _exclus.where(possibles.contains).toList()..sort();
  }

  int _joursCoches() =>
      _joursPossibles.where((jour) => !_exclus.contains(dayKey(jour))).length;

  bool get _tousLesJoursCoches {
    final jours = _joursPossibles;
    return jours.isNotEmpty && jours.every((jour) => !_exclus.contains(dayKey(jour)));
  }

  Set<String> _selectionJours() => {
        for (final jour in _joursPossibles)
          if (!_exclus.contains(dayKey(jour))) dayKey(jour),
      };

  void _basculerJour(String iso) {
    final possibles = _joursPossibles.map(dayKey).toSet();
    if (!possibles.contains(iso)) return;
    setState(() {
      if (_exclus.contains(iso)) {
        _exclus.remove(iso);
      } else {
        _exclus.add(iso);
      }
    });
  }

  void _basculerTousLesJours() {
    final cles = _joursPossibles.map(dayKey).toList();
    if (cles.isEmpty) return;
    setState(() {
      if (_tousLesJoursCoches) {
        _exclus.addAll(cles);
      } else {
        _exclus.removeAll(cles);
      }
    });
  }

  List<String> _coursSelectionnes(AppState app) {
    return [
      for (final source in app.sources)
        if (_cours.contains(source.id)) source.id,
    ];
  }

  String _matierePrincipale(AppState app, List<String> ids) {
    final sujets = <String>{};
    for (final id in ids) {
      final source = app.sourceById(id);
      if (source == null) continue;
      sujets.add(
        source.subject.trim().isEmpty ? 'Général' : source.subject.trim(),
      );
    }
    if (sujets.length == 1) return sujets.first;
    return sujets.isEmpty ? 'Général' : 'Plusieurs matières';
  }

  Exam _candidat(AppState app) {
    final ids = _coursSelectionnes(app);
    return Exam(
      id: widget.exam?.id ?? const Uuid().v4(),
      title: _nom.text.trim().isEmpty ? 'Examen' : _nom.text.trim(),
      subject: _matierePrincipale(app, ids),
      date: dateOnly(_fin),
      notes: widget.exam?.notes ?? '',
      startDate: dateOnly(_debut),
      heures: [..._heures],
      joursExclus: widget.exam?.joursExclus ?? const [],
      datesExclues: _datesExcluesActives(),
      dailyMinutes: _minutes,
      dureeBaseMinutes: widget.exam?.dureeBaseMinutes ?? 20,
      courseIds: ids,
      sessions: widget.exam?.sessions ?? const [],
      planifie: true,
    );
  }

  Future<void> _choisirDebut() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _debut.isBefore(today) ? today : _debut,
      firstDate: today,
      lastDate: addDays(today, 365 * 3),
    );
    if (picked == null) return;
    setState(() {
      _debut = dateOnly(picked);
      if (!_fin.isAfter(_debut)) _fin = addDays(_debut, 1);
    });
  }

  Future<void> _choisirFin() async {
    final today = dateOnly(DateTime.now());
    final premier = addDays(_debut, 1);
    var initial = _fin.isAfter(_debut) ? _fin : premier;
    if (initial.isBefore(premier)) initial = premier;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: premier,
      lastDate: addDays(today, 365 * 3),
    );
    if (picked == null) return;
    setState(() {
      _fin = dateOnly(picked);
    });
  }

  String? _problemeHeures(List<String> heures) {
    final vus = <String>{};
    for (final heure in heures) {
      if (!vus.add(heure)) {
        return 'Deux sessions ont exactement la même heure : modifie ou retire '
            'l\'une d\'elles.';
      }
    }
    if (heures.length < 2) return null;
    final minutes = heures.map(ExamScheduler.enMinutes).toList()..sort();
    final part = _minutes ~/ heures.length;
    final duree = part < 15 ? 15 : (part > ExamScheduler.dureeSessionMax ? ExamScheduler.dureeSessionMax : part);
    for (var i = 1; i < minutes.length; i++) {
      if (minutes[i] - minutes[i - 1] < duree) {
        return 'Deux sessions de ce planning sont trop proches : garde au moins '
            '$duree min entre deux heures de début.';
      }
    }
    return null;
  }

  Future<void> _choisirHeure(int index) async {
    if (index < 0 || index >= _heures.length) return;
    final actuelle = _heures[index];
    final minutes = ExamScheduler.enMinutes(actuelle);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (minutes ~/ 60).clamp(0, 23),
        minute: minutes % 60,
      ),
    );
    if (picked == null) return;
    final texte =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    if (texte == actuelle) return;
    final tentative = [..._heures];
    tentative[index] = texte;
    tentative.sort(
      (a, b) => ExamScheduler.enMinutes(a).compareTo(ExamScheduler.enMinutes(b)),
    );
    final probleme = _problemeHeures(tentative);
    if (probleme != null) {
      if (!mounted) return;
      await _info('Heure invalide', probleme, Icons.schedule_rounded);
      return;
    }
    if (!mounted) return;
    setState(() => _heures = tentative);
  }

  void _retirerHeure(int index) {
    if (_heures.length <= 1) return;
    setState(() => _heures.removeAt(index));
  }

  Future<void> _ajouterHeure() async {
    if (_heures.length >= _maxHeures) return;
    final derniere =
        _heures.isEmpty ? 18 * 60 : ExamScheduler.enMinutes(_heures.last);
    final suivante = (derniere + 120).clamp(7 * 60, 23 * 60);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: suivante ~/ 60, minute: suivante % 60),
    );
    if (picked == null) return;
    final texte =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    if (_heures.contains(texte)) {
      if (mounted) {
        await _info(
          'Heure en double',
          'Cette heure figure déjà dans le planning : modifie-la plutôt que '
          'de l\'ajouter.',
          Icons.schedule_rounded,
        );
      }
      return;
    }
    final tentative = [..._heures, texte]
      ..sort(
        (a, b) => ExamScheduler.enMinutes(a).compareTo(ExamScheduler.enMinutes(b)),
      );
    final probleme = _problemeHeures(tentative);
    if (probleme != null) {
      if (!mounted) return;
      await _info('Heure invalide', probleme, Icons.schedule_rounded);
      return;
    }
    if (!mounted) return;
    setState(() => _heures = tentative);
  }

  Future<void> _info(String titre, String message, IconData icone) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(icone, size: 20, color: MnemoColors.sandIcon),
            const SizedBox(width: 8),
            Expanded(child: Text(titre)),
          ],
        ),
        content: Text(message, style: const TextStyle(height: 1.5)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  Future<void> _suivant(AppState app) async {
    if (_etape == 1) {
      final nom = _nom.text.trim();
      if (nom.isEmpty) {
        await _info(
          'Nom manquant',
          'Donne un nom à ce planning pour continuer.',
          Icons.edit_rounded,
        );
        return;
      }
      if (!_fin.isAfter(_debut)) {
        await _info(
          'Dates incohérentes',
          'Le jour de l\'examen doit être après le début des révisions.',
          Icons.event_busy_rounded,
        );
        return;
      }
      if (daysBetween(_debut, _fin) > 183) {
        await _info(
          'Période trop longue',
          'Le planning ne peut pas dépasser 6 mois.',
          Icons.date_range_rounded,
        );
        return;
      }
      setState(() => _etape = 2);
    } else if (_etape == 2) {
      if (_coursSelectionnes(app).isEmpty) {
        await _info(
          'Aucun cours',
          'Coche au moins un cours à réviser pour continuer.',
          Icons.library_books_rounded,
        );
        return;
      }
      setState(() => _etape = 3);
    }
  }

  void _precedent() {
    setState(() => _etape = (_etape - 1).clamp(1, 3));
  }

  String? _erreurPlanning(AppState app) {
    if (_nom.text.trim().isEmpty) return 'Donne un nom à cet examen.';
    if (!_fin.isAfter(_debut)) {
      return 'Le jour de l\'examen doit être après le début des révisions.';
    }
    if (daysBetween(_debut, _fin) > 183) {
      return 'Le planning ne peut pas dépasser 6 mois.';
    }
    if (_coursSelectionnes(app).isEmpty) {
      return 'Coche au moins un cours à réviser.';
    }
    if (_joursCoches() == 0) {
      return 'Coche au moins un jour de révision à l\'étape Informations.';
    }
    if (_minutes > _maxDisponible(app)) {
      return 'Il ne reste que ${_maxDisponible(app)} min par jour sur ton '
          'objectif quotidien.';
    }
    final heures = _problemeHeures(_heures);
    if (heures != null) return heures;
    return null;
  }

  Future<void> _valider(AppState app) async {
    FocusScope.of(context).unfocus();
    final erreur = _erreurPlanning(app);
    if (erreur != null) {
      await _info('Planning incomplet', erreur, Icons.warning_amber_rounded);
      return;
    }
    setState(() => _enregistrement = true);
    final candidat = _candidat(app);
    final apercu = ExamScheduler.genererPlan(
      candidat,
      dureesCours: app.dureesEstimees,
    );
    if (!mounted) return;
    setState(() => _enregistrement = false);
    final confirme = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ExamPlanningScreen(exam: apercu, apercu: true),
      ),
    );
    if (confirme != true || !mounted) return;
    setState(() => _enregistrement = true);
    final exam = await app.addExam(candidat);
    if (!mounted) return;
    final count = exam.sessions.length;
    showToast(
      context,
      _edition
          ? 'Planning de l\'examen mis à jour.'
          : 'Examen programmé : $count session${count > 1 ? 's' : ''}.',
    );
    if (!app.settings.notificationsEnabled) {
      await _proposerRappels(app, exam);
      if (!mounted) return;
    }
    Navigator.of(context).pop(exam);
  }

  /// Propose d'activer les rappels après l'enregistrement : sans eux (ou
  /// sans l'accord Android 13+), les notifications de la veille et du jour J
  /// ne s'afficheraient pas.
  Future<void> _proposerRappels(AppState app, Exam exam) async {
    final activer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.notifications_active_outlined, size: 20, color: MnemoColors.sandIcon),
            const SizedBox(width: 8),
            const Expanded(child: Text('Rappels de l\'examen')),
          ],
        ),
        content: Text(
          'Recevoir un rappel à l\'heure de début de chaque session de révision, '
          'ainsi qu\'un rappel la veille à 18:00 et le matin du jour J à 7:30 '
          'pour « ${exam.title} » ?\n\n'
          'Les rappels sont programmés sur cet appareil et servent aussi au rappel quotidien de révision.',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Pas maintenant'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Activer les rappels'),
          ),
        ],
      ),
    );
    if (activer != true) return;
    final ok = await app.setNotificationsEnabled(true);
    if (!ok && mounted) {
      showToast(
        context,
        estBureau(context)
            ? 'Impossible d\'activer les notifications. Vérifie qu\'elles sont autorisées pour Memora Prime dans Windows.'
            : 'Autorise les notifications dans les réglages Android de Memora Prime.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final bureau = estBureau(context);
    final largeur = bureau ? 920.0 : 760.0;
    final precedent = _etape > 1
        ? OutlinedButton.icon(
            onPressed: _enregistrement ? null : _precedent,
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Précédent'),
          )
        : OutlinedButton(
            onPressed: _enregistrement
                ? null
                : () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          );
    final suivant = _etape < 3
        ? FilledButton.icon(
            onPressed: () => _suivant(app),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Suivant'),
          )
        : FilledButton.icon(
            onPressed: _enregistrement ? null : () => _valider(app),
            icon: _enregistrement
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MnemoColors.onPrimary,
                    ),
                  )
                : const Icon(Icons.check_rounded, size: 19),
            label: Text(_edition ? 'Enregistrer' : 'Valider'),
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(_edition ? 'Modifier l\'examen' : 'Nouvel examen'),
        actions: bureau
            ? [
                precedent,
                const SizedBox(width: 8),
                suivant,
                const SizedBox(width: 12),
              ]
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: largeur),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, bureau ? 8 : 6, bureau ? 24 : 20, 0),
                  child: _stepper(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 10, bureau ? 24 : 20, 24),
                    child: switch (_etape) {
                      1 => _etape1(),
                      2 => _etape2(app),
                      _ => _etape3(app),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: bureau
          ? null
          : SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: largeur),
            child: Padding(
              padding: EdgeInsets.fromLTRB(bureau ? 24 : 20, 8, bureau ? 24 : 20, bureau ? 16 : 12),
              child: Row(
                mainAxisAlignment: bureau
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: bureau
                    ? [precedent, const SizedBox(width: 8), suivant]
                    : [
                        Expanded(child: precedent),
                        const SizedBox(width: 10),
                        Expanded(child: suivant),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepper() {
    return Row(
      children: [
        Expanded(
          child: _etapeItem(1, 'Informations', Icons.edit_rounded),
        ),
        _connecteur(fait: _etape > 1),
        Expanded(
          child: _etapeItem(2, 'Cours', Icons.library_books_rounded),
        ),
        _connecteur(fait: _etape > 2),
        Expanded(
          child: _etapeItem(3, 'Planning', Icons.schedule_rounded),
        ),
      ],
    );
  }

  Widget _etapeItem(int numero, String libelle, IconData icone) {
    final fait = _etape > numero;
    final actif = _etape == numero;
    final allume = actif || fait;
    final bureau = estBureau(context);
    return InkWell(
      onTap: fait ? () => setState(() => _etape = numero) : null,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: allume ? MnemoColors.primary : Colors.transparent,
                shape: BoxShape.circle,
                border: allume
                    ? null
                    : Border.all(
                        color: MnemoColors.textMuted.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                boxShadow: actif && bureau
                    ? [
                        BoxShadow(
                          color: MnemoColors.primary.withValues(alpha: 0.30),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                fait ? Icons.check_rounded : icone,
                size: 15,
                color: allume ? MnemoColors.onPrimary : MnemoColors.textMuted,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Étape $numero',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: allume ? MnemoColors.primary : MnemoColors.textMuted,
                    ),
                  ),
                  Text(
                    libelle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
                      color: allume ? MnemoColors.text : MnemoColors.textMuted,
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

  Widget _connecteur({required bool fait}) {
    return Container(
      width: 14,
      height: 2,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: fait
          ? MnemoColors.primary
          : MnemoColors.textMuted.withValues(alpha: 0.20),
    );
  }

  Widget _carte({
    required IconData icone,
    required String titre,
    String? sousTitre,
    required List<Widget> children,
  }) {
    final bureau = estBureau(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: bureau ? 32 : 36,
                height: bureau ? 32 : 36,
                decoration: BoxDecoration(
                  color: bureau
                      ? MnemoColors.primarySoft
                      : MnemoColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(bureau ? 10 : 12),
                ),
                child: Icon(
                  icone,
                  size: bureau ? 17 : 19,
                  color: bureau
                      ? MnemoColors.primary
                      : MnemoColors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (sousTitre != null)
                      Text(
                        sousTitre,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _boutonDate({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    final bureau = estBureau(context);
    final rayon = BorderRadius.circular(bureau ? 14 : 12);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: rayon,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: bureau ? MnemoColors.surface : MnemoColors.surfaceContainer,
            borderRadius: rayon,
            border: bureau ? Border.all(color: MnemoColors.border) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 14,
                    color: MnemoColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: MnemoColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${shortDate(date)} ${date.year}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _etape1() {
    final finRevision = _fin.isAfter(_debut) ? addDays(_fin, -1) : _debut;
    final jours = _joursPossibles;
    final coches = _joursCoches();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _carte(
          icone: Icons.edit_rounded,
          titre: 'Identité & intervalle',
          sousTitre: 'Le nom de l\'examen et la période de révision',
          children: [
            TextField(
              controller: _nom,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nom de l\'examen',
                hintText: 'Ex. : Partiel de cardiologie',
                prefixIcon: Icon(Icons.flag_outlined, size: 19),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _boutonDate(
                    label: 'Début des révisions',
                    date: _debut,
                    onTap: _choisirDebut,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _boutonDate(
                    label: 'Jour de l\'examen',
                    date: _fin,
                    onTap: _choisirFin,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        _carte(
          icone: Icons.calendar_month_rounded,
          titre: 'Jours de révision',
          sousTitre: jours.isEmpty
              ? 'Choisis une période de révision'
              : '$coches jour${coches > 1 ? 's' : ''} coché${coches > 1 ? 's' : ''} sur ${jours.length} avant l\'examen',
          children: [
            _legendeJours(),
            const SizedBox(height: 8),
            Text(
              'Touche un jour de l\'intervalle pour le cocher ou le décocher. '
              'Les autres icônes indiquent l\'examen. Fais défiler pour voir '
              'les mois suivants.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: MnemoColors.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            if (jours.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: MnemoColors.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Le jour de l\'examen doit être après le début des révisions.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              )
            else ...[
              ...moisDeLIntervalle(
                debut: _debut,
                fin: _fin,
                selection: _selectionJours(),
                marqueurs: {
                  dayKey(_fin): MarqueurJour(
                    icone: Icons.flag_rounded,
                    couleur: MnemoColors.sandIcon,
                    fond: MnemoColors.sandSoft,
                  ),
                },
                onJour: _basculerJour,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Du ${shortDate(_debut)} au ${shortDate(finRevision)} · examen le ${shortDate(_fin)}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ),
                  TextButton(
                    onPressed: _basculerTousLesJours,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                    ),
                    child: Text(
                      _tousLesJoursCoches ? 'Tout décocher' : 'Tout cocher',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _legendeJours() {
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
        item(Icons.check_circle_rounded, MnemoColors.primary, 'Jour de révision'),
        item(Icons.flag_rounded, MnemoColors.sandIcon, 'Examen'),
      ],
    );
  }

  Widget _etape2(AppState app) {
    final ids = _coursSelectionnes(app);
    final parMatiere = _sourcesParMatiere(app);
    final sujets = parMatiere.keys.toList()..sort();
    final durees = app.dureesEstimees;
    final totalMinutes = ids.fold<int>(
      0,
      (total, id) => total + (durees[id] ?? 20),
    );
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.5);
    final enMatiere = _mode == 'matieres';
    final bureau = estBureau(context);
    final boite = BoxDecoration(
      color: bureau ? MnemoColors.background : MnemoColors.surfaceContainer,
      borderRadius: BorderRadius.circular(bureau ? 14 : 16),
      border: bureau ? Border.all(color: MnemoColors.border) : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _carte(
          icone: Icons.library_books_rounded,
          titre: 'Cours à réviser',
          sousTitre: ids.isEmpty
              ? 'Aucun cours sélectionné pour l\'instant'
              : '${ids.length} cours sélectionné${ids.length > 1 ? 's' : ''} · ≈ $totalMinutes min de révision',
          children: [
            if (ids.isEmpty)
              Text(
                'Choisis une matière entière ou des cours précis ci-dessous : '
                'le planning répartira leur révision sur les jours cochés.',
                style: style,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final sujet in sujets)
                    ..._pillsSelection(sujet, parMatiere[sujet]!),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        _carte(
          icone: Icons.checklist_rounded,
          titre: 'Sélection des cours',
          sousTitre: 'Par matière entière ou cours par cours',
          children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'matieres',
                    label: Text('Par matière'),
                    icon: Icon(Icons.layers_outlined, size: 17),
                  ),
                  ButtonSegment(
                    value: 'cours',
                    label: Text('Cours précis'),
                    icon: Icon(Icons.checklist_rounded, size: 17),
                  ),
                ],
                selected: {_mode},
                showSelectedIcon: false,
                onSelectionChanged: (value) =>
                    setState(() => _mode = value.first),
                style: bureau
                    ? SegmentedButton.styleFrom(
                        backgroundColor: MnemoColors.surface,
                        selectedBackgroundColor: MnemoColors.primarySoft,
                        selectedForegroundColor: MnemoColors.primary,
                        side: BorderSide(color: MnemoColors.border),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            if (sujets.isEmpty)
              Text(
                'Aucun cours importé pour l\'instant : ajoute des cours dans la '
                'bibliothèque pour pouvoir les rattacher à cet examen.',
                style: style,
              )
            else if (enMatiere) ...[
              Text(
                'Touche une matière pour la cocher en entier ; ses cours '
                's\'affichent dessous pour pouvoir en décocher un.',
                style: style?.copyWith(fontSize: 11.5),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: boite,
                child: Column(
                  children: [
                    for (var i = 0; i < sujets.length; i++) ...[
                      ..._lignesMatiere(
                        sujets[i],
                        parMatiere[sujets[i]]!,
                        durees,
                      ),
                      if (i != sujets.length - 1) const Divider(indent: 52),
                    ],
                  ],
                ),
              ),
            ] else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final sujet in sujets) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                      child: Text(
                        sujet.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: MnemoColors.textMuted,
                        ),
                      ),
                    ),
                    Container(
                      decoration: boite,
                      child: Column(
                        children: [
                          for (var i = 0; i < parMatiere[sujet]!.length; i++) ...[
                            _ChoixLigne(
                              coche: _cours.contains(parMatiere[sujet]![i].id),
                              titre: parMatiere[sujet]![i].title,
                              sousTitre:
                                  '≈ ${durees[parMatiere[sujet]![i].id] ?? 20} min de révision',
                              onTap: () => setState(() {
                                final id = parMatiere[sujet]![i].id;
                                if (!_cours.remove(id)) _cours.add(id);
                              }),
                            ),
                            if (i != parMatiere[sujet]!.length - 1)
                              const Divider(indent: 52),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _pillsSelection(String sujet, List<SourceDoc> cours) {
    final choisis = cours.where((s) => _cours.contains(s.id)).toList();
    if (choisis.isEmpty) return const [];
    if (choisis.length == cours.length) {
      return [
        Pill(
          label: '$sujet · ${cours.length} cours',
          background: MnemoColors.primarySoft,
          foreground: MnemoColors.primary,
          icon: Icons.layers_outlined,
        ),
      ];
    }
    return [
      for (final source in choisis)
        Pill(label: source.title, icon: Icons.menu_book_outlined),
    ];
  }

  List<Widget> _lignesMatiere(
    String sujet,
    List<SourceDoc> cours,
    Map<String, int> durees,
  ) {
    final tousChoisis = cours.every((s) => _cours.contains(s.id));
    final aucunChoisi = cours.every((s) => !_cours.contains(s.id));
    final minutes = cours.fold<int>(
      0,
      (total, s) => total + (durees[s.id] ?? 20),
    );
    return [
      _ChoixLigne(
        coche: tousChoisis,
        partiel: !tousChoisis && !aucunChoisi,
        titre: sujet,
        sousTitre: '${cours.length} cours · $minutes min de révision',
        onTap: () => setState(() {
          final ids = cours.map((s) => s.id).toList();
          if (tousChoisis) {
            _cours.removeAll(ids);
          } else {
            _cours.addAll(ids);
          }
        }),
      ),
      if (!aucunChoisi)
        for (final source in cours)
          _ChoixLigne(
            coche: _cours.contains(source.id),
            indente: true,
            titre: source.title,
            sousTitre: '≈ ${durees[source.id] ?? 20} min de révision',
            onTap: () => setState(() {
              if (!_cours.remove(source.id)) _cours.add(source.id);
            }),
          ),
    ];
  }

  Widget _etape3(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _carte(
          icone: Icons.track_changes_rounded,
          titre: 'Temps d\'étude par jour',
          sousTitre: 'Prélevé sur ton objectif quotidien',
          children: _contenuTemps(app),
        ),
        const SizedBox(height: 14),
        _carte(
          icone: Icons.schedule_rounded,
          titre: 'Heures de session',
          sousTitre: 'Quand démarrer les sessions de révision',
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _heures.length; i++) _chipHeure(i),
                if (_heures.length < _maxHeures) _chipAjouter(),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Touche une heure pour la modifier. Chaque session démarre à une '
              'de ces heures ; les sessions suivantes s\'enchaînent avec '
              '${ExamScheduler.pauseEntreSessions} min de pause.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.45),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _carte(
          icone: Icons.preview_rounded,
          titre: 'Aperçu du planning',
          sousTitre: 'Calculé sur ton appareil, sans IA',
          children: [_apercu(app)],
        ),
      ],
    );
  }

  Widget _chipHeure(int index) {
    final texte = _heures[index];
    final bureau = estBureau(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _choisirHeure(index),
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: bureau
                ? MnemoColors.primary.withValues(alpha: 0.10)
                : MnemoColors.secondaryContainer,
            borderRadius: BorderRadius.circular(999),
            border: bureau
                ? Border.all(
                    color: MnemoColors.primary.withValues(alpha: 0.22),
                  )
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 15,
                color: MnemoColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                texte,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_heures.length > 1) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => _retirerHeure(index),
                  borderRadius: BorderRadius.circular(100),
                  child: Container(
                    width: 19,
                    height: 19,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: MnemoColors.textMuted.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 12,
                      color: MnemoColors.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipAjouter() {
    final bureau = estBureau(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _ajouterHeure,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: bureau ? MnemoColors.surface : MnemoColors.secondaryContainer,
            borderRadius: BorderRadius.circular(999),
            border: bureau ? Border.all(color: MnemoColors.border) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_rounded,
                size: 16,
                color: bureau ? MnemoColors.primary : MnemoColors.onSecondaryContainer,
              ),
              const SizedBox(width: 5),
              Text(
                'Ajouter une session',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: bureau ? MnemoColors.primary : MnemoColors.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _contenuTemps(AppState app) {
    final objectif = app.settings.dailyMinutes;
    final autres = _autresReserves(app);
    final maxDispo = _maxDisponible(app);
    final reste = objectif - autres - _minutes;
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.5);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '$_minutes min',
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              height: 1.05,
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('par jour de révision', style: style),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (maxDispo > _minMinutes)
        Slider(
          value: _minutes.clamp(_minMinutes, maxDispo).toDouble(),
          min: _minMinutes.toDouble(),
          max: maxDispo.toDouble(),
          divisions: (maxDispo - _minMinutes) ~/ 5,
          label: '$_minutes min',
          onChanged: (value) => setState(() {
            _minutes = value.round();
          }),
        )
      else
        Text(
          'Ton objectif quotidien ($objectif min) est déjà entièrement réservé '
          'par d\'autres plannings ou trop court.',
          style: style,
        ),
      const SizedBox(height: 8),
      _LigneTemps(
        icone: Icons.track_changes_rounded,
        texte: 'Objectif quotidien : $objectif min',
      ),
      if (autres > 0)
        _LigneTemps(
          icone: Icons.event_note_rounded,
          texte: 'Autres plannings d\'examen : $autres min',
        ),
      _LigneTemps(
        icone: Icons.layers_outlined,
        texte: reste > 0
            ? 'Reste pour les cartes et les autres cours : $reste min'
            : 'Tout l\'objectif quotidien est consacré à ce planning.',
      ),
    ];
  }

  Widget _apercu(AppState app) {
    final ids = _coursSelectionnes(app);
    final joursCoches = _joursCoches();
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.45);
    if (ids.isEmpty || joursCoches == 0 || !_fin.isAfter(_debut)) {
      final message = ids.isEmpty
          ? 'Choisis au moins un cours pour voir l\'aperçu du planning.'
          : joursCoches == 0
              ? 'Coche au moins un jour de révision pour voir l\'aperçu du planning.'
              : 'Choisis une période de révision pour voir l\'aperçu du planning.';
      return Text(message, style: style);
    }
    final prevision = ExamScheduler.prevoir(
      _candidat(app),
      app.dureesEstimees,
      maintenant: DateTime.now(),
    );
    final est = prevision.estimation;
    final bureau = estBureau(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: bureau ? MnemoColors.primarySoft : MnemoColors.secondaryContainer,
            borderRadius: BorderRadius.circular(bureau ? 14 : 16),
          ),
          child: Row(
            children: [
              _stat(
                '${prevision.nbSessions}',
                'session${prevision.nbSessions > 1 ? 's' : ''}',
              ),
              _stat(_dureeCompacte(est.besoinTotal), 'au total'),
              _stat(_dureeCompacte(_minutes), 'par jour'),
              _stat('$joursCoches', 'jour${joursCoches > 1 ? 's' : ''}'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Pill(
              label: est.intensif ? 'Rythme intensif' : 'Rythme normal',
              background: est.intensif
                  ? MnemoColors.sandSoft
                  : MnemoColors.primarySoft,
              foreground: est.intensif
                  ? MnemoColors.sandIcon
                  : MnemoColors.primary,
              icon: est.intensif
                  ? Icons.bolt_rounded
                  : Icons.timelapse_rounded,
            ),
            Pill(
              label: '${est.np} passage${est.np > 1 ? 's' : ''} par cours',
              icon: Icons.repeat_rounded,
            ),
            Pill(
              label:
                  '${_heures.length} session${_heures.length > 1 ? 's' : ''} par jour',
              icon: Icons.schedule_rounded,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '${ids.length} cours · ${est.besoinTotal.round()} min de révision estimées',
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          '${prevision.minutesPlanifiees} min planifiées sur $joursCoches '
          'jour${joursCoches > 1 ? 's' : ''} · $_minutes min par jour',
          style: style,
        ),
        if (!prevision.complet) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: MnemoColors.dangerSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 17,
                  color: MnemoColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${prevision.minutesNonPlanifiees} min ne tiennent pas dans '
                    'le temps choisi. Augmente le temps par jour, allonge la '
                    'période ou retire un cours.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: MnemoColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (est.intensif) ...[
          const SizedBox(height: 8),
          Text(
            'Le volume est élevé pour le temps disponible : chaque cours n\'est vu qu\'une fois.',
            style: style,
          ),
        ] else if (est.np == 3) ...[
          const SizedBox(height: 8),
          Text(
            'Le temps disponible permet de voir chaque cours trois fois : une bonne marge de révision.',
            style: style,
          ),
        ],
        const SizedBox(height: 10),
        Text(
          'Valide pour parcourir le calendrier et la liste complète des '
          'sessions, puis confirmer la création du planning.',
          style: style?.copyWith(fontSize: 11.5, color: MnemoColors.textMuted),
        ),
      ],
    );
  }

  Widget _stat(String valeur, String libelle) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valeur,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            libelle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: MnemoColors.textMuted),
          ),
        ],
      ),
    );
  }

  String _dureeCompacte(num minutes) {
    final total = minutes.round();
    if (total < 60) return '$total min';
    final h = total ~/ 60;
    final m = total % 60;
    return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
  }
}

class _ChoixLigne extends StatelessWidget {
  const _ChoixLigne({
    required this.coche,
    required this.titre,
    required this.sousTitre,
    required this.onTap,
    this.partiel = false,
    this.indente = false,
  });

  final bool coche;
  final bool partiel;
  final bool indente;
  final String titre;
  final String sousTitre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            indente ? 34 : 12,
            indente ? 6 : 8,
            12,
            indente ? 6 : 8,
          ),
          child: Row(
            children: [
              Icon(
                partiel
                    ? Icons.indeterminate_check_box_rounded
                    : coche
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                size: indente ? 19 : 21,
                color: coche || partiel
                    ? MnemoColors.primary
                    : MnemoColors.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: indente ? 12.5 : 13.5,
                        fontWeight: indente ? FontWeight.w500 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _LigneTemps extends StatelessWidget {
  const _LigneTemps({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icone, size: 15, color: MnemoColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texte,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
