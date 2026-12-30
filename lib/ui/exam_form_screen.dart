import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/theme.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../models/source.dart';
import '../services/exam_scheduler.dart';
import '../state/app_state.dart';
import 'format.dart';
import 'widgets/common.dart';

/// Formulaire de création et de modification d'un examen : mêmes informations
/// que le planning de Memora, mais le temps d'étude est un budget quotidien
/// (minutes par jour de révision) prélevé sur l'objectif quotidien de Mnemo.
class ExamFormScreen extends StatefulWidget {
  const ExamFormScreen({super.key, this.exam});

  final Exam? exam;

  @override
  State<ExamFormScreen> createState() => _ExamFormScreenState();
}

class _ExamFormScreenState extends State<ExamFormScreen> {
  static const int _minMinutes = 10;

  late final TextEditingController _nom;
  late DateTime _debut;
  late DateTime _fin;
  late Set<String> _exclus;
  late List<String> _heures;
  late int _minutes;
  String _mode = 'matieres';
  final Set<String> _matieres = {};
  final Set<String> _cours = {};
  String? _error;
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
      final parMatiere = _sourcesParMatiere(app);
      for (final entry in parMatiere.entries) {
        if (entry.value.isNotEmpty &&
            entry.value.every((source) => existing.courseIds.contains(source.id))) {
          _matieres.add(entry.key);
        }
      }
      if (_matieres.isNotEmpty) _mode = 'matieres';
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

