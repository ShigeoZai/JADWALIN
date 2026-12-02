import 'dart:async';

import 'package:flutter/foundation.dart';


import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/task_model.dart';
import '../models/schedule_model.dart';
import 'notification_service.dart';

class FirestoreService {
  // Inisialisasi Firestore dibuat lazy agar service aman dibuat pada widget preview/test
  // sebelum Firebase diinisialisasi. Instance tetap singleton dari Firebase SDK.
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  CollectionReference<Map<String, dynamic>> get _schedulesRef =>
      _db.collection('users').doc(uid).collection('schedules');

  CollectionReference<Map<String, dynamic>> get _tasksRef =>
      _db.collection('users').doc(uid).collection('tasks');

  // Referensi AI Chat.
  CollectionReference<Map<String, dynamic>> get _chatsRef =>
      _db.collection('users').doc(uid).collection('ai_chats');

  CollectionReference<Map<String, dynamic>> _messagesRef(String chatId) =>
      _chatsRef.doc(chatId).collection('messages');

  final NotificationService _notificationService = NotificationService();

  // Proses notifikasi tidak perlu menahan navigasi atau penyimpanan data UI.
  void _runSafelyInBackground(Future<void> operation, String label) {
    unawaited(
      operation.catchError((Object error, StackTrace stackTrace) {
        debugPrint('$label: $error');
      }),
    );
  }

  Future<void> _refreshTaskReminders(String taskId) async {
    if (uid.isEmpty || taskId.isEmpty) return;

    final snapshot = await _tasksRef.doc(taskId).get();
    if (!snapshot.exists) {
      await _notificationService.cancelTaskReminders(taskId);
      return;
    }

    final task = TaskModel.fromFirestore(snapshot.id, snapshot.data()!);
    if (task.isCompleted) {
      await _notificationService.cancelTaskReminders(taskId);
    } else {
      await _notificationService.scheduleTaskReminders(task);
    }
  }

  // -----------------------------------------------------
  // SINKRONISASI NOTIFIKASI JADWAL
  // -----------------------------------------------------

  Future<void> _refreshScheduleNotifications() async {
    if (uid.isEmpty) return;

    try {
      final snapshot = await _schedulesRef.get();

      final schedules = snapshot.docs
          .map((doc) => ScheduleModel.fromFirestore(doc.id, doc.data()))
          .toList();

      await _notificationService.syncScheduleNotifications(schedules);
    } catch (e) {
      debugPrint('Gagal memperbarui notifikasi jadwal: $e');
    }
  }

  // -----------------------------------------------------
  // JADWAL
  // -----------------------------------------------------

  Stream<List<ScheduleModel>> streamAllSchedules() {
    if (uid.isEmpty) return Stream.value([]);

    return _schedulesRef.snapshots().map(
          (snapshot) => snapshot.docs
          .map((doc) => ScheduleModel.fromFirestore(doc.id, doc.data()))
          .toList(),
    );
  }

  Stream<List<ScheduleModel>> streamTodaySchedules() {
    return streamAllSchedules().map((all) {
      final today = DateTime.now();

      final list = all.where((s) => s.occursOn(today)).toList()
        ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

      return list;
    });
  }

  Future<void> addSchedule(ScheduleModel schedule) async {
    if (uid.isEmpty) return;

    await _schedulesRef.add(schedule.toMap());

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
  }

  Future<void> updateSchedule(ScheduleModel schedule) async {
    if (uid.isEmpty || schedule.id.isEmpty) return;

    await _schedulesRef.doc(schedule.id).update(schedule.toMap());

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
  }

  Future<void> deleteSchedule(String scheduleId) async {
    if (uid.isEmpty || scheduleId.isEmpty) return;

    await _schedulesRef.doc(scheduleId).delete();

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
  }


