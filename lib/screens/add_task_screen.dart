import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../core/conflict_checker.dart';
import '../models/task_model.dart';
import '../services/firestore_service.dart';

class AddTaskScreen extends StatefulWidget {
  final TaskModel? task;

  const AddTaskScreen({super.key, this.task});

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  final _titleController = TextEditingController();
  final _subjectController = TextEditingController();
  final _descriptionController = TextEditingController();

  final FirestoreService _firestoreService = FirestoreService();

  TaskPriority _priority = TaskPriority.sedang;

  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _selectedTime = const TimeOfDay(hour: 23, minute: 59);

  bool _isLoading = false;

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();

    final task = widget.task;

    if (task != null) {
      _titleController.text = task.title;
      _subjectController.text = task.subject;
      _descriptionController.text = task.description;
      _priority = task.priority;
      _selectedDate = task.deadline;
      _selectedTime = TimeOfDay(
        hour: task.deadline.hour,
        minute: task.deadline.minute,
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: _isEditing
          ? DateTime(2000)
          : DateTime(now.year, now.month, now.day),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );

    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );

    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _saveTask() async {
    if (_titleController.text.trim().isEmpty ||
        _subjectController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Judul PR dan Mata Pelajaran wajib diisi'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final fullDeadline = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final task = _isEditing
          ? widget.task!.copyWith(
              title: _titleController.text.trim(),
              subject: _subjectController.text.trim(),
              description: _descriptionController.text.trim(),
              deadline: fullDeadline,
              priority: _priority,
            )
          : TaskModel(
              id: '',
              title: _titleController.text.trim(),
              subject: _subjectController.text.trim(),
              description: _descriptionController.text.trim(),
              deadline: fullDeadline,
              priority: _priority,
            );

      // Ambil data jadwal dan tugas untuk memeriksa bentrok.
      final schedules = await _firestoreService.streamAllSchedules().first;
      var tasks = await _firestoreService.streamTasks().first;

      // Saat mengedit, tugas yang sedang diedit tidak boleh
      // dihitung sebagai bentrok dengan dirinya sendiri.
      if (_isEditing) {
        tasks = tasks.where((item) => item.id != widget.task!.id).toList();
      }

      final conflicts = ConflictChecker.forTask(
        deadline: fullDeadline,
        tasks: tasks,
        schedules: schedules,
      );

      if (!mounted) return;

      final proceed = await ConflictChecker.confirm(context, conflicts);

      if (!proceed || !mounted) return;

      if (_isEditing) {
        await _firestoreService.updateTask(task);
      } else {
        await _firestoreService.addTask(task);
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Tugas berhasil diperbarui!'
                : 'Tugas berhasil dicatat! Deadline: ${DateFormat('EEEE, d MMM yyyy, HH:mm').format(fullDeadline)} WIB 🎯',
          ),
        ),
      );

      Navigator.pop(context, task);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('EEEE, d MMMM yyyy').format(_selectedDate);

    final formattedTime =
        '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')} WIB';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Tugas / PR' : 'Tambah Tugas / PR',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              labelText: 'Nama / Judul Tugas PR',
              hintText: 'cth: Latihan Vektor No. 1-20 atau Makalah',
              prefixIcon: const Icon(Icons.assignment_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _subjectController,
            decoration: InputDecoration(
              labelText: 'Mata Pelajaran',
              hintText: 'cth: Matematika, Fisika, Biologi',
              prefixIcon: const Icon(Icons.book_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descriptionController,
            minLines: 3,
            maxLines: 5,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Deskripsi Tugas (Opsional)',
              hintText: 'Tambahkan detail instruksi atau ketentuan tugas...',
              alignLabelWithHint: true,
              prefixIcon: const Padding(
                padding: EdgeInsets.only(bottom: 52),
                child: Icon(Icons.description_outlined),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Prioritas Tugas:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          RadioGroup<TaskPriority>(
            groupValue: _priority,
            onChanged: (value) {
              if (value != null) {
                setState(() => _priority = value);
              }
            },
            child: Wrap(
              spacing: 4,
              children: TaskPriority.values.map((p) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Radio<TaskPriority>(
                      value: p,
                      activeColor: AppColors.primary,
                    ),
                    Text(
                      p.name.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.calendar_month,
                color: AppColors.primary,
                size: 28,
              ),
              title: const Text(
                'Tanggal Batas Waktu (Deadline)',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              subtitle: Text(
                formattedDate,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              trailing: OutlinedButton(
                onPressed: _pickDate,
                child: const Text('Pilih Tanggal'),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.access_time_filled,
                color: Colors.orange,
                size: 28,
              ),
              title: const Text(
                'Jam Deadline',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              subtitle: Text(
                formattedTime,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.orange,
                ),
              ),
              trailing: ElevatedButton(
                onPressed: _pickTime,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade50,
                ),
                child: const Text(
                  'Ubah Jam',
                  style: TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 30),
          ElevatedButton(
            onPressed: _isLoading ? null : _saveTask,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : Text(
                    _isEditing ? 'Simpan Perubahan' : 'Simpan Tugas',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
