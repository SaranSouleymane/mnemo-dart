import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/database.dart';
import '../models/card_ref.dart';
import '../models/common.dart';
import '../models/planning.dart';
import '../models/reading_progress.dart';
import '../models/session_progress.dart';
import '../models/settings.dart';
import '../models/source.dart';
import '../models/study_log.dart';
import '../models/study_set.dart';
import '../services/exam_scheduler.dart';
import '../services/figure_store.dart';
import '../services/import_service.dart';
import '../services/local_extraction.dart';
import '../services/notifications.dart';
import '../services/planner.dart';
import '../services/source_file_store.dart';
import '../services/srs.dart';
import '../services/task_completion.dart';

class AppState extends ChangeNotifier {
  final AppDatabase _db = AppDatabase();
  final NotificationService notifications = NotificationService();
  static const Uuid _uuid = Uuid();

  static const _kServerUrl = 'serverUrl';
  static const _kToken = 'authToken';
  static const _kTokenExpiry = 'authExpiresAt';
  static const _kDailyGoal = 'dailyGoal';
  static const _kDailyMinutes = 'dailyMinutes';
  static const _kPlanDays = 'planDays';
  static const _kReminderHour = 'reminderHour';
  static const _kReminderMinute = 'reminderMinute';
  static const _kNotifications = 'notificationsEnabled';
  static const _kThemeMode = 'themeMode';
  static const _kPlanningPasses = 'planningPassesV2';

  SharedPreferences? _prefs;
  ApiClient? _api;

  bool _ready = false;
  bool _busy = false;
  bool _locked = true;

  String _serverUrl = AppConfig.defaultServerUrl;
  String? _token;
  DateTime? _expiresAt;

  AppSettings settings = const AppSettings();
  List<SourceDoc> sources = [];
  List<StudySet> sets = [];
  List<Exam> exams = [];
  List<PlanTask> tasks = [];
  List<StudyLog> logs = [];
  List<SessionProgress> progressEntries = [];
  List<ReadingProgress> readingProgress = [];

  final Map<String, List<SourcePart>> _partsCache = {};

  HealthInfo? health;
  QuotaInfo? quota;
  String? lastServerError;
  String? fatalError;