  /// Menghapus kemunculan jadwal pada rentang tanggal tanpa menghilangkan
  /// pola pengulangan di luar rentang tersebut.
  ///
  /// Jadwal sekali jalan yang berada di rentang akan dihapus permanen.
  /// Jadwal berulang diberi tanggal pengecualian agar kemunculan berikutnya
  /// tetap berjalan seperti biasa.
  Future<int> deleteScheduleOccurrences({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (uid.isEmpty) return 0;

    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    if (end.isBefore(start)) {
      throw ArgumentError('Tanggal akhir tidak boleh sebelum tanggal awal.');
    }

    final snapshot = await _schedulesRef.get();
    WriteBatch batch = _db.batch();
    var operationCount = 0;
    var deletedOccurrences = 0;

    for (final doc in snapshot.docs) {
      final schedule = ScheduleModel.fromFirestore(doc.id, doc.data());
      final occurrences = <String>[];

      for (var day = start;
          !day.isAfter(end);
          day = day.add(const Duration(days: 1))) {
        if (schedule.occursOn(day)) {
          final key = '${day.year.toString().padLeft(4, '0')}-'
              '${day.month.toString().padLeft(2, '0')}-'
              '${day.day.toString().padLeft(2, '0')}';
          occurrences.add(key);
        }
      }

      if (occurrences.isEmpty) continue;
      deletedOccurrences += occurrences.length;

      if (schedule.repeatType == RepeatType.once) {
        batch.delete(doc.reference);
        operationCount++;
      } else {
        final exclusions = <String>{
          ...schedule.excludedDates,
          ...occurrences,
        }.toList()
          ..sort();
        batch.update(doc.reference, {'excludedDates': exclusions});
        operationCount++;
      }

      // Commit bertahap untuk menghindari batas maksimum operasi batch.
      if (operationCount >= 400) {
        await batch.commit();
        batch = _db.batch();
        operationCount = 0;
      }
    }

    if (operationCount > 0) {
      await batch.commit();
    }

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );

    return deletedOccurrences;
  }

