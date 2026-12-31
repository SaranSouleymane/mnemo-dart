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
class NotificationService {
  static const int _dailyId = 1001;
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get isAvailable => !kIsWeb;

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
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    if (!isAvailable || !_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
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
      await _plugin.cancel(id: _dailyId);
      if (!enabled) return;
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
        notificationDetails: const NotificationDetails(android: _androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Un rappel non programmé ne doit jamais bloquer l'application.
    }
  }

  Future<void> cancelDaily() async {
    if (!isAvailable || !_ready) return;
    try {
      await _plugin.cancel(id: _dailyId);
    } catch (_) {}
  }

  Future<void> syncExams(List<Exam> exams) async {
    if (!isAvailable || !_ready) return;
    for (final exam in exams) {
      await cancelExam(exam.id);
    }
    final now = DateTime.now();
    for (final exam in exams) {
      if (exam.date.isBefore(dateOnly(now))) continue;
      final dayBefore = DateTime(exam.date.year, exam.date.month, exam.date.day, 18).subtract(const Duration(days: 1));
      if (dayBefore.isAfter(now)) {
        await _scheduleExam(
          id: _examId(exam.id, 0),
          when: dayBefore,
          title: 'Examen demain',
          body: '${exam.title} — ${exam.subject}',
        );
      }
      final morning = DateTime(exam.date.year, exam.date.month, exam.date.day, 7, 30);
      if (morning.isAfter(now)) {
        await _scheduleExam(
          id: _examId(exam.id, 1),
          when: morning,
          title: 'Examen aujourd\'hui',
          body: '${exam.title} — ${exam.subject}',
        );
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
      notificationDetails: const NotificationDetails(android: _androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelExam(String examId) async {
    try {
      await _plugin.cancel(id: _examId(examId, 0));
      await _plugin.cancel(id: _examId(examId, 1));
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

  static const AndroidNotificationDetails _androidDetails = AndroidNotificationDetails(
    'mnemo_rappels',
    'Rappels Memora Prime',
    channelDescription: 'Rappels de révision et examens',
    importance: Importance.high,
    priority: Priority.high,
  );
}
