import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../core/conflict_checker.dart';
import '../models/schedule_model.dart';
import '../services/firestore_service.dart';

class AddScheduleScreen extends StatefulWidget {
  /// Jika diisi, layar ini menjadi mode EDIT.
  final ScheduleModel? existing;
  const AddScheduleScreen({super.key, this.existing});

  @override
  State<AddScheduleScreen> createState() => _AddScheduleScreenState();
}

class _AddScheduleScreenState extends State<AddScheduleScreen> {
  final _subjectController = TextEditingController();
  final _locationController = TextEditingController();
  final _teacherController = TextEditingController();
  final _firestore = FirestoreService();

  TimeOfDay _start = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _end = const TimeOfDay(hour: 9, minute: 0);
  late DateTime _startDate;
  RepeatType _repeat = RepeatType.weekly;
  int _interval = 1;
  final Set<int> _weekDays = {};
  bool _isLoading = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _weekDays.add(now.weekday);

    final e = widget.existing;
    if (e != null) {
      _subjectController.text = e.subject;
      _locationController.text = e.roomOrLocation;
      _teacherController.text = e.teacherOrTutor;
      _start = _parseTime(e.startTime);
      _end = _parseTime(e.endTime);
      _repeat = e.repeatType;
      _interval = e.repeatInterval < 1 ? 1 : e.repeatInterval;
      _weekDays
        ..clear()
        ..addAll(e.repeatDays.isEmpty ? [e.dayOfWeek] : e.repeatDays);
      if (e.date != null) {
        _startDate = DateTime(e.date!.year, e.date!.month, e.date!.day);
      } else {
        // Data lama tanpa tanggal: pakai tanggal terdekat di harinya
        final diff = (e.dayOfWeek - now.weekday + 7) % 7;
        final d = now.add(Duration(days: diff));
        _startDate = DateTime(d.year, d.month, d.day);
      }
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _locationController.dispose();
    _teacherController.dispose();
    super.dispose();
  }

  TimeOfDay _parseTime(String hhmm) {
    final p = hhmm.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String get _unit {
    switch (_repeat) {
      case RepeatType.daily:
        return 'hari';
      case RepeatType.weekly:
        return 'minggu';
      case RepeatType.monthly:
        return 'bulan';
      case RepeatType.once:
        return '';
    }
  }

  int get _maxInterval => _repeat == RepeatType.daily ? 60 : 12;

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_repeat != RepeatType.weekly) {
          _weekDays
            ..clear()
            ..add(picked.weekday);
        }
      });
    }
  }

  /// Membangun model dari isi form saat ini.
  ScheduleModel _buildModel() {
    final days = _weekDays.toList()..sort();
    final dayOfWeek = (_repeat == RepeatType.weekly && days.isNotEmpty)
        ? days.first
        : _startDate.weekday;

    return ScheduleModel(
      id: widget.existing?.id ?? '',
      subject: _subjectController.text.trim(),
      roomOrLocation: _locationController.text.trim().isEmpty
          ? 'Ruang Kelas'
          : _locationController.text.trim(),
      teacherOrTutor: _teacherController.text.trim(),
      startTime: _fmt(_start),
      endTime: _fmt(_end),
      dayOfWeek: dayOfWeek,
      date: _startDate,
      repeatType: _repeat,
      repeatInterval: _repeat == RepeatType.once ? 1 : _interval,
      repeatDays: _repeat == RepeatType.weekly ? days : const [],
      excludedDates: widget.existing?.excludedDates ?? const [],
    );
  }

  Future<void> _saveSchedule() async {
    if (_subjectController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mata pelajaran wajib diisi')),
      );
      return;
    }
    if (_end.hour * 60 + _end.minute <= _start.hour * 60 + _start.minute) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jam selesai harus setelah jam mulai')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final schedule = _buildModel();

      // Cek bentrok selama 4 minggu ke depan sejak tanggal mulai
      final existing = await _firestore.streamAllSchedules().first;
      final conflicts = <String>{};
      for (int i = 0; i < 28; i++) {
        final day = _startDate.add(Duration(days: i));
        if (!schedule.occursOn(day)) continue;
        conflicts.addAll(
          ConflictChecker.forSchedule(
            candidate: schedule,
            existing: existing,
            day: day,
          ),
        );
      }
      if (!mounted) return;
      final proceed = await ConflictChecker.confirm(
        context,
        conflicts.toList(),
      );
      if (!proceed) return;

      if (_isEdit) {
        await _firestore.updateSchedule(schedule);
      } else {
        await _firestore.addSchedule(schedule);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    filled: true,
    fillColor: Colors.white,
  );

  Widget _repeatChip(String label, RepeatType type) {
    final selected = _repeat == type;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.textSecondary,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
      ),
      onSelected: (_) => setState(() {
        _repeat = type;
        _interval = 1;
        if (type != RepeatType.weekly) {
          _weekDays
            ..clear()
            ..add(_startDate.weekday);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _buildModel();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Jadwal' : 'Tambah Jadwal Belajar'),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _subjectController,
            decoration: _dec('Mata Pelajaran (cth: Matematika)'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _locationController,
            decoration: _dec('Ruang / Lokasi (cth: Lab Fisika)'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _teacherController,
            decoration: _dec('Nama Guru / Pengajar (opsional)'),
          ),
          const SizedBox(height: 18),

          // Jam
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickTime(true),
                  icon: const Icon(Icons.access_time),
                  label: Text('Mulai ${_fmt(_start)}'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickTime(false),
                  icon: const Icon(Icons.access_time_filled),
                  label: Text('Selesai ${_fmt(_end)}'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Tanggal mulai
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.calendar_month,
                color: AppColors.primary,
              ),
              title: Text(
                _repeat == RepeatType.once ? 'Tanggal' : 'Mulai tanggal',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              subtitle: Text(
                DateFormat('EEEE, d MMMM yyyy').format(_startDate),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              trailing: OutlinedButton(
                onPressed: _pickDate,
                child: const Text('Ubah'),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Pengulangan
          const Text(
            'Pengulangan:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              _repeatChip('Sekali saja', RepeatType.once),
              _repeatChip('Harian', RepeatType.daily),
              _repeatChip('Mingguan', RepeatType.weekly),
              _repeatChip('Bulanan', RepeatType.monthly),
            ],
          ),

          if (_repeat != RepeatType.once) ...[
            const SizedBox(height: 12),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Text(
                      'Ulangi setiap',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _interval > 1
                          ? () => setState(() => _interval--)
                          : null,
                    ),
                    Text(
                      '$_interval $_unit',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.add_circle_outline,
                        color: AppColors.primary,
                      ),
                      onPressed: _interval < _maxInterval
                          ? () => setState(() => _interval++)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (_repeat == RepeatType.weekly) ...[
            const SizedBox(height: 12),
            const Text(
              'Pada hari:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: List.generate(7, (i) {
                final day = i + 1;
                final selected = _weekDays.contains(day);
                return FilterChip(
                  label: Text(ScheduleModel.dayNames[i]),
                  selected: selected,
                  selectedColor: AppColors.primary,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                  onSelected: (v) => setState(() {
                    if (v) {
                      _weekDays.add(day);
                    } else if (_weekDays.length > 1) {
                      _weekDays.remove(day);
                    }
                  }),
                );
              }),
            ),
          ],

          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.repeat, color: AppColors.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    preview.repeatDescription,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          ElevatedButton(
            onPressed: _isLoading ? null : _saveSchedule,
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
                    _isEdit ? 'Simpan Perubahan' : 'Simpan Jadwal',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
