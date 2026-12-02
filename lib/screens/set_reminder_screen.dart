import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../core/theme/app_colors.dart';
import '../services/notification_service.dart';

class SetReminderScreen extends StatefulWidget {
  final String? initialSubject;
  const SetReminderScreen({super.key, this.initialSubject});

  @override
  State<SetReminderScreen> createState() => _SetReminderScreenState();
}

class _SetReminderScreenState extends State<SetReminderScreen> {
  final _titleController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  bool _isLoading = false;

  final List<String> _quickDays = [
    'Hari Ini',
    'Besok',
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  String _selectedQuickDay = 'Hari Ini';

  @override
  void initState() {
    super.initState();
    initializeDateFormatting('id_ID', null);

    // Default jam diatur 3 menit ke depan agar mudah langsung dites berdering
    final defaultTime = DateTime.now().add(const Duration(minutes: 3));
    _selectedTime = TimeOfDay(
      hour: defaultTime.hour,
      minute: defaultTime.minute,
    );

    if (widget.initialSubject != null && widget.initialSubject!.isNotEmpty) {
      _titleController.text = 'Waktunya Belajar: ${widget.initialSubject}';
    } else {
      _titleController.text = 'Persiapan Belajar JADWALIN';
    }
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _selectedQuickDay = 'Kustom';
      });
    }
  }

  void _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  void _scheduleReminder() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesan / judul pengingat tidak boleh kosong'),
        ),
      );
      return;
    }

    final scheduledDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    if (scheduledDateTime.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Waktu alarm harus berada di masa mendatang (bukan jam yang sudah lewat)!',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final notifId = DateTime.now().millisecondsSinceEpoch ~/ 1000;

      await NotificationService().scheduleNotification(
        id: notifId,
        title: '⏰ Pengingat Belajar JADWALIN',
        body: _titleController.text.trim(),
        scheduledDateTime: scheduledDateTime,
      );

      if (mounted) {
        final timeStr =
            '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')} WIB';

        String dateStr;
        try {
          dateStr = DateFormat(
            'EEEE, d MMMM yyyy',
            'id_ID',
          ).format(_selectedDate);
        } catch (_) {
          dateStr = DateFormat('d MMM yyyy').format(_selectedDate);
        }

        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.alarm_on, color: AppColors.primary, size: 28),
                SizedBox(width: 8),
                Text(
                  'Alarm Berhasil Diatur!',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: Text(
              'Pengingat "${_titleController.text.trim()}" akan berdering pada:\n\n📅 $dateStr\n⏰ Pukul $timeStr',
              style: const TextStyle(height: 1.4),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                child: const Text(
                  'OK',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kendala sistem: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeFormatted =
        '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')} WIB';

    String dateFormatted;
    try {
      dateFormatted = DateFormat(
        'EEEE, d MMMM yyyy',
        'id_ID',
      ).format(_selectedDate);
    } catch (_) {
      dateFormatted = DateFormat('d MMMM yyyy').format(_selectedDate);
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Atur Pengingat & Notifikasi',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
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
              labelText: 'Pesan / Judul Pengingat',
              hintText: 'cth: Kerjakan PR Fisika atau Persiapan Ujian',
              prefixIcon: const Icon(
                Icons.notifications_active_outlined,
                color: AppColors.primary,
              ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 20),

          const Text(
            'Pilih Hari Pengingat:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickDays.map((day) {
                final isSelected = _selectedQuickDay == day;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(day),
                    selected: isSelected,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : AppColors.textSecondary,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    onSelected: (val) {
                      setState(() {
                        _selectedQuickDay = day;
                        if (day == 'Hari Ini') {
                          _selectedDate = DateTime.now();
                        } else if (day == 'Besok') {
                          _selectedDate = DateTime.now().add(
                            const Duration(days: 1),
                          );
                        }
                      });
                    },
                  ),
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
                'Tanggal Kalender',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              subtitle: Text(
                dateFormatted,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              trailing: OutlinedButton(
                onPressed: _pickDate,
                child: const Text('Pilih Tanggal'),
              ),
            ),
          ),
          const SizedBox(height: 12),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.access_time_filled,
                color: AppColors.primary,
                size: 28,
              ),
              title: const Text(
                'Jam & Menit Alarm',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              subtitle: Text(
                timeFormatted,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: AppColors.primary,
                ),
              ),
              trailing: ElevatedButton(
                onPressed: _pickTime,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primarySurface,
                ),
                child: const Text(
                  'Ubah Jam',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),

          ElevatedButton.icon(
            onPressed: _isLoading ? null : _scheduleReminder,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.alarm_on, color: Colors.white),
            label: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text(
                    'Pasang Pengingat Sekarang',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
