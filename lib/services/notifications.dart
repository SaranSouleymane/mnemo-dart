import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/common.dart';
import '../models/planning.dart';

/// Rappels locaux (aucun serveur de notifications).
///
/// Sur le web, les notifications ne sont pas fiables : le service ne fait rien.
/// Sur Android, l'utilisateur doit autoriser les notifications (Android 13+).
/// Sur Windows, le système ne répète pas les rappels programmés : le rappel
/// quotidien est posé jour par jour puis reposé à chaque lancement ou
/// changement de réglage. De plus, un toast programmé par l'application n'est
/// livré par Windows que si l'application est fermée à l'heure dite : des
/// minuteurs internes affichent donc chaque rappel à l'heure quand
/// l'application tourne, et retirent l'entrée programmée correspondante pour
/// éviter un doublon ; cette entrée reste utile application fermée.
class NotificationService {
  static const int _dailyId = 1001;
  static const int _dailyDaysWindows = 14;
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  AndroidScheduleMode _androidMode = AndroidScheduleMode.inexactAllowWhileIdle;
  Timer? _timerDailyWindows;
  DateTime? _cibleDailyWindows;
  bool _dailyActifWindows = false;
  final Map<int, Timer> _timersExamsWindows = {};

  bool get isAvailable => !kIsWeb;

