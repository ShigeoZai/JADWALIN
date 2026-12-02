import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/task_model.dart';
import '../models/schedule_model.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // Koneksi ke alarm native Android.
  static const MethodChannel _focusAlarmChannel = MethodChannel(
    'com.example.jadwalin/focus_alarm',
  );

  static const String _channelId = 'jadwalin_alarm_channel';
  static const String _channelName = 'Pengingat JADWALIN';

  static const int _taskIdBase = 100000000;
  static const int _scheduleIdBase = 600000000;
  static const int _scheduleIdLimit = 700000000;

  static const Duration _lateTolerance = Duration(hours: 1);

  bool _initialized = false;
  bool _notificationPermissionsChecked = false;

  final Set<int> _lateNotificationsShown = {};

  Future<void> initNotification() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(settings);

    final android = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android != null) {
      await android.requestNotificationsPermission();
      await android.requestExactAlarmsPermission();

      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Pengingat jadwal dan tugas belajar JADWALIN',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      await android.createNotificationChannel(channel);
    }

    _initialized = true;
  }

  NotificationDetails get _notificationDetails {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Pengingat jadwal dan tugas belajar JADWALIN',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      category: AndroidNotificationCategory.reminder,
    );

    return const NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );
  }

  Future<void> showInstantNotification({
    required String title,
    required String body,
  }) async {
    await initNotification();

    final id = DateTime.now().millisecondsSinceEpoch % 2000000000;

    await _notificationsPlugin.show(id, title, body, _notificationDetails);
  }

  // -----------------------------------------------------
  // ALARM FOCUS MODE - ALARM ASLI ANDROID
  // -----------------------------------------------------

  Future<void> scheduleFocusAlarm({
    required DateTime dateTime,
    required String title,
    required String body,
  }) async {
    if (!dateTime.isAfter(DateTime.now())) {
      throw Exception('Waktu alarm harus lebih besar dari waktu sekarang.');
    }

    await _focusAlarmChannel.invokeMethod<bool>('scheduleFocusAlarm', {
      'triggerAtMillis': dateTime.millisecondsSinceEpoch,
      'title': title,
      'body': body,
    });
  }

  Future<void> cancelFocusAlarm() async {
    await _focusAlarmChannel.invokeMethod<bool>('cancelFocusAlarm');
  }

  Future<void> stopFocusAlarm() async {
    await _focusAlarmChannel.invokeMethod<bool>('stopFocusAlarm');
  }

  // -----------------------------------------------------
  // PENJADWALAN NOTIFIKASI
  // -----------------------------------------------------

  Future<void> _ensureNotificationPermissions() async {
    if (_notificationPermissionsChecked) return;

    final android = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android != null) {
      final notificationsAllowed = await android.areNotificationsEnabled();
      if (notificationsAllowed != true) {
        throw Exception(
          'Izin notifikasi belum diberikan. Aktifkan notifikasi JADWALIN.',
        );
      }

      final exactAlarmAllowed = await android.canScheduleExactNotifications();
      if (exactAlarmAllowed != true) {
        throw Exception(
          'Izin alarm presisi belum aktif. Aktifkan Alarms & reminders.',
        );
      }
    }

    // Status izin cukup diperiksa sekali selama sesi aplikasi berjalan.
    _notificationPermissionsChecked = true;
  }

  Future<bool> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDateTime,
  }) async {
    if (!scheduledDateTime.isAfter(DateTime.now())) {
      return false;
    }

    await initNotification();
    await _ensureNotificationPermissions();

    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledDateTime, tz.local),
      _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );

    return true;
  }

  Future<void> cancelNotification(int id) async {
    await _notificationsPlugin.cancel(id);
  }

  Future<void> cancelAllNotifications() async {
    await _notificationsPlugin.cancelAll();
  }

  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    return _notificationsPlugin.pendingNotificationRequests();
  }

  // -----------------------------------------------------
  // NOTIFIKASI TUGAS / PR
  // -----------------------------------------------------

  int _stableHash(String value) {
    var hash = 0x811c9dc5;

    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }

    return hash;
  }

  int _taskNotificationId(String taskId, int index) {
    final hash = _stableHash(taskId) % 100000000;
    return _taskIdBase + (hash * 4) + index;
  }

  Future<void> cancelTaskReminders(String taskId) async {
    if (taskId.isEmpty) return;

    for (var i = 0; i < 4; i++) {
      await cancelNotification(_taskNotificationId(taskId, i));
    }
  }

  Future<void> scheduleTaskReminders(TaskModel task) async {
    if (task.id.isEmpty || task.isCompleted) return;

    await initNotification();

    final now = DateTime.now();
    final deadline = task.deadline;

    if (!deadline.isAfter(now)) {
      await cancelTaskReminders(task.id);
      return;
    }

    final reminders = <Map<String, dynamic>>[
      {'duration': const Duration(days: 1), 'label': 'H-1'},
      {'duration': const Duration(hours: 12), 'label': 'H-12 jam'},
      {'duration': const Duration(hours: 6), 'label': 'H-6 jam'},
      {'duration': const Duration(minutes: 30), 'label': 'H-30 menit'},
    ];

    for (var i = 0; i < reminders.length; i++) {
      final reminder = reminders[i];

      final Duration duration = reminder['duration'];
      final String label = reminder['label'];

      final triggerTime = deadline.subtract(duration);
      final difference = now.difference(triggerTime);

      final notificationId = _taskNotificationId(task.id, i);

      try {
        if (!triggerTime.isAfter(now)) {
          // Hapus pengingat lama hanya untuk waktu yang sudah terlewat.
          await cancelNotification(notificationId);

          if (difference <= _lateTolerance) {
            await showInstantNotification(
              title: 'Pengingat Tugas: ${task.title}',
              body:
                  'Pengingat $label untuk tugas ${task.title}. '
                  'Deadline: ${_formatDateTime(deadline)}.',
            );
          }

          continue;
        }

        await scheduleNotification(
          id: notificationId,
          title: 'Pengingat Tugas: ${task.title}',
          body:
              'Tugas ${task.title} (${task.subject}) '
              'memiliki deadline $label lagi. '
              'Deadline: ${_formatDateTime(deadline)}.',
          scheduledDateTime: triggerTime,
        );
      } catch (e) {
        debugPrint('Gagal menjadwalkan pengingat tugas: $e');
      }
    }
  }

  // -----------------------------------------------------
  // NOTIFIKASI RINGKASAN JADWAL
  // -----------------------------------------------------

  int _dateCode(DateTime date) {
    return date.year * 10000 + date.month * 100 + date.day;
  }

  int _scheduleNotificationId(DateTime date, int type) {
    return _scheduleIdBase + (_dateCode(date) * 2) + type;
  }


  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }


  String _formatDateTime(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;

    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day/$month/$year pukul $hour:$minute';
  }

  Future<void> _clearScheduleNotifications() async {
    final pending = await getPendingNotifications();

    for (final notification in pending) {
      if (notification.id >= _scheduleIdBase &&
          notification.id < _scheduleIdLimit) {
        await cancelNotification(notification.id);
      }
    }
  }

  Future<void> syncScheduleNotifications(List<ScheduleModel> schedules) async {
    await initNotification();

    await _clearScheduleNotifications();

    if (schedules.isEmpty) return;

    final today = _dateOnly(DateTime.now());

    for (var dayOffset = 0; dayOffset <= 30; dayOffset++) {
      final targetDate = today.add(Duration(days: dayOffset));

      final dailySchedules =
          schedules.where((schedule) => schedule.occursOn(targetDate)).toList()
            ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

      if (dailySchedules.isEmpty) continue;

      final scheduleLines = dailySchedules.map((schedule) {
        return '${schedule.startTime} - ${schedule.endTime} '
            '${schedule.subject}'
            '${schedule.roomOrLocation.isNotEmpty ? ' (${schedule.roomOrLocation})' : ''}';
      }).toList();

      final scheduleText = scheduleLines.join('\n');

      final reminderTomorrow = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
      ).subtract(const Duration(days: 1)).add(const Duration(hours: 19));

      final reminderToday = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        6,
      );

      final tomorrowId = _scheduleNotificationId(targetDate, 0);
      final todayId = _scheduleNotificationId(targetDate, 1);

      await _scheduleOrShowLate(
        id: tomorrowId,
        title: 'Pengingat Jadwal Besok',
        body: 'Besok kamu memiliki jadwal:\n$scheduleText',
        triggerTime: reminderTomorrow,
      );

      await _scheduleOrShowLate(
        id: todayId,
        title: 'Jadwal Belajar Hari Ini',
        body: 'Berikut jadwal belajarmu hari ini:\n$scheduleText',
        triggerTime: reminderToday,
      );
    }
  }

  Future<void> _scheduleOrShowLate({
    required int id,
    required String title,
    required String body,
    required DateTime triggerTime,
  }) async {
    final now = DateTime.now();

    if (triggerTime.isAfter(now)) {
      try {
        await scheduleNotification(
          id: id,
          title: title,
          body: body,
          scheduledDateTime: triggerTime,
        );
      } catch (e) {
        debugPrint('Gagal menjadwalkan notifikasi jadwal: $e');
      }

      return;
    }

    final difference = now.difference(triggerTime);

    if (difference <= _lateTolerance && !_lateNotificationsShown.contains(id)) {
      _lateNotificationsShown.add(id);

      try {
        await showInstantNotification(title: title, body: body);
      } catch (e) {
        debugPrint('Gagal mengirim notifikasi jadwal terlambat: $e');
      }
    }
  }
}