  bool get ready => _ready;
  bool get busy => _busy;
  bool get locked => _locked;
  String get serverUrl => _serverUrl;
  DateTime? get tokenExpiresAt => _expiresAt;
  ApiClient? get api => _api;
  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<void> bootstrap() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _serverUrl = _prefs!.getString(_kServerUrl) ?? AppConfig.defaultServerUrl;
      _token = _prefs!.getString(_kToken);
      final expiry = _prefs!.getInt(_kTokenExpiry);
      _expiresAt = expiry == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expiry * 1000);
      settings = AppSettings(
        dailyGoal: _prefs!.getInt(_kDailyGoal) ?? 30,
        dailyMinutes: _prefs!.getInt(_kDailyMinutes) ?? 60,
        planDays: _prefs!.getInt(_kPlanDays) ?? 14,
        reminderHour: _prefs!.getInt(_kReminderHour) ?? 19,
        reminderMinute: _prefs!.getInt(_kReminderMinute) ?? 0,
        notificationsEnabled: _prefs!.getBool(_kNotifications) ?? false,
        themeMode: _prefs!.getString(_kThemeMode) ?? 'system',
      );

      await _db.open();
      await _loadAll();
      await notifications.init();

      final hasValidToken =
          _token != null &&
          _token!.isNotEmpty &&
          (_expiresAt == null || _expiresAt!.isAfter(DateTime.now()));
      _locked = !hasValidToken;
      if (!_locked) {
        _api = ApiClient(baseUrl: _serverUrl, token: _token);
        await _refreshNotifications();
        unawaited(refreshHealth());
        unawaited(refreshQuota());
      }
    } catch (error) {
      fatalError = 'Impossible d\'initialiser l\'application : $error';
    } finally {
      _ready = true;
      notifyListeners();
    }
  }

  Future<void> _loadAll() async {
    final rawSources = await _db.readAll(_db.sources);
    final rawSets = await _db.readAll(_db.sets);
    final rawExams = await _db.readAll(_db.exams);
    final rawTasks = await _db.readAll(_db.tasks);
    final rawLogs = await _db.readAll(_db.logs);
    final rawProgress = await _db.readAll(_db.sessions);
    final rawReading = await _db.readAll(_db.readingProgress);

    sources = rawSources.map(SourceDoc.fromMap).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    sets = rawSets.map(StudySet.fromMap).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    exams = rawExams.map(Exam.fromMap).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    tasks = rawTasks.map(PlanTask.fromMap).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    logs = rawLogs.map(StudyLog.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    progressEntries = rawProgress.map(SessionProgress.fromMap).toList();
    readingProgress = rawReading.map(ReadingProgress.fromMap).toList();
    await _migrerExamens();
    await _corrigerPlanningAncien();
  }

  /// Un examen créé avant le planning par sessions n'a ni cours ni créneau :
  /// il reçoit un planning calculé sur les cours de sa matière, avec une part
  /// de l'objectif quotidien.
  Future<void> _migrerExamens() async {
    final legacy = exams.where((exam) => !exam.planifie).toList();
    if (legacy.isEmpty) return;
    final today = dateOnly(DateTime.now());
    final part = (settings.dailyMinutes / legacy.length).round().clamp(15, 240);
    final durees = dureesEstimees;
    final migrated = <Exam>[];
    for (final exam in exams) {
      if (exam.planifie) {
        migrated.add(exam);
        continue;
      }
      final courseIds = [
        for (final source in sources)
          if (source.subject.trim() == exam.subject.trim()) source.id,
      ];
      final start = dateOnly(exam.date).isAfter(today)
          ? today
          : addDays(exam.date, -1);
      final base = exam.copyWith(
        startDate: start,
        courseIds: courseIds,
        dailyMinutes: part,
        planifie: true,
      );
      final planned = courseIds.isEmpty
          ? base
          : ExamScheduler.genererPlan(base, dureesCours: durees);
      await _db.put(_db.exams, planned.id, planned.toMap());
      migrated.add(planned);
    }
    exams = migrated..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Une ancienne version cochait toutes les répétitions futures d'un cours
  /// dès qu'il était lu une fois : on remet les séances à venir au propre.
  Future<void> _corrigerPlanningAncien() async {
    final prefs = _prefs;
    if (prefs == null || (prefs.getBool(_kPlanningPasses) ?? false)) return;
    final today = dateOnly(DateTime.now());
    var changed = false;
    final updated = <Exam>[];
    for (final exam in exams) {
      final next = ExamScheduler.reinitialiserFutur(exam, aujourdHui: today);
      if (!identical(next, exam)) {
        await _db.put(_db.exams, next.id, next.toMap());
        changed = true;
      }
      updated.add(next);
    }
    if (changed) {
      exams = updated..sort((a, b) => a.date.compareTo(b.date));
    }
    await prefs.setBool(_kPlanningPasses, true);
  }

  Future<void> refreshData() async {
    await _loadAll();
    notifyListeners();
  }

  Future<void> refreshHealth() async {
    if (_api == null) return;
    try {
      health = await _api!.health();
      lastServerError = null;
    } on ApiException catch (error) {
      lastServerError = error.message;
    } catch (_) {
      lastServerError = 'Serveur injoignable.';
    }
    notifyListeners();
  }

  /// Le quota est perdu au redémarrage du serveur (compteur en mémoire) :
  /// l'affichage reste donc indicatif.
  Future<void> refreshQuota() async {
    final api = _api;
    if (api == null) return;
    try {
      quota = await api.quota();
      notifyListeners();
    } catch (_) {
      // Un échec réseau ne doit pas gêner l'utilisation de l'app.
    }
  }

  void noteQuota(QuotaInfo? info) {
    if (info == null) return;
    quota = info;
    notifyListeners();
  }

  Future<HealthInfo> testServer(String url) async {
    final client = ApiClient(baseUrl: AppConfig.normalizeServerUrl(url));
    try {
      return await client.health();
    } finally {
      client.close();
    }
  }

  Future<void> unlock(String code, String url) async {
    _busy = true;
    _serverUrl = AppConfig.normalizeServerUrl(url);
    notifyListeners();
    final unauthClient = ApiClient(baseUrl: _serverUrl);
    try {
      final result = await unauthClient.auth(code);
      _token = result.token;
      _expiresAt = result.expiresAt;
      _api?.close();
      _api = ApiClient(baseUrl: _serverUrl, token: result.token);
      _locked = false;
      await _prefs?.setString(_kServerUrl, _serverUrl);
      await _prefs?.setString(_kToken, result.token);
      await _prefs?.setInt(
        _kTokenExpiry,
        result.expiresAt.millisecondsSinceEpoch ~/ 1000,
      );
      await _loadAll();
      await _refreshNotifications();
      unawaited(refreshHealth());
      unawaited(refreshQuota());
    } finally {
      unauthClient.close();
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> lock() async {
    _token = null;
    _expiresAt = null;
    _locked = true;
    _api?.close();
    _api = null;
    await _prefs?.remove(_kToken);
    await _prefs?.remove(_kTokenExpiry);
    await notifications.cancelDaily();
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    final normalized = AppConfig.normalizeServerUrl(url);
    if (normalized == _serverUrl) return;
    _serverUrl = normalized;
    await _prefs?.setString(_kServerUrl, normalized);
    if (!_locked) {
      await lock();
    }
    notifyListeners();
  }

  Future<void> _persistSettings() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setInt(_kDailyGoal, settings.dailyGoal);
    await prefs.setInt(_kDailyMinutes, settings.dailyMinutes);
    await prefs.setInt(_kPlanDays, settings.planDays);
    await prefs.setInt(_kReminderHour, settings.reminderHour);
    await prefs.setInt(_kReminderMinute, settings.reminderMinute);
    await prefs.setBool(_kNotifications, settings.notificationsEnabled);
    await prefs.setString(_kThemeMode, settings.themeMode);
  }

  Future<void> updateThemeMode(String mode) async {
    if (mode != 'system' && mode != 'light' && mode != 'dark') return;
    settings = settings.copyWith(themeMode: mode);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateDailyGoal(int value) async {
    settings = settings.copyWith(dailyGoal: value.clamp(5, 200));
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateDailyMinutes(int value) async {
    settings = settings.copyWith(dailyMinutes: value.clamp(15, 240));
    await _persistSettings();
    await regeneratePlan();
  }

  Future<void> updatePlanDays(int value) async {
    settings = settings.copyWith(planDays: value.clamp(7, 60));
    await _persistSettings();
    await regeneratePlan();
  }

  Future<void> updateReminderTime(TimeOfDay time) async {
    settings = settings.copyWith(
      reminderHour: time.hour,
      reminderMinute: time.minute,
    );
    await _persistSettings();
    await _refreshNotifications();
    notifyListeners();
  }

  Future<bool> setNotificationsEnabled(bool enabled) async {
    if (enabled) {
      final granted = await notifications.requestPermission();
      if (!granted) return false;
    }
    settings = settings.copyWith(notificationsEnabled: enabled);
    await _persistSettings();
    await _refreshNotifications();
    notifyListeners();
    return true;
  }

  Future<void> refreshReminders() async {
    await _refreshNotifications();
  }

  Future<void> _refreshNotifications() async {
    if (_locked) return;
    final due = dueCount;
    final todayTaskCount = tasksForDay(
      DateTime.now(),
    ).where((task) => !task.done).length;
    final parts = <String>[];
    if (due > 0) parts.add('$due carte${due > 1 ? 's' : ''} à revoir');
    if (todayTaskCount > 0) {
      parts.add(
        '$todayTaskCount étape${todayTaskCount > 1 ? 's' : ''} au programme',
      );
    }
    final body = parts.isEmpty
        ? 'Un petit passage pour entretenir ta mémoire ?'
        : parts.join(' · ');
    await notifications.scheduleDaily(
      time: TimeOfDay(
        hour: settings.reminderHour,
        minute: settings.reminderMinute,
      ),
      body: body,
      enabled: settings.notificationsEnabled,
    );
    await notifications.syncExams(
      exams,
      actif: settings.notificationsEnabled,
      titresCours: {for (final source in sources) source.id: source.title},
    );
  }

  SourceDoc? sourceById(String? id) {
    if (id == null) return null;
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  List<StudySet> setsForSource(String sourceId) =>
      sets.where((set) => set.sourceId == sourceId).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  List<StudySet> setsOfKind(StudyKind kind) =>
      sets.where((set) => set.kind == kind).toList();

  List<String> get subjects {
    final values = <String>{
      ...sources.map((source) => source.subject),
      ...sets.map((set) => set.subject),
    }.where((value) => value.trim().isNotEmpty).toList();
    values.sort();
    return values;
  }

  /// Matières réellement présentes dans les cours importés : un examen ne
  /// peut être programmé que sur l'une d'elles.
  List<String> get courseSubjects {
    final values = <String>{
      for (final source in sources)
        if (source.subject.trim().isNotEmpty) source.subject.trim(),
    }.toList();
    values.sort();
    return values;
  }

  int coursesForSubject(String subject) =>
      sources.where((source) => source.subject.trim() == subject).length;

  List<StudySet> get recentSets => sets
      .where(
        (set) => set.kind != StudyKind.summary && set.kind != StudyKind.fiche,
      )
      .take(6)
      .toList();

  int get dueCount {
    final now = DateTime.now();
    var count = 0;
    for (final set in sets) {
      if (set.kind != StudyKind.flashcards) continue;
      count += set.cards.where((card) => card.isDueAt(now)).length;
    }
    return count;
  }

  List<CardRef> get dueCardRefs {
    final now = DateTime.now();
    final refs = <CardRef>[];
    for (final set in sets.where((set) => set.kind == StudyKind.flashcards)) {
      for (final card in set.cards) {
        if (card.isDueAt(now)) refs.add(CardRef(set, card));
      }
    }
    refs.sort((a, b) => a.card.due.compareTo(b.card.due));
    return refs;
  }

  List<CardRef> dueCardsForSet(String setId) {
    final now = DateTime.now();
    final matches = sets.where((item) => item.id == setId);
    if (matches.isEmpty) return const [];
    final set = matches.first;
    return set.cards
        .where((card) => card.isDueAt(now))
        .map((card) => CardRef(set, card))
        .toList();
  }

  int get totalCards => sets.fold(0, (total, set) => total + set.cards.length);
  int get masteredCards =>
      sets.fold(0, (total, set) => total + set.masteredCards);

  StudyLog? get lastLog => logs.isEmpty ? null : logs.first;

  int get reviewedToday {
    final now = DateTime.now();
    return logs
        .where((log) => isSameDay(log.date, now))
        .fold(0, (total, log) => total + log.total);
  }

  int get correctToday {
    final now = DateTime.now();
    return logs
        .where((log) => isSameDay(log.date, now))
        .fold(0, (total, log) => total + log.correct);
  }

  double get retention7Days {
    final since = DateTime.now().subtract(const Duration(days: 7));
    var total = 0;
    var correct = 0;
    for (final log in logs) {
      if (log.date.isBefore(since)) continue;
      total += log.total;
      correct += log.correct;
    }
    if (total == 0) return 0;
    return correct / total;
  }

  int get streak {
    final days = logs.map((log) => dayKey(log.date)).toSet();
    if (days.isEmpty) return 0;
    var cursor = dateOnly(DateTime.now());
    if (!days.contains(dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (days.contains(dayKey(cursor))) {
      count += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  Exam? get nextExam {
    final today = dateOnly(DateTime.now());
    for (final exam in exams) {
      if (!dateOnly(exam.date).isBefore(today)) return exam;
    }
    return null;
  }

  Exam? examById(String? id) {
    if (id == null) return null;
    for (final exam in exams) {
      if (exam.id == id) return exam;
    }
    return null;
  }

  /// Durée de révision estimée de chaque cours (minutes), à partir de sa
  /// taille. Sert au planning d'examen et à son aperçu.
  Map<String, int> get dureesEstimees => {
        for (final source in sources)
          source.id: ExamScheduler.estimerDureeMinutes(source),
      };

  ReadingProgress? readingFor(String sourceId) {
    for (final progress in readingProgress) {
      if (progress.sourceId == sourceId) return progress;
    }
    return null;
  }

  /// Ajoute du temps d'étude (minutes) au cours et recalcule sa progression :
  /// fraction = temps cumulé / durée estimée du cours. La fraction ne
  /// redescend jamais (les anciennes progressions par pages sont gardées).
  /// Retourne vrai une seule fois, au franchissement de 80 %.
  Future<bool> ajouterTempsEtude(String sourceId, double minutes) async {
    if (minutes <= 0) return false;
    final source = sourceById(sourceId);
    if (source == null) return false;
    final duree = ExamScheduler.estimerDureeMinutes(source).toDouble();
    final existing = readingFor(sourceId);
    final avant = existing?.fraction ?? 0.0;
    final total = (existing?.minutes ?? 0) + minutes;
    final calculee = (total / duree).clamp(0.0, 1.0).toDouble();
    final fraction = calculee > avant ? calculee : avant;
    final updated = ReadingProgress(
      sourceId: sourceId,
      fraction: fraction,
      minutes: total,
      lastPage: existing?.lastPage ?? 0,
      prompted: existing?.prompted ?? false,
      updatedAt: DateTime.now(),
    );
    await _sauverLecture(updated);
    await _crediterEtudeAuxExamens(sourceId, minutes);
    final avantTermine = avant >= ReadingProgress.seuil;
    return !avantTermine &&
        fraction >= ReadingProgress.seuil &&
        !(existing?.prompted ?? false);
  }

  Future<void> _sauverLecture(ReadingProgress updated) async {
    await _db.put(_db.readingProgress, updated.sourceId, updated.toMap());
    readingProgress = [
      updated,
      ...readingProgress.where((item) => item.sourceId != updated.sourceId),
    ];
    notifyListeners();
  }

  Future<void> marquerLectureProposee(String sourceId) async {
    final existing = readingFor(sourceId);
    if (existing == null || existing.prompted) return;
    final updated = existing.copyWith(
      prompted: true,
      updatedAt: DateTime.now(),
    );
    await _db.put(_db.readingProgress, sourceId, updated.toMap());
    readingProgress = [
      updated,
      ...readingProgress.where((item) => item.sourceId != sourceId),
    ];
    notifyListeners();
  }

  Future<bool> marquerCoursLu(String sourceId) async {
    final source = sourceById(sourceId);
    if (source == null) return false;
    final existing = readingFor(sourceId);
    final avant = existing?.fraction ?? 0.0;
    if (avant >= 0.99) return false;
    final duree = ExamScheduler.estimerDureeMinutes(source).toDouble();
    final total = existing?.minutes ?? 0;
    final updated = ReadingProgress(
      sourceId: sourceId,
      fraction: 1.0,
      minutes: total < duree ? duree : total,
      lastPage: existing?.lastPage ?? 0,
      prompted: existing?.prompted ?? false,
      updatedAt: DateTime.now(),
    );
    await _sauverLecture(updated);
    await _terminerPasseDueAuxExamens(sourceId);
    return !(existing?.prompted ?? false);
  }

  /// Chaque minute d'étude est créditée à la passe en cours du cours dans
  /// chaque planning : les répétitions des jours suivants restent à faire.
  Future<void> _crediterEtudeAuxExamens(String courseId, double minutes) async {
    final duree = dureesEstimees[courseId] ?? 20;
    final now = DateTime.now();
    var changed = false;
    final updated = <Exam>[];
    for (final exam in exams) {
      final next = ExamScheduler.crediterEtude(
        exam,
        courseId: courseId,
        minutes: minutes,
        dureeCours: duree,
        aujourdHui: now,
      );
      if (!identical(next, exam)) {
        await _db.put(_db.exams, next.id, next.toMap());
        changed = true;
      }
      updated.add(next);
    }
    if (changed) {
      exams = updated..sort((a, b) => a.date.compareTo(b.date));
      notifyListeners();
    }
  }

  Future<void> _terminerPasseDueAuxExamens(String courseId) async {
    final duree = dureesEstimees[courseId] ?? 20;
    final now = DateTime.now();
    var changed = false;
    final updated = <Exam>[];
    for (final exam in exams) {
      final next = ExamScheduler.terminerPasseDue(
        exam,
        courseId: courseId,
        dureeCours: duree,
        aujourdHui: now,
      );
      if (!identical(next, exam)) {
        await _db.put(_db.exams, next.id, next.toMap());
        changed = true;
      }
      updated.add(next);
    }
    if (changed) {
      exams = updated..sort((a, b) => a.date.compareTo(b.date));
      notifyListeners();
    }
  }

  List<SessionDuJour> sessionsDuJour(DateTime day) {
    final cle = dayKey(day);
    final result = <SessionDuJour>[];
    for (final exam in exams) {
      for (final session in exam.sessions) {
        if (session.date != cle) continue;
        if (sessionsAnnulees.contains(session.statut)) continue;
        if (session.coursActifs.isEmpty) continue;
        result.add(SessionDuJour(exam: exam, session: session));
      }
    }
    result.sort((a, b) {
      final ha = a.session.intervalleMinutes?.$1 ?? 24 * 60;
      final hb = b.session.intervalleMinutes?.$1 ?? 24 * 60;
      final parHeure = ha.compareTo(hb);
      if (parHeure != 0) return parHeure;
      return a.session.numero.compareTo(b.session.numero);
    });
    return result;
  }

  List<PlanTask> tasksForDay(DateTime day) => PlanGenerator.forDay(tasks, day);

  /// Minutes programmées ce jour-là : tâches du planner et sessions de
  /// révision d'examen encore à faire.
  int minutesForDay(DateTime day) {
    final taskMinutes = PlanGenerator.minutesForDay(tasks, day);
    final sessionMinutes = sessionsDuJour(
      day,
    ).where((item) => !item.session.estTerminee).fold(
      0,
      (total, item) => total + item.session.dureeTotaleMinutes,
    );
    return taskMinutes + sessionMinutes;
  }

  List<PlanTask> get todayTasks => tasksForDay(DateTime.now());

  Future<void> addSource(SourceDoc source) async {
    await _db.put(_db.sources, source.id, source.toMap());
    sources = [source, ...sources.where((item) => item.id != source.id)]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await regeneratePlan();
    notifyListeners();
  }

  Future<void> updateSource(SourceDoc source) async {
    await _db.put(_db.sources, source.id, source.toMap());
    sources =
        sources.map((item) => item.id == source.id ? source : item).toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final linked = retagSourceSets(sets, source.id, source.subject);
    var retagged = false;
    for (var index = 0; index < linked.length; index++) {
      if (identical(linked[index], sets[index])) continue;
      await _db.put(_db.sets, linked[index].id, linked[index].toMap());
      retagged = true;
    }
    if (retagged) {
      sets = linked;
      await regeneratePlan();
    }
    notifyListeners();
  }

  /// Les supports recopient la matière du cours à leur création : quand le
  /// cours change de matière, ils doivent suivre pour rester cohérents.
  static List<StudySet> retagSourceSets(
    List<StudySet> sets,
    String sourceId,
    String subject,
  ) {
    return [
      for (final set in sets)
        set.sourceId == sourceId && set.subject != subject
            ? set.copyWith(subject: subject)
            : set,
    ];
  }

  List<SourcePart>? cachedParts(String sourceId) => _partsCache[sourceId];

  Future<List<SourcePart>> loadParts(String sourceId) async {
    final cached = _partsCache[sourceId];
    if (cached != null) return cached;
    final raw = await _db.readByField(_db.sourceParts, 'sourceId', sourceId);
    final parts = raw.map(SourcePart.fromMap).toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    _partsCache[sourceId] = parts;
    return parts;
  }

  Future<void> saveParts(String sourceId, List<SourcePart> parts) async {
    await _db.removeByField(_db.sourceParts, 'sourceId', sourceId);
    for (final part in parts) {
      await _db.put(_db.sourceParts, '$sourceId#${part.index}', {
        'sourceId': sourceId,
        ...part.toMap(),
      });
    }
    _partsCache[sourceId] = parts;
  }

  /// Extrait une seule fois le fichier d'un cours et met en cache son texte
  /// page par page. L'extraction se fait sur l'appareil (sur le web, le
  /// serveur reste en repli) : le fichier n'est jamais envoyé, et les
  /// générations suivantes réutilisent le cache sans rien réextraire.
  Future<PreparedSource> prepareSource(SourceDoc source) async {
    final path = source.filePath;
    if (path == null || !sourceFileExists(path)) {
      throw ApiException(
        0,
        'FICHIER_ABSENT',
        'Le fichier d\'origine n\'est plus disponible sur cet appareil.',
      );
    }
    final filename = source.fileName ?? '${source.title}.${source.origin}';
    final ExtractResult result;
    if (extractionLocaleSupported) {
      result = await extraireLocalement(
        path: path,
        filename: filename,
        origin: source.origin,
      );
    } else {
      final api = _api;
      if (api == null) {
        throw ApiException(
          0,
          'HORS_LIGNE',
          'Connexion requise pour préparer le cours. Ton fichier reste sur l\'appareil.',
        );
      }
      result = await api.extractPath(filename, path);
    }

    await deleteFigures(source.id);
    final figures = <FigureRef>[];
    for (final figure in result.figures) {
      final saved = await saveFigure(
        sourceId: source.id,
        page: figure.page,
        bytes: figure.bytes,
      );
      if (saved != null) {
        figures.add(FigureRef(page: figure.page, caption: figure.caption, path: saved));
      }
    }

    final parts = [
      for (final part in result.usableParts)
        SourcePart(index: part.index, label: part.label, text: part.text),
    ];
    await saveParts(source.id, parts);

    final updated = source.copyWith(
      text: result.text,
      figures: figures,
      partsKind: result.kind.isEmpty ? _kindFor(source.origin) : result.kind,
      partsTotal: parts.length,
      selectedParts: const [],
      updatedAt: DateTime.now(),
    );
    await updateSource(updated);
    return PreparedSource(
      source: updated,
      truncated: result.truncated,
      figures: figures.length,
    );
  }

  Future<void> saveSourceSelection(SourceDoc source, List<int> selected) async {
    final updated = source.copyWith(
      selectedParts: selected,
      updatedAt: DateTime.now(),
    );
    await updateSource(updated);
  }

  static String _kindFor(String origin) {
    if (origin == 'pdf') return 'page';
    if (origin == 'pptx') return 'slide';
    return 'part';
  }

  Future<void> deleteSource(String sourceId) async {
    final relatedSets = sets.where((set) => set.sourceId == sourceId).toList();
    for (final set in relatedSets) {
      await _db.remove(_db.sets, set.id);
      await clearProgress(set.id);
    }
    final relatedTasks = tasks
        .where((task) => relatedSets.any((set) => set.id == task.setId))
        .toList();
    for (final task in relatedTasks) {
      await _db.remove(_db.tasks, task.id);
    }
    tasks.removeWhere((task) => relatedSets.any((set) => set.id == task.setId));
    sets.removeWhere((set) => set.sourceId == sourceId);
    await _db.remove(_db.sources, sourceId);
    await _db.removeByField(_db.sourceParts, 'sourceId', sourceId);
    await _db.remove(_db.readingProgress, sourceId);
    readingProgress.removeWhere((item) => item.sourceId == sourceId);
    _partsCache.remove(sourceId);
    sources.removeWhere((source) => source.id == sourceId);
    await deleteFigures(sourceId);
    await deleteSourceFile(sourceId);
    await _retirerCoursDesExamens(sourceId);
    await regeneratePlan();
    notifyListeners();
  }

  /// Retire un cours supprimé des plannings d'examen qui le contenaient et
  /// recalcule leurs sessions futures.
  Future<void> _retirerCoursDesExamens(String sourceId) async {
    final touched = exams.any(
      (exam) => exam.planifie && exam.courseIds.contains(sourceId),
    );
    if (!touched) return;
    final durees = dureesEstimees;
    final updated = <Exam>[];
    for (final exam in exams) {
      if (!exam.planifie || !exam.courseIds.contains(sourceId)) {
        updated.add(exam);
        continue;
      }
      final base = exam.copyWith(
        courseIds: exam.courseIds.where((id) => id != sourceId).toList(),
      );
      final next = ExamScheduler.genererPlan(base, dureesCours: durees);
      await _db.put(_db.exams, next.id, next.toMap());
      updated.add(next);
    }
    exams = updated..sort((a, b) => a.date.compareTo(b.date));
  }

  Future<void> addSet(StudySet set) async {
    final prepared = set.kind == StudyKind.flashcards &&
            set.cards.length > maxCartesParPaquet
        ? set.copyWith(cards: set.cards.take(maxCartesParPaquet).toList())
        : set;
    await _db.put(_db.sets, prepared.id, prepared.toMap());
    sets = [prepared, ...sets.where((item) => item.id != prepared.id)]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await regeneratePlan();
    notifyListeners();
  }

  /// Ajoute des cartes à un paquet existant dans la limite de
  /// [maxCartesParPaquet] ; retourne le nombre de cartes réellement ajoutées.
  Future<int> ajouterCartesAuPaquet(
    String setId,
    List<FlashcardItem> cartes,
  ) async {
    final index = sets.indexWhere((set) => set.id == setId);
    if (index == -1 || cartes.isEmpty) return 0;
    final set = sets[index];
    if (set.kind != StudyKind.flashcards) return 0;
    final place = maxCartesParPaquet - set.cards.length;
    if (place <= 0) return 0;
    final ajoutees = cartes.take(place).toList();
    final updated = set.copyWith(
      cards: [...set.cards, ...ajoutees],
      updatedAt: DateTime.now(),
    );
    sets[index] = updated;
    await _db.put(_db.sets, updated.id, updated.toMap());
    await regeneratePlan();
    notifyListeners();
    return ajoutees.length;
  }

  Future<void> deleteSet(String setId) async {
    await _db.remove(_db.sets, setId);
    await clearProgress(setId);
    sets.removeWhere((set) => set.id == setId);
    final related = tasks.where((task) => task.setId == setId).toList();
    for (final task in related) {
      await _db.remove(_db.tasks, task.id);
    }
    tasks.removeWhere((task) => task.setId == setId);
    await regeneratePlan();
    notifyListeners();
  }

  Future<void> renameSet(String setId, String title) async {
    final index = sets.indexWhere((set) => set.id == setId);
    if (index == -1) return;
    final updated = sets[index].copyWith(
      title: title,
      updatedAt: DateTime.now(),
    );
    sets[index] = updated;
    await _db.put(_db.sets, updated.id, updated.toMap());
    notifyListeners();
  }

  SessionProgress? progressFor(String setId) {
    for (final progress in progressEntries) {
      if (progress.setId == setId) return progress;
    }
    return null;
  }

  Future<void> saveProgress(SessionProgress progress) async {
    await _db.put(_db.sessions, progress.setId, progress.toMap());
    progressEntries = [
      progress,
      ...progressEntries.where((item) => item.setId != progress.setId),
    ];
    notifyListeners();
  }

  Future<void> clearProgress(String setId) async {
    if (progressFor(setId) == null) return;
    await _db.remove(_db.sessions, setId);
    progressEntries = progressEntries
        .where((item) => item.setId != setId)
        .toList();
    notifyListeners();
  }

  Future<void> gradeCard(String setId, String cardId, ReviewGrade grade) async {
    final setIndex = sets.indexWhere((set) => set.id == setId);
    if (setIndex == -1) return;
    final set = sets[setIndex];
    final cardIndex = set.cards.indexWhere((card) => card.id == cardId);
    if (cardIndex == -1) return;
    final card = SrsScheduler.apply(set.cards[cardIndex], grade);
    final cards = List<FlashcardItem>.from(set.cards);
    cards[cardIndex] = card;
    final updated = set.copyWith(cards: cards, updatedAt: DateTime.now());
    sets[setIndex] = updated;
    await _db.put(_db.sets, updated.id, updated.toMap());
    await _addLog(
      StudyLog(
        id: _uuid.v4(),
        type: 'card',
        date: DateTime.now(),
        total: 1,
        correct: grade == ReviewGrade.again ? 0 : 1,
        subject: updated.subject,
      ),
      notify: false,
    );
    await _autoCompleteTasks(subject: updated.subject);
    notifyListeners();
  }

  /// Enregistre une tentative de QCM. [answered] vaut [total] par défaut ;
  /// une tentative interrompue garde son nombre de questions répondues et ne
  /// peut pas devenir le meilleur score.
  Future<void> recordQuizAttempt(
    String setId,
    int score,
    int total, {
    int? answered,
    bool completed = true,
  }) async {
    final index = sets.indexWhere((set) => set.id == setId);
    if (index == -1) return;
    final done = (answered ?? total).clamp(0, total);
    if (!completed) {
      // Quitter deux fois sans répondre de nouveau ne doit pas empiler
      // des tentatives identiques.
      final last = sets[index].lastAttempt;
      if (last != null &&
          !last.completed &&
          last.answered == done &&
          last.score == score) {
        return;
      }
    }
    final updated = sets[index].copyWith(
      attempts: [
        ...sets[index].attempts,
        QuizAttempt(
          date: DateTime.now(),
          score: score,
          total: total,
          answered: done,
          completed: completed,
        ),
      ],
      updatedAt: DateTime.now(),
    );
    sets[index] = updated;
    await _db.put(_db.sets, updated.id, updated.toMap());
    await _addLog(
      StudyLog(
        id: _uuid.v4(),
        type: 'quiz',
        date: DateTime.now(),
        total: done,
        correct: score,
        subject: updated.subject,
      ),
      notify: false,
    );
    if (completed) {
      await _autoCompleteTasks(subject: updated.subject, quizCompleted: true);
    }
    await _refreshNotifications();
    notifyListeners();
  }

  Future<void> recordExerciseSession(String setId, int total, int known) async {
    final matches = sets.where((item) => item.id == setId);
    if (matches.isEmpty) return;
    final set = matches.first;
    await _addLog(
      StudyLog(
        id: _uuid.v4(),
        type: 'exercise',
        date: DateTime.now(),
        total: total,
        correct: known,
        subject: set.subject,
      ),
    );
  }

  Future<void> _addLog(StudyLog log, {bool notify = true}) async {
    await _db.put(_db.logs, log.id, log.toMap());
    logs = [log, ...logs];
    if (notify) notifyListeners();
  }

  Future<void> finishReviewSession({String? subject}) async {
    if (subject != null) {
      await _autoCompleteTasks(subject: subject, cardSessionFinished: true);
    }
    await _refreshNotifications();
    notifyListeners();
  }

  /// Ajoute ou remplace un examen. Un examen planifié (créé par le
  /// formulaire de planning) reçoit ses sessions de révision tout de suite.
  Future<Exam> addExam(Exam exam) async {
    final prepared = exam.planifie
        ? ExamScheduler.genererPlan(exam, dureesCours: dureesEstimees)
        : exam;
    await _db.put(_db.exams, prepared.id, prepared.toMap());
    exams = [...exams.where((item) => item.id != prepared.id), prepared]
      ..sort((a, b) => a.date.compareTo(b.date));
    await regeneratePlan();
    await notifications.syncExams(
      exams,
      actif: settings.notificationsEnabled,
      titresCours: {for (final source in sources) source.id: source.title},
    );
    notifyListeners();
    return prepared;
  }

  Future<void> deleteExam(String examId) async {
    await notifications.cancelExam(examId);
    await _db.remove(_db.exams, examId);
    exams.removeWhere((exam) => exam.id == examId);
    await regeneratePlan();
    await notifications.syncExams(
      exams,
      actif: settings.notificationsEnabled,
      titresCours: {for (final source in sources) source.id: source.title},
    );
    notifyListeners();
  }

  Future<void> toggleTask(String taskId) async {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return;
    final updated = tasks[index].copyWith(done: !tasks[index].done);
    tasks[index] = updated;
    await _db.put(_db.tasks, updated.id, updated.toMap());
    await _refreshNotifications();
    notifyListeners();
  }

  /// Coche sans intervention de l'utilisateur les tâches du jour que
  /// l'activité vient de réaliser (cartes, session terminée, QCM complet).
  Future<int> _autoCompleteTasks({
    required String subject,
    bool cardSessionFinished = false,
    bool quizCompleted = false,
  }) async {
    if (!_db.isOpen) return 0;
    final now = DateTime.now();
    final updated = TaskCompletion.forActivity(
      tasks: tasks,
      subject: subject,
      now: now,
      cardsReviewedToday: TaskCompletion.reviewedCards(
        logs: logs,
        subject: subject,
        now: now,
      ),
      cardSessionFinished: cardSessionFinished,
      quizCompleted: quizCompleted,
    );
    var changed = 0;
    for (var index = 0; index < updated.length; index++) {
      if (identical(updated[index], tasks[index])) continue;
      await _db.put(_db.tasks, updated[index].id, updated[index].toMap());
      changed += 1;
    }
    if (changed == 0) return 0;
    tasks = updated;
    await _refreshNotifications();
    notifyListeners();
    return changed;
  }

  Future<void> regeneratePlan() async {
    if (!_db.isOpen) return;
    final today = dateOnly(DateTime.now());
    final kept = tasks
        .where((task) => task.done || task.date.isBefore(today))
        .toList();
    final removed = tasks
        .where((task) => !task.done && !task.date.isBefore(today))
        .toList();
    for (final task in removed) {
      await _db.remove(_db.tasks, task.id);
    }
    final generated = PlanGenerator.build(
      sets: sets,
      sources: sources,
      exams: exams,
      settings: settings,
      now: DateTime.now(),
    );
    for (final task in generated) {
      await _db.put(_db.tasks, task.id, task.toMap());
    }
    tasks = [...kept, ...generated]..sort((a, b) => a.date.compareTo(b.date));
    await _refreshNotifications();
    notifyListeners();
  }

  Future<void> importPayload(ImportPayload payload) async {
    for (final source in payload.sources) {
      await _db.put(_db.sources, source.id, source.toMap());
      sources.add(source);
    }
    for (final set in payload.sets) {
      await _db.put(_db.sets, set.id, set.toMap());
      sets.add(set);
    }
    final durees = dureesEstimees;
    for (final exam in payload.exams) {
      final prepared = exam.planifie && exam.courseIds.isNotEmpty
          ? ExamScheduler.genererPlan(exam, dureesCours: durees)
          : exam;
      await _db.put(_db.exams, prepared.id, prepared.toMap());
      exams.add(prepared);
    }
    sources.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    sets.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    exams.sort((a, b) => a.date.compareTo(b.date));
    await _migrerExamens();
    _partsCache.clear();
    await regeneratePlan();
    await notifications.syncExams(
      exams,
      actif: settings.notificationsEnabled,
      titresCours: {for (final source in sources) source.id: source.title},
    );
    notifyListeners();
  }

  Future<void> deleteAllData() async {
    for (final exam in exams) {
      await notifications.cancelExam(exam.id);
    }
    await _db.clearAll();
    _partsCache.clear();
    sources = [];
    sets = [];
    exams = [];
    tasks = [];
    logs = [];
    progressEntries = [];
    readingProgress = [];
    await deleteAllFigures();
    await deleteAllSourceFiles();
    await notifications.cancelDaily();
    await notifications.syncExams(const []);
    notifyListeners();
  }

  @override
  void dispose() {
    _api?.close();
    super.dispose();
  }
}

class PreparedSource {
  const PreparedSource({
    required this.source,
    required this.truncated,
    required this.figures,
  });

  final SourceDoc source;
  final bool truncated;
  final int figures;
}