  static bool get _estAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _estWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Future<void> init() async {
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        // Le fuseau par défaut suffit si la plateforme ne répond pas.
      }
      final settings = InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        windows: _estWindows ? _windowsInit : null,
      );
      final ok = await _plugin.initialize(settings: settings);
      _ready = ok ?? true;
      await _refreshExactAlarm();
    } catch (_) {
      _ready = false;
    }
  }

  /// Alarmes exactes (Android 12+) si l'utilisateur les a autorisées ; sinon
  /// le système peut décaler le rappel d'environ une heure.
  Future<void> _refreshExactAlarm() async {
    if (!_estAndroid || !_ready) return;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final exact = await android?.canScheduleExactNotifications();
      _androidMode = (exact ?? false)
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {
      _androidMode = AndroidScheduleMode.inexactAllowWhileIdle;
    }
  }

  /// Demande l'autorisation d'afficher des notifications.
  ///
  /// Android 13+ exige un accord explicite ; sur les autres plateformes,
  /// l'initialisation du service suffit.
  Future<bool> requestPermission() async {
    if (!isAvailable || !_ready) return false;
    if (!_estAndroid) return true;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission() ??
          await android?.areNotificationsEnabled() ??
          false;
      if (granted) {
        // Les rappels d'examen (veille 18:00, jour J 7:30) doivent tomber à
        // l'heure : on demande aussi le droit aux alarmes exactes. Refusé,
        // les rappels restent programmés avec le mode tolérant.
        try {
          if (await android?.canScheduleExactNotifications() == false) {
            await android?.requestExactAlarmsPermission();
          }
        } catch (_) {}
        await _refreshExactAlarm();
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<void> scheduleDaily({
    required TimeOfDay time,
    required String body,
    required bool enabled,
  }) async {
    if (!isAvailable || !_ready) return;
    try {
      await cancelDaily();
      if (!enabled) return;
      if (_estWindows) {
        await _programmerDailyWindows(time, body);
        _armerDailyWindows(time, body);
        return;
      }
      await _refreshExactAlarm();
      final now = tz.TZDateTime.now(tz.local);
      var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, time.hour, time.minute);
      if (!next.isAfter(now)) {
        next = next.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id: _dailyId,
        title: 'Memora Prime — c\'est l\'heure',
        body: body,
        scheduledDate: next,
        notificationDetails: _details,
        androidScheduleMode: _androidMode,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Un rappel non programmé ne doit jamais bloquer l'application.
    }
  }

  /// Programme 14 jours de rappel (entrées programmées, livrées app fermée).
  /// [premierJour] vaut 1 juste après le toast du minuteur interne : on repart
  /// de demain pour ne pas replacer le créneau du jour même.
  Future<void> _programmerDailyWindows(TimeOfDay time, String body, {int premierJour = 0}) async {
    final now = DateTime.now();
    for (var i = 0; i < _dailyDaysWindows; i++) {
      final decalage = premierJour + i;
      var jour = DateTime(now.year, now.month, now.day + decalage, time.hour, time.minute);
      if (!jour.isAfter(now)) {
        jour = DateTime(now.year, now.month, now.day + decalage + 1, time.hour, time.minute);
      }
      await _plugin.zonedSchedule(
        id: _dailyId + i,
        title: 'Memora Prime — c\'est l\'heure',
        body: body,
        scheduledDate: tz.TZDateTime.from(jour, tz.local),
        notificationDetails: _details,
        androidScheduleMode: _androidMode,
      );
    }
  }

  Future<void> cancelDaily() async {
    _annulerDailyWindows();
    if (!isAvailable || !_ready) return;
    try {
      for (var i = 0; i < _dailyDaysWindows; i++) {
        await _plugin.cancel(id: _dailyId + i);
      }
    } catch (_) {}
  }

  void _annulerDailyWindows() {
    _dailyActifWindows = false;
    _timerDailyWindows?.cancel();
    _timerDailyWindows = null;
    _cibleDailyWindows = null;
  }

  void _armerDailyWindows(TimeOfDay time, String body, {DateTime? cible}) {
    _timerDailyWindows?.cancel();
    final now = DateTime.now();
    var c = cible ?? DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (cible == null && !c.isAfter(now)) {
      c = c.add(const Duration(days: 1));
    }
    _cibleDailyWindows = c;
    _dailyActifWindows = true;
    final delai = c.difference(now) - const Duration(milliseconds: 400);
    _timerDailyWindows = Timer(delai.isNegative ? Duration.zero : delai, () async {
      if (!_dailyActifWindows) return;
      final vise = _cibleDailyWindows ?? c;
      final trop = DateTime.now().difference(vise) > const Duration(minutes: 5);
      try {
        await cancelDaily();
        if (!trop) {
          await _plugin.show(
            id: _dailyId,
            title: 'Memora Prime — c\'est l\'heure',
            body: body,
            notificationDetails: _details,
          );
        }
      } catch (_) {}
      if (_dailyActifWindows) return;
      await _programmerDailyWindows(time, body, premierJour: 1);
      // Ré-armure sur le lendemain du créneau qui vient de sonner : recalculer
      // « aujourd'hui » donnerait une cible encore dans le futur de quelques
      // centièmes de seconde et un second affichage immédiat.
      _armerDailyWindows(
        time,
        body,
        cible: DateTime(vise.year, vise.month, vise.day + 1, time.hour, time.minute),
      );
    });
  }

  void _annulerTimersExamWindows() {
    for (final timer in _timersExamsWindows.values) {
      timer.cancel();
    }
    _timersExamsWindows.clear();
  }

  void _armerExamWindows(int id, DateTime when, String title, String body) {
    _timersExamsWindows[id]?.cancel();
    final delai = when.difference(DateTime.now()) - const Duration(milliseconds: 400);
    _timersExamsWindows[id] = Timer(delai.isNegative ? Duration.zero : delai, () async {
      _timersExamsWindows.remove(id);
      if (DateTime.now().difference(when) > const Duration(minutes: 5)) return;
      try {
        await _plugin.cancel(id: id);
        await _plugin.show(id: id, title: title, body: body, notificationDetails: _details);
      } catch (_) {}
    });
  }

  /// Programme les rappels des examens à venir : veille à 18:00, jour J à
  /// 7:30 et, pour chaque session de révision des 14 prochains jours, un
  /// rappel à l'heure de début prévue. Avec [actif] à faux, seuls les rappels
  /// existants sont retirés.
  Future<void> syncExams(
    List<Exam> exams, {
    bool actif = true,
    Map<String, String> titresCours = const {},
  }) async {
    if (!isAvailable || !_ready) return;
    for (final exam in exams) {
      await cancelExam(exam.id);
    }
    _annulerTimersExamWindows();
    if (!actif) return;
    await _refreshExactAlarm();
    final now = DateTime.now();
    final aujourdHui = dateOnly(now);
    final horizon = addDays(aujourdHui, 14);
    for (final exam in exams) {
      try {
        if (exam.date.isBefore(aujourdHui)) continue;
        final dayBefore = DateTime(exam.date.year, exam.date.month, exam.date.day, 18).subtract(const Duration(days: 1));
        if (dayBefore.isAfter(now)) {
          await _scheduleExam(
            id: _examId(exam.id, 0),
            when: dayBefore,
            title: 'Examen demain',
            body: '${exam.title} — ${exam.subject}',
          );
          if (_estWindows) {
            _armerExamWindows(_examId(exam.id, 0), dayBefore, 'Examen demain', '${exam.title} — ${exam.subject}');
          }
        }
        final morning = DateTime(exam.date.year, exam.date.month, exam.date.day, 7, 30);
        if (morning.isAfter(now)) {
          await _scheduleExam(
            id: _examId(exam.id, 1),
            when: morning,
            title: 'Examen aujourd\'hui',
            body: '${exam.title} — ${exam.subject}',
          );
          if (_estWindows) {
            _armerExamWindows(_examId(exam.id, 1), morning, 'Examen aujourd\'hui', '${exam.title} — ${exam.subject}');
          }
        }
        final sessions = <(DateTime, SessionRevision)>[];
        for (final session in exam.sessions) {
          if (session.statut == 'annule' || session.statut == 'annulee') continue;
          if (session.estTerminee) continue;
          final jour = DateTime.tryParse(session.date);
          final intervalle = session.intervalleMinutes;
          if (jour == null || intervalle == null) continue;
          if (jour.isAfter(horizon)) continue;
          final debut = DateTime(
            jour.year,
            jour.month,
            jour.day,
            intervalle.$1 ~/ 60,
            intervalle.$1 % 60,
          );
          if (!debut.isAfter(now)) continue;
          sessions.add((debut, session));
        }
        sessions.sort((a, b) => a.$1.compareTo(b.$1));
        var slot = 0;
        for (final (debut, session) in sessions) {
          if (slot >= _sessionSlots) break;
          final noms = <String>[];
          for (final cours in session.coursActifs) {
            final titre = titresCours[cours.courseId]?.trim() ?? '';
            if (titre.isNotEmpty && !noms.contains(titre)) noms.add(titre);
            if (noms.length >= 2) break;
          }
          final body = [
            '${exam.title} — ${session.nom} (${session.intervalle})',
            if (noms.isNotEmpty) noms.join(', '),
          ].join(' · ');
          const titre = 'C\'est l\'heure de réviser';
          final id = _examSessionId(exam.id, slot);
          slot++;
          await _scheduleExam(id: id, when: debut, title: titre, body: body);
          if (_estWindows) {
            _armerExamWindows(id, debut, titre, body);
          }
        }
      } catch (_) {
        // Un examen dont le rappel échoue ne doit pas empêcher les autres.
      }
    }
  }

  Future<void> _scheduleExam({
    required int id,
    required DateTime when,
    required String title,
    required String body,
  }) async {
    final scheduled = tz.TZDateTime.from(when, tz.local);
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: _details,
      androidScheduleMode: _androidMode,
    );
  }

  Future<void> cancelExam(String examId) async {
    _timersExamsWindows.remove(_examId(examId, 0))?.cancel();
    _timersExamsWindows.remove(_examId(examId, 1))?.cancel();
    try {
      await _plugin.cancel(id: _examId(examId, 0));
      await _plugin.cancel(id: _examId(examId, 1));
      for (var slot = 0; slot < _sessionSlots; slot++) {
        _timersExamsWindows.remove(_examSessionId(examId, slot))?.cancel();
        await _plugin.cancel(id: _examSessionId(examId, slot));
      }
    } catch (_) {}
  }

  static int _stableHash(String value) {
    var hash = 0;
    for (final unit in value.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }

  static int _examId(String examId, int slot) => 20000 + (_stableHash(examId) % 90000) * 2 + slot;

  static const int _sessionSlots = 64;

  static int _examSessionId(String examId, int slot) =>
      500000 + (_stableHash(examId) % 10000000) * _sessionSlots + slot;

  static const AndroidNotificationDetails _androidDetails = AndroidNotificationDetails(
    'mnemo_rappels',
    'Rappels Memora Prime',
    channelDescription: 'Rappels de révision et examens',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const WindowsNotificationDetails _windowsDetails = WindowsNotificationDetails(
    duration: WindowsNotificationDuration.long,
  );

  static const NotificationDetails _details = NotificationDetails(
    android: _androidDetails,
    windows: _windowsDetails,
  );

  static const WindowsInitializationSettings _windowsInit = WindowsInitializationSettings(
    appName: 'Memora Prime',
    appUserModelId: 'Souleymane.MemoraPrime',
    guid: '7f3c6a2e-9b41-4d8e-a5c2-1f0e6b7d9a34',
  );
}
