import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/task_model.dart';
import 'add_task_screen.dart';
import '../services/firestore_service.dart';

class TaskDetailScreen extends StatefulWidget {
  final TaskModel task;

  const TaskDetailScreen({super.key, required this.task});

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final FirestoreService _firestore = FirestoreService();

  late TaskModel _task;

  final TextEditingController _notesController = TextEditingController();

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _notesController.text = _task.notes;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Color get _priorityColor {
    switch (_task.priority) {
      case TaskPriority.tinggi:
        return AppColors.priorityHigh;
      case TaskPriority.sedang:
        return AppColors.priorityMedium;
      case TaskPriority.rendah:
        return AppColors.priorityLow;
    }
  }

  // ==============================
  // SIMPAN CHECKLIST
  // ==============================

  Future<void> _editTaskDetails() async {
    if (_saving) return;

    final updatedTask = await Navigator.of(context).push<TaskModel>(
      MaterialPageRoute(
        builder: (_) => AddTaskScreen(task: _task),
      ),
    );

    if (!mounted || updatedTask == null) return;

    setState(() {
      _task = updatedTask;
      _notesController.text = updatedTask.notes;
    });
  }

  // ==============================
  // SIMPAN CHECKLIST
  // ==============================

  Future<void> _saveChecklist() async {
    if (!mounted) return;

    setState(() {
      _saving = true;
    });

    try {
      await _firestore.updateTaskChecklist(_task.id, _task.checklist);

      if (!mounted) return;

      setState(() {
        if (!_task.isCompleted) {
          _task = _task.copyWith(
            status: _task.checklist.any((item) => item.isDone)
                ? TaskStatus.proses
                : TaskStatus.belum,
          );
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checklist berhasil disimpan.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan checklist: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==============================
  // CHECKLIST: CENTANG LANGKAH
  // ==============================

  Future<void> _toggleChecklist(int index, bool? value) async {
    if (value == null || _saving) return;

    final updated = List<TaskChecklistItem>.from(_task.checklist);

    updated[index] = updated[index].copyWith(isDone: value);

    setState(() {
      _task = _task.copyWith(
        checklist: updated,
        status: _task.isCompleted
            ? TaskStatus.selesai
            : (updated.any((item) => item.isDone)
                ? TaskStatus.proses
                : TaskStatus.belum),
      );
    });

    await _saveChecklist();
  }

  // ==============================
  // CHECKLIST: TAMBAH LANGKAH
  // ==============================

  Future<void> _addChecklistItem() async {
    if (_saving) return;

    final result = await showDialog<String>(
      context: context,
      builder: (_) {
        return const ChecklistInputDialog(
          title: 'Tambah Langkah',
          hint: 'Contoh: Mencari referensi materi',
          buttonText: 'Tambah',
        );
      },
    );

    if (!mounted || result == null || result.isEmpty) {
      return;
    }

    final updated = List<TaskChecklistItem>.from(_task.checklist);

    updated.add(
      TaskChecklistItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: result,
      ),
    );

    setState(() {
      _task = _task.copyWith(checklist: updated);
    });

    await _saveChecklist();
  }

  // ==============================
  // CHECKLIST: EDIT LANGKAH
  // ==============================

  Future<void> _editChecklistItem(int index) async {
    if (_saving) return;

    final result = await showDialog<String>(
      context: context,
      builder: (_) {
        return ChecklistInputDialog(
          title: 'Ubah Langkah',
          hint: 'Masukkan nama langkah',
          buttonText: 'Simpan',
          initialValue: _task.checklist[index].title,
        );
      },
    );

    if (!mounted || result == null || result.isEmpty) {
      return;
    }

    final updated = List<TaskChecklistItem>.from(_task.checklist);

    updated[index] = updated[index].copyWith(title: result);

    setState(() {
      _task = _task.copyWith(checklist: updated);
    });

    await _saveChecklist();
  }

  // ==============================
  // CHECKLIST: HAPUS LANGKAH
  // ==============================

  Future<void> _deleteChecklistItem(int index) async {
    if (_saving) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus langkah?'),
          content: const Text('Langkah ini akan dihapus dari checklist tugas.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Hapus', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );

    if (!mounted || confirm != true) return;

    final updated = List<TaskChecklistItem>.from(_task.checklist);

    updated.removeAt(index);

    setState(() {
      _task = _task.copyWith(checklist: updated);
    });

    await _saveChecklist();
  }

  // ==============================
  // SIMPAN CATATAN
  // ==============================

  Future<void> _saveNotes() async {
    if (_saving) return;

    setState(() {
      _saving = true;
    });

    try {
      final notes = _notesController.text.trim();

      await _firestore.updateTaskNotes(taskId: _task.id, notes: notes);

      if (!mounted) return;

      setState(() {
        _task = _task.copyWith(notes: notes);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Catatan berhasil disimpan.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal menyimpan catatan: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==============================
  // SELESAIKAN TUGAS
  // ==============================

  Future<void> _restoreTask() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _firestore.toggleTaskCompleted(_task.id, false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tugas dikembalikan ke daftar aktif.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengembalikan tugas: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _completeTask() async {
    if (_saving) return;

    final repeatNext = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Tugas Selesai! 🎉'),
          content: Text(
            'Mau menjadwalkan ulang "${_task.title}" untuk minggu depan?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Selesai Saja'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              child: const Text(
                'Ulangi Minggu Depan',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || repeatNext == null) return;

    setState(() {
      _saving = true;
    });

    try {
      await _firestore.toggleTaskCompleted(_task.id, true);

      if (repeatNext) {
        await _firestore.rescheduleTaskNextWeek(_task);
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            repeatNext
                ? 'Tugas selesai dan dijadwalkan minggu depan!'
                : 'Tugas berhasil diselesaikan!',
          ),
        ),
      );

      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyelesaikan tugas: $e')));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ==============================
  // BUILD HALAMAN
  // ==============================

  @override
  Widget build(BuildContext context) {
    final deadline = DateFormat(
      'EEEE, d MMMM yyyy • HH:mm',
      'id_ID',
    ).format(_task.deadline);

    final progress = _task.progress;
    final isLate = _task.deadline.isBefore(DateTime.now());

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Detail Tugas',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        actions: [
          IconButton(
            onPressed: _saving ? null : _editTaskDetails,
            tooltip: 'Edit tugas',
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ==============================
          // INFORMASI TUGAS
          // ==============================

          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _task.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    _task.subject,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),

                  const SizedBox(height: 16),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _infoChip(
                        _task.priority.name.toUpperCase(),
                        _priorityColor,
                      ),
                      _infoChip(
                        _task.status == TaskStatus.proses
                            ? 'SEDANG DIKERJAKAN'
                            : _task.status == TaskStatus.selesai
                                ? 'SELESAI'
                                : 'BELUM DIMULAI',
                        AppColors.primary,
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Icon(
                        Icons.calendar_month,
                        size: 18,
                        color: isLate ? Colors.red : AppColors.primary,
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          'Deadline: $deadline WIB',
                          style: TextStyle(
                            fontSize: 12,
                            color: isLate
                                ? Colors.red
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (_task.isCompleted && _task.completedAt != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.check_circle_outline,
                            size: 17, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Diselesaikan: ${DateFormat('dd MMM yyyy, HH:mm').format(_task.completedAt!)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (_task.description.isNotEmpty) ...[
                    const Divider(height: 28),

                    const Text(
                      'Deskripsi Tugas',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      _task.description,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ==============================
          // CHECKLIST PENGERJAAN
          // ==============================
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Checklist Pengerjaan',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      IconButton(
                        onPressed: _saving ? null : _addChecklistItem,
                        icon: const Icon(
                          Icons.add_circle,
                          color: AppColors.primary,
                        ),
                        tooltip: 'Tambah langkah',
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_task.completedChecklistCount} dari ${_task.totalChecklistCount} langkah',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),

                      Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: AppColors.primarySurface,
                      color: AppColors.primary,
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (_task.checklist.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada langkah pengerjaan. Tekan tombol + untuk menambahkan checklist.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),

                  ...List.generate(_task.checklist.length, (index) {
                    final item = _task.checklist[index];

                    return ListTile(
                      contentPadding: EdgeInsets.zero,

                      leading: Checkbox(
                        value: item.isDone,
                        activeColor: AppColors.primary,
                        onChanged: _saving
                            ? null
                            : (value) {
                                _toggleChecklist(index, value);
                              },
                      ),

                      title: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 13,
                          decoration: item.isDone
                              ? TextDecoration.lineThrough
                              : null,
                          color: item.isDone
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                        ),
                      ),

                      trailing: PopupMenuButton<String>(
                        enabled: !_saving,
                        onSelected: (value) {
                          if (value == 'edit') {
                            _editChecklistItem(index);
                          } else if (value == 'delete') {
                            _deleteChecklistItem(index);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'edit', child: Text('Ubah')),
                          PopupMenuItem(value: 'delete', child: Text('Hapus')),
                        ],
                      ),
                    );
                  }),

                  if (_saving)
                    const LinearProgressIndicator(color: AppColors.primary),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ==============================
          // CATATAN PRIBADI
          // ==============================
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Catatan Pribadi',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 10),

                  TextField(
                    controller: _notesController,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText:
                          'Tulis catatan, ide, atau hal yang perlu diingat...',
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _saveNotes,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Simpan Catatan'),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ==============================
          // TOMBOL SELESAIKAN TUGAS
          // ==============================
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _saving
                  ? null
                  : (_task.isCompleted ? _restoreTask : _completeTask),
              icon: Icon(_task.isCompleted
                  ? Icons.undo_rounded
                  : Icons.check_circle_outline),
              label: Text(_task.isCompleted
                  ? 'Kembalikan ke Tugas Aktif'
                  : 'Tandai Tugas Selesai'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ==============================
  // CHIP INFORMASI
  // ==============================

  Widget _infoChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ==================================================
// DIALOG INPUT CHECKLIST
// Controller dikelola oleh widget dialog sendiri.
// ==================================================

class ChecklistInputDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String buttonText;
  final String initialValue;

  const ChecklistInputDialog({
    super.key,
    required this.title,
    required this.hint,
    required this.buttonText,
    this.initialValue = '',
  });

  @override
  State<ChecklistInputDialog> createState() => _ChecklistInputDialogState();
}

class _ChecklistInputDialogState extends State<ChecklistInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();

    if (value.isEmpty) return;

    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),

      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),

      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Batal'),
        ),

        ElevatedButton(onPressed: _submit, child: Text(widget.buttonText)),
      ],
    );
  }
}
