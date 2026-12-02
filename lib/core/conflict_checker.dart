import 'package:flutter/material.dart';

import '../models/schedule_model.dart';
import '../models/task_model.dart';

class ConflictChecker {
  static String _fmt(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  /// Jadwal baru vs jadwal lain di hari yang sama.
  static List<String> forSchedule({
    required ScheduleModel candidate,
    required List<ScheduleModel> existing,
    required DateTime day,
  }) {
    final result = <String>[];
    for (final s in existing) {
      if (s.id == candidate.id || !s.occursOn(day)) continue;
      final overlap =
          candidate.startMinutes < s.endMinutes &&
          s.startMinutes < candidate.endMinutes;
      if (overlap) {
        result.add(
          'Pada jam ${s.startTime} - ${s.endTime} kamu sudah memiliki jadwal "${s.subject}".',
        );
      }
    }
    return result;
  }

  /// Deadline tugas vs jadwal dan tugas lain.
  static List<String> forTask({
    required DateTime deadline,
    required List<TaskModel> tasks,
    required List<ScheduleModel> schedules,
    String? ignoreTaskId,
  }) {
    final result = <String>[];
    final m = deadline.hour * 60 + deadline.minute;

    for (final s in schedules) {
      if (s.occursOn(deadline) && m >= s.startMinutes && m < s.endMinutes) {
        result.add(
          'Pada jam ${_fmt(m)} kamu memiliki jadwal "${s.subject}" (${s.startTime} - ${s.endTime}).',
        );
      }
    }
    for (final t in tasks) {
      if (t.id == ignoreTaskId || t.isCompleted) continue;
      if (t.deadline.year == deadline.year &&
          t.deadline.month == deadline.month &&
          t.deadline.day == deadline.day &&
          t.deadline.hour == deadline.hour &&
          t.deadline.minute == deadline.minute) {
        result.add(
          'Pada jam ${_fmt(m)} kamu juga punya deadline tugas "${t.title}".',
        );
      }
    }
    return result;
  }

  /// Dialog konfirmasi. Mengembalikan true kalau pengguna tetap ingin menyimpan.
  static Future<bool> confirm(
    BuildContext context,
    List<String> messages,
  ) async {
    if (messages.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Text(
              'Jadwal Bentrok',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          '${messages.join('\n\n')}\n\nApakah kamu yakin tetap ingin menyimpan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ubah Jam'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Tetap Simpan',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
}