  /// Menghapus definisi jadwal yang dipilih secara manual.
  Future<int> deleteSchedulesByIds(Iterable<String> scheduleIds) async {
    if (uid.isEmpty) return 0;

    final ids = scheduleIds.where((id) => id.trim().isNotEmpty).toSet().toList();
    if (ids.isEmpty) return 0;

    var deleted = 0;
    for (var i = 0; i < ids.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < ids.length) ? i + 400 : ids.length;
      for (final id in ids.sublist(i, end)) {
        batch.delete(_schedulesRef.doc(id));
      }
      await batch.commit();
      deleted += end - i;
    }

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
    return deleted;
  }

  /// Menghapus seluruh definisi jadwal milik pengguna.
  Future<int> deleteAllSchedules() async {
    if (uid.isEmpty) return 0;

    final snapshot = await _schedulesRef.get();
    var deleted = 0;

    for (var i = 0; i < snapshot.docs.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < snapshot.docs.length)
          ? i + 400
          : snapshot.docs.length;
      for (final doc in snapshot.docs.sublist(i, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      deleted += end - i;
    }

    _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
    return deleted;
  }

  // -----------------------------------------------------
  // TUGAS / PR
  // -----------------------------------------------------

  Stream<List<TaskModel>> streamTasks() {
    if (uid.isEmpty) return Stream.value([]);

    return _tasksRef
        .orderBy('deadline')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
          .map((doc) => TaskModel.fromFirestore(doc.id, doc.data()))
          .toList(),
    );
  }

  // Menambahkan tugas baru.
  Future<void> addTask(TaskModel task) async {
    if (uid.isEmpty) return;

    // Buat ID dokumen terlebih dahulu agar bisa digunakan
    // sebagai identitas notifikasi.
    final taskRef = _tasksRef.doc();

    await taskRef.set(task.toMap());

    final savedTask = TaskModel(
      id: taskRef.id,
      title: task.title,
      subject: task.subject,
      deadline: task.deadline,
      priority: task.priority,
      status: task.status,
    );

    _runSafelyInBackground(
      _notificationService.scheduleTaskReminders(savedTask),
      'Gagal membuat notifikasi tugas',
    );
  }

  // Memperbarui tugas yang sudah ada.
  Future<void> updateTask(TaskModel task) async {
    if (uid.isEmpty || task.id.isEmpty) return;

    final taskRef = _tasksRef.doc(task.id);

    // Simpan seluruh data model sekaligus agar edit tugas tidak menghilangkan
    // status, catatan, checklist, atau waktu penyelesaian.
    // Deadline tetap menggunakan ISO 8601 agar konsisten dengan TaskModel.
    await taskRef.update(task.toMap());

    // Penyimpanan tugas selesai lebih cepat; sinkronisasi pengingat berjalan
    // setelahnya tanpa menahan halaman edit.
    _runSafelyInBackground(
      _refreshTaskReminders(task.id),
      'Gagal memperbarui notifikasi tugas',
    );
  }

  // Mengubah status selesai atau belum selesai.
  Future<void> toggleTaskCompleted(
      String taskId,
      bool isCompleted,
      ) async {
    if (uid.isEmpty || taskId.isEmpty) return;

    final taskRef = _tasksRef.doc(taskId);

    await taskRef.update({
      'status': isCompleted ? 'selesai' : 'belum',
      'completedAt': isCompleted ? FieldValue.serverTimestamp() : null,
    });

    if (isCompleted) {
      _runSafelyInBackground(
        _notificationService.cancelTaskReminders(taskId),
        'Gagal membatalkan pengingat tugas',
      );
    } else {
      _runSafelyInBackground(
        _refreshTaskReminders(taskId),
        'Gagal membuat ulang notifikasi tugas',
      );
    }
  }

  // Menjadwalkan ulang tugas untuk satu minggu berikutnya.
  Future<void> rescheduleTaskNextWeek(TaskModel task) async {
    if (uid.isEmpty) return;

    final checklistIdPrefix = DateTime.now().microsecondsSinceEpoch;
    final newTask = TaskModel(
      id: '',
      title: task.title,
      subject: task.subject,
      deadline: task.deadline.add(const Duration(days: 7)),
      priority: task.priority,
      description: task.description,
      checklist: task.checklist.asMap().entries.map((entry) {
        return TaskChecklistItem(
          id: '${checklistIdPrefix}_${entry.key}',
          title: entry.value.title,
        );
      }).toList(),
    );

    // addTask otomatis membuat pengingat untuk tugas baru.
    await addTask(newTask);
  }

  // Menghapus tugas.
  Future<void> deleteTask(String taskId) async {
    if (uid.isEmpty || taskId.isEmpty) return;

    await _tasksRef.doc(taskId).delete();

    _runSafelyInBackground(
      _notificationService.cancelTaskReminders(taskId),
      'Gagal membatalkan pengingat tugas yang dihapus',
    );
  }

  // Memperbarui checklist tugas.
  Future<void> updateTaskChecklist(
      String taskId,
      List<TaskChecklistItem> checklist,
      ) async {
    if (uid.isEmpty || taskId.isEmpty) return;

    final taskRef = _tasksRef.doc(taskId);

    final snapshot = await taskRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    final currentStatus = data['status']?.toString() ?? 'belum';

    final completedCount = checklist.where((item) => item.isDone).length;

    String newStatus = currentStatus;

    // Checklist yang mulai dikerjakan mengubah status menjadi proses.
    if (currentStatus != 'selesai') {
      newStatus = completedCount > 0 ? 'proses' : 'belum';
    }

    await taskRef.update({
      'checklist': checklist.map((item) => item.toMap()).toList(),
      'status': newStatus,
    });
  }

  // Memperbarui catatan dan deskripsi tugas.
  Future<void> updateTaskNotes({
    required String taskId,
    required String notes,
    String? description,
  }) async {
    if (uid.isEmpty || taskId.isEmpty) return;

    final data = <String, dynamic>{'notes': notes};

    if (description != null) {
      data['description'] = description;
    }

    await _tasksRef.doc(taskId).update(data);
  }

  // -----------------------------------------------------
  // SINKRONISASI SEMUA NOTIFIKASI
  // -----------------------------------------------------

  Future<void> syncAllNotifications() async {
    if (uid.isEmpty) return;

    try {
      // Ambil semua tugas pengguna.
      final taskSnapshot = await _tasksRef.get();

      for (final doc in taskSnapshot.docs) {
        final task = TaskModel.fromFirestore(doc.id, doc.data());

        if (task.isCompleted) {
          await _notificationService.cancelTaskReminders(task.id);
        } else {
          await _notificationService.scheduleTaskReminders(task);
        }
      }

      // Perbarui seluruh pengingat jadwal.
      _runSafelyInBackground(
      _refreshScheduleNotifications(),
      'Gagal memperbarui notifikasi jadwal',
    );
    } catch (e) {
      debugPrint('Gagal melakukan sinkronisasi notifikasi: $e');
    }
  }

  // -----------------------------------------------------
  // AI CHAT
  // -----------------------------------------------------

  // Mengambil daftar percakapan milik pengguna.
  Stream<List<Map<String, dynamic>>> streamChats() {
    if (uid.isEmpty) {
      return Stream.value([]);
    }

    return _chatsRef
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return {'id': doc.id, ...doc.data()};
      }).toList();
    });
  }

  // Membuat percakapan baru.
  Future<String> createChat() async {
    if (uid.isEmpty) {
      throw Exception('Pengguna belum login.');
    }

    final now = FieldValue.serverTimestamp();

    final doc = await _chatsRef.add({
      'title': 'Percakapan baru',
      'createdAt': now,
      'updatedAt': now,
    });

    return doc.id;
  }

  // Mengambil seluruh pesan dari satu percakapan.
  Stream<List<Map<String, dynamic>>> streamChatMessages(String chatId) {
    if (uid.isEmpty || chatId.isEmpty) {
      return Stream.value([]);
    }

    return _messagesRef(chatId)
        .orderBy('timestamp')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return {'id': doc.id, ...doc.data()};
      }).toList();
    });
  }

  // Mengambil pesan terbaru untuk konteks AI.
  Future<List<Map<String, dynamic>>> getChatMessages(
      String chatId, {
        int limit = 20,
      }) async {
    if (uid.isEmpty || chatId.isEmpty) {
      return [];
    }

    final snapshot = await _messagesRef(chatId)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get();

    final messages = snapshot.docs.map((doc) {
      return {'id': doc.id, ...doc.data()};
    }).toList();

    return messages.reversed.toList();
  }

  // Menyimpan pesan pengguna atau jawaban AI.
  Future<void> addChatMessage({
    required String chatId,
    required String role,
    required String text,
  }) async {
    if (uid.isEmpty) {
      throw Exception('Pengguna belum login.');
    }

    if (chatId.isEmpty) {
      throw Exception('ID percakapan tidak valid.');
    }

    final cleanText = text.trim();

    if (cleanText.isEmpty) return;

    if (role != 'user' && role != 'assistant') {
      throw Exception('Role pesan tidak valid.');
    }

    final chatDoc = _chatsRef.doc(chatId);
    final messageDoc = _messagesRef(chatId).doc();

    final batch = _db.batch();

    batch.set(messageDoc, {
      'role': role,
      'text': cleanText,
      'timestamp': FieldValue.serverTimestamp(),
    });

    batch.update(chatDoc, {
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    // Judul otomatis dibuat berdasarkan pesan pertama pengguna.
    if (role == 'user') {
      final chatSnapshot = await chatDoc.get();

      if (chatSnapshot.exists) {
        final currentTitle =
            chatSnapshot.data()?['title']?.toString() ??
                'Percakapan baru';

        if (currentTitle == 'Percakapan baru') {
          await chatDoc.update({
            'title': _generateChatTitle(cleanText),
          });
        }
      }
    }
  }

  // Mengubah judul percakapan.
  Future<void> updateChatTitle({
    required String chatId,
    required String title,
  }) async {
    if (uid.isEmpty || chatId.isEmpty) return;

    final cleanTitle = title.trim();

    if (cleanTitle.isEmpty) return;

    await _chatsRef.doc(chatId).update({
      'title': cleanTitle,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // Menghapus pesan beserta dokumen percakapannya.
  Future<void> deleteChat(String chatId) async {
    if (uid.isEmpty || chatId.isEmpty) return;

    final messagesCollection = _messagesRef(chatId);

    while (true) {
      final snapshot = await messagesCollection.limit(400).get();

      if (snapshot.docs.isEmpty) break;

      final batch = _db.batch();

      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
    }

    await _chatsRef.doc(chatId).delete();
  }

  // Membuat judul singkat dari pertanyaan pertama pengguna.
  String _generateChatTitle(String text) {
    final normalized = text
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalized.length <= 35) {
      return normalized;
    }

    return '${normalized.substring(0, 35).trimRight()}...';
  }
}