  List<String> _coursSelectionnes(AppState app) {
    if (_mode == 'matieres') {
      final parMatiere = _sourcesParMatiere(app);
      return [
        for (final entry in parMatiere.entries)
          if (_matieres.contains(entry.key))
            for (final source in entry.value) source.id,
      ];
    }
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
      datesExclues: _datesExcluesActives(),
      dailyMinutes: _minutes,
      courseIds: ids,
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
      _error = null;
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
      _error = null;
    });
  }

  Future<void> _ajouterHeure() async {
    final derniere = _heures.isEmpty ? 18 * 60 : ExamScheduler.enMinutes(_heures.last);
    final suivante = (derniere + 60).clamp(0, 23 * 60);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: suivante ~/ 60, minute: 0),
    );
    if (picked == null) return;
    final texte =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    if (_heures.contains(texte)) return;
    setState(() {
      _heures.add(texte);
      _heures.sort(
        (a, b) =>
            ExamScheduler.enMinutes(a).compareTo(ExamScheduler.enMinutes(b)),
      );
    });
  }

  Future<void> _enregistrer(AppState app) async {
    FocusScope.of(context).unfocus();
    final nom = _nom.text.trim();
    final ids = _coursSelectionnes(app);
    String? erreur;
    if (nom.isEmpty) {
      erreur = 'Donne un nom à cet examen.';
    } else if (!_fin.isAfter(_debut)) {
      erreur =
          'Le jour de l\'examen doit être après le début des révisions.';
    } else if (daysBetween(_debut, _fin) > 183) {
      erreur = 'Le planning ne peut pas dépasser 6 mois.';
    } else if (ids.isEmpty) {
      erreur = _mode == 'matieres'
          ? 'Choisis au moins une matière.'
          : 'Choisis au moins un cours.';
    } else if (_joursCoches() == 0) {
      erreur = 'Coche au moins un jour de révision.';
    } else if (_minutes > _maxDisponible(app)) {
      erreur =
          'Il ne reste que ${_maxDisponible(app)} min par jour sur ton objectif quotidien.';
    }
    if (erreur != null) {
      setState(() => _error = erreur);
      return;
    }
    setState(() {
      _error = null;
      _enregistrement = true;
    });
    final exam = await app.addExam(_candidat(app));
    if (!mounted) return;
    final count = exam.sessions.length;
    showToast(
      context,
      _edition
          ? 'Planning de l\'examen mis à jour.'
          : 'Examen programmé : $count session${count > 1 ? 's' : ''}.',
    );
    Navigator.of(context).pop(exam);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final ids = _coursSelectionnes(app);
    return Scaffold(
      appBar: AppBar(
        title: Text(_edition ? 'Modifier l\'examen' : 'Nouvel examen'),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const SectionHeader(
                  title: 'Informations',
                  subtitle: 'Le nom et la période de révision de l\'examen',
                ),
                TextField(
                  controller: _nom,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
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
                      child: _DateField(
                        label: 'Début des révisions',
                        date: _debut,
                        onTap: _choisirDebut,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DateField(
                        label: 'Jour de l\'examen',
                        date: _fin,
                        onTap: _choisirFin,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Jours de révision',
                  subtitle: _joursPossibles.isEmpty
                      ? 'Choisis une période de révision'
                      : '${_joursCoches()} jour${_joursCoches() > 1 ? 's' : ''} coché${_joursCoches() > 1 ? 's' : ''} sur ${_joursPossibles.length} avant l\'examen',
                  action: 'Tout cocher',
                  onAction: () => setState(() {
                    _exclus.removeAll(_joursPossibles.map(dayKey));
                    _error = null;
                  }),
                ),
                _calendrier(app),
                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Cours à réviser',
                  subtitle: '${ids.length} cours sélectionné${ids.length > 1 ? 's' : ''}',
                ),
                _sectionCours(app),
                const SizedBox(height: 24),
                const SectionHeader(
                  title: 'Temps d\'étude',
                  subtitle: 'Le temps que tu peux consacrer chaque jour à ce planning',
                ),
                _sectionTemps(app),
                const SizedBox(height: 24),
                const SectionHeader(
                  title: 'Heures de session',
                  subtitle: 'Quand démarrer les sessions de révision',
                ),
                _sectionHeures(),
                const SizedBox(height: 24),
                const SectionHeader(
                  title: 'Aperçu du planning',
                  subtitle: 'Calculé sur ton appareil, sans IA',
                ),
                _apercu(app),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    InlineError(message: _error!),
                    const SizedBox(height: 10),
                  ],
                  FilledButton.icon(
                    onPressed: _enregistrement ? null : () => _enregistrer(app),
                    icon: _enregistrement
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: MnemoColors.onPrimary,
                            ),
                          )
                        : Icon(
                            _edition
                                ? Icons.check_rounded
                                : Icons.event_available_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _edition
                          ? 'Enregistrer les modifications'
                          : 'Créer le planning',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _calendrier(AppState app) {
    final jours = _joursPossibles;
    if (jours.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Le jour de l\'examen doit être après le début des révisions.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
        ),
      );
    }
    final leading = jours.first.weekday - 1;
    final cellules = <Widget>[
      for (var i = 0; i < leading; i++)
        const Expanded(child: SizedBox(height: 40)),
    ];
    for (final jour in jours) {
      final cle = dayKey(jour);
      final coche = !_exclus.contains(cle);
      cellules.add(
        Expanded(
          child: _JourCellule(
            day: jour.day,
            coche: coche,
            onTap: () => setState(() {
              if (coche) {
                _exclus.add(cle);
              } else {
                _exclus.remove(cle);
              }
              _error = null;
            }),
          ),
        ),
      );
    }
    while (cellules.length % 7 != 0) {
      cellules.add(const Expanded(child: SizedBox(height: 40)));
    }
    final lignes = <Widget>[];
    for (var i = 0; i < cellules.length; i += 7) {
      lignes.add(Row(children: cellules.sublist(i, i + 7)));
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        children: [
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
          ...lignes,
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Du ${shortDate(_debut)} au ${shortDate(addDays(_fin, -1))} · examen le ${shortDate(_fin)}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                ),
              ),
              TextButton(
                onPressed: _joursCoches() == 0
                    ? null
                    : () => setState(() {
                        _exclus.addAll(_joursPossibles.map(dayKey));
                        _error = null;
                      }),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                child: const Text('Tout décocher'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCours(AppState app) {
    final parMatiere = _sourcesParMatiere(app);
    final sujets = parMatiere.keys.toList()..sort();
    final durees = app.dureesEstimees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
            onSelectionChanged: (value) => setState(() {
              _mode = value.first;
              _error = null;
            }),
            style: SegmentedButton.styleFrom(
              backgroundColor: MnemoColors.surface,
              selectedBackgroundColor: MnemoColors.primarySoft,
              selectedForegroundColor: MnemoColors.primary,
              side: BorderSide(color: MnemoColors.border),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (sujets.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Aucun cours importé pour l\'instant : ajoute des cours dans la bibliothèque '
              'pour pouvoir les rattacher à cet examen.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          )
        else if (_mode == 'matieres')
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < sujets.length; i++) ...[
                  _ChoixLigne(
                    coche: _matieres.contains(sujets[i]),
                    titre: sujets[i],
                    sousTitre:
                        '${parMatiere[sujets[i]]!.length} cours · ${parMatiere[sujets[i]]!.fold<int>(0, (total, s) => total + (durees[s.id] ?? 20))} min de révision',
                    onTap: () => setState(() {
                      if (_matieres.contains(sujets[i])) {
                        _matieres.remove(sujets[i]);
                      } else {
                        _matieres.add(sujets[i]);
                      }
                      _error = null;
                    }),
                  ),
                  if (i != sujets.length - 1) const Divider(indent: 52),
                ],
              ],
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final sujet in sujets) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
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
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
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
                            if (_cours.contains(id)) {
                              _cours.remove(id);
                            } else {
                              _cours.add(id);
                            }
                            _error = null;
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
    );
  }

  Widget _sectionTemps(AppState app) {
    final objectif = app.settings.dailyMinutes;
    final autres = _autresReserves(app);
    final maxDispo = _maxDisponible(app);
    final reste = objectif - autres - _minutes;
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.5);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              value: _minutes
                  .clamp(_minMinutes, maxDispo)
                  .toDouble(),
              min: _minMinutes.toDouble(),
              max: maxDispo.toDouble(),
              divisions: (maxDispo - _minMinutes) ~/ 5,
              label: '$_minutes min',
              onChanged: (value) => setState(() {
                _minutes = value.round();
                _error = null;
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
        ],
      ),
    );
  }

  Widget _sectionHeures() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _heures.length; i++)
              InputChip(
                label: Text(_heures[i]),
                avatar: Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: MnemoColors.primary,
                ),
                onDeleted: _heures.length > 1
                    ? () => setState(() => _heures.removeAt(i))
                    : null,
                deleteIconColor: MnemoColors.textMuted,
                backgroundColor: MnemoColors.primarySoft,
                side: BorderSide.none,
              ),
            if (_heures.length < 4)
              ActionChip(
                avatar: Icon(
                  Icons.add_rounded,
                  size: 17,
                  color: MnemoColors.primary,
                ),
                label: const Text('Ajouter une heure'),
                onPressed: _ajouterHeure,
                backgroundColor: MnemoColors.surface,
                side: BorderSide(color: MnemoColors.border),
                labelStyle: TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: MnemoColors.primary,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Chaque session démarre à une de ces heures ; les sessions suivantes '
          's\'enchaînent avec ${ExamScheduler.pauseEntreSessions} min de pause.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.45),
        ),
      ],
    );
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
      return AppCard(
        padding: const EdgeInsets.all(16),
        child: Text(message, style: style),
      );
    }
    final prevision = ExamScheduler.prevoir(
      _candidat(app),
      app.dureesEstimees,
      maintenant: DateTime.now(),
    );
    final est = prevision.estimation;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    '${prevision.nbSessions} session${prevision.nbSessions > 1 ? 's' : ''}',
                icon: Icons.menu_book_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${ids.length} cours · ${est.besoinTotal.round()} min de révision estimées',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${prevision.minutesPlanifiees} min planifiées sur $joursCoches jour${joursCoches > 1 ? 's' : ''} · $_minutes min par jour',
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
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.event_outlined, size: 18),
        ),
        child: Text(
          '${shortDate(date)} ${date.year}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _JourCellule extends StatelessWidget {
  const _JourCellule({
    required this.day,
    required this.coche,
    required this.onTap,
  });

  final int day;
  final bool coche;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: coche ? MnemoColors.primary : MnemoColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: coche ? MnemoColors.primary : MnemoColors.border,
            ),
          ),
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: coche ? FontWeight.w700 : FontWeight.w500,
              color: coche ? MnemoColors.onPrimary : MnemoColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoixLigne extends StatelessWidget {
  const _ChoixLigne({
    required this.coche,
    required this.titre,
    required this.sousTitre,
    required this.onTap,
  });

  final bool coche;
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                coche
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 21,
                color: coche ? MnemoColors.primary : MnemoColors.textMuted,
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
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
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
