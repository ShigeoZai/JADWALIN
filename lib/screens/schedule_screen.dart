import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/schedule_model.dart';
import '../services/firestore_service.dart';
import 'add_schedule_screen.dart';
import 'scan_schedule_screen.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  final List<String> _days = ScheduleModel.dayNames;
  final FirestoreService _firestoreService = FirestoreService();
  late final Stream<List<ScheduleModel>> _schedulesStream;

  @override
  void initState() {
    super.initState();
    _schedulesStream = _firestoreService.streamAllSchedules();
  }

  // Tanggal yang sedang dipilih.
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());

  // Bulan yang sedang ditampilkan pada kalender.
  DateTime _displayedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );

  // Mengatur tampilan mingguan atau bulanan.
  bool _isMonthlyView = false;

  // Mengambil hari Senin dari minggu yang dipilih.
  DateTime get _weekStart {
    return DateUtils.dateOnly(
      _selectedDate.subtract(Duration(days: _selectedDate.weekday - 1)),
    );
  }

  DateTime get _weekEnd {
    return _weekStart.add(const Duration(days: 6));
  }

  void _changeWeek(int amount) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: amount * 7));

      _displayedMonth = DateTime(_selectedDate.year, _selectedDate.month);
    });
  }

  void _changeMonth(int amount) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + amount,
      );

      // Jika berpindah bulan, pilih tanggal pertama bulan tersebut.
      _selectedDate = DateTime(_displayedMonth.year, _displayedMonth.month, 1);
    });
  }

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = DateUtils.dateOnly(date);

      _displayedMonth = DateTime(date.year, date.month);
    });
  }

  void _confirmDeleteSchedule(BuildContext context, ScheduleModel item) {
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Hapus Jadwal?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Apakah kamu yakin ingin menghapus jadwal '
          '"${item.subject}" (${item.startTime} - ${item.endTime})?'
          '${item.repeatType != RepeatType.once ? '\n\nJadwal ini berulang, semua pengulangannya akan ikut terhapus.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);

              await _firestoreService.deleteSchedule(item.id);

              if (!mounted) return;

              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    'Jadwal "${item.subject}" berhasil dihapus 🗑️',
                  ),
                ),
              );
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }


  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  DateTime _addMonthsClamped(DateTime date, int months) {
    final firstOfTarget = DateTime(date.year, date.month + months, 1);
    final lastDay = DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
    return DateTime(
      firstOfTarget.year,
      firstOfTarget.month,
      date.day > lastDay ? lastDay : date.day,
    );
  }

  int _countOccurrences(
    List<ScheduleModel> schedules,
    DateTime start,
    DateTime end,
  ) {
    var count = 0;
    for (final schedule in schedules) {
      for (var day = start;
          !day.isAfter(end);
          day = day.add(const Duration(days: 1))) {
        if (schedule.occursOn(day)) count++;
      }
    }
    return count;
  }

  Future<void> _showBulkDeleteDialog(List<ScheduleModel> schedules) async {
    const options = <String, String>{
      'all': 'Semua jadwal',
      'thisWeek': 'Jadwal minggu ini',
      'nextWeek': 'Jadwal minggu depan',
      'month': '1 bulan ke depan',
      'threeMonths': '3 bulan ke depan',
      'custom': 'Pilih rentang tanggal',
      'manual': 'Pilih jadwal manual',
    };

    final today = _dateOnly(DateTime.now());
    var selected = 'thisWeek';
    var customStart = today;
    var customEnd = today.add(const Duration(days: 7));
    final selectedScheduleIds = <String>{};
    var loading = false;

    DateTime rangeStart() {
      switch (selected) {
        case 'thisWeek':
          return today.subtract(Duration(days: today.weekday - 1));
        case 'nextWeek':
          return today.subtract(Duration(days: today.weekday - 1))
              .add(const Duration(days: 7));
        case 'month':
        case 'threeMonths':
        case 'custom':
          return selected == 'custom' ? customStart : today;
        default:
          return today;
      }
    }

    DateTime rangeEnd() {
      switch (selected) {
        case 'thisWeek':
          return rangeStart().add(const Duration(days: 6));
        case 'nextWeek':
          return rangeStart().add(const Duration(days: 6));
        case 'month':
          return _addMonthsClamped(today, 1);
        case 'threeMonths':
          return _addMonthsClamped(today, 3);
        case 'custom':
          return customEnd;
        default:
          return today;
      }
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final start = rangeStart();
          final end = rangeEnd();
          final count = selected == 'all'
              ? schedules.length
              : selected == 'manual'
                  ? selectedScheduleIds.length
                  : _countOccurrences(schedules, start, end);
          final isAll = selected == 'all';
          final isManual = selected == 'manual';

          Future<void> chooseDate(bool isStart) async {
            final picked = await showDatePicker(
              context: context,
              initialDate: isStart ? customStart : customEnd,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: isStart ? 'Tanggal awal' : 'Tanggal akhir',
            );
            if (picked == null) return;
            setDialogState(() {
              if (isStart) {
                customStart = _dateOnly(picked);
                if (customEnd.isBefore(customStart)) {
                  customEnd = customStart;
                }
              } else {
                customEnd = _dateOnly(picked);
                if (customEnd.isBefore(customStart)) {
                  customStart = customEnd;
                }
              }
            });
          }

          return AlertDialog(
            title: const Text(
              'Hapus Jadwal',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pilih jadwal yang ingin dihapus:'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: options.entries
                        .map((entry) => DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ))
                        .toList(),
                    onChanged: loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setDialogState(() => selected = value);
                            }
                          },
                  ),
                  if (selected == 'manual') ...[
                    const SizedBox(height: 10),
                    if (schedules.isEmpty)
                      const Text('Belum ada jadwal untuk dipilih.')
                    else
                      Container(
                        constraints: const BoxConstraints(maxHeight: 230),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: schedules.length,
                          itemBuilder: (context, index) {
                            final item = schedules[index];
                            return CheckboxListTile(
                              dense: true,
                              value: selectedScheduleIds.contains(item.id),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                item.subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${item.startTime}–${item.endTime} • ${item.repeatType == RepeatType.once ? 'Sekali' : 'Berulang'}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onChanged: loading
                                  ? null
                                  : (checked) {
                                      setDialogState(() {
                                        if (checked == true) {
                                          selectedScheduleIds.add(item.id);
                                        } else {
                                          selectedScheduleIds.remove(item.id);
                                        }
                                      });
                                    },
                            );
                          },
                        ),
                      ),
                  ],
                  if (selected == 'custom') ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: loading ? null : () => chooseDate(true),
                      icon: const Icon(Icons.calendar_today),
                      label: Text(
                        'Dari: ${DateFormat('d MMM yyyy').format(customStart)}',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: loading ? null : () => chooseDate(false),
                      icon: const Icon(Icons.event),
                      label: Text(
                        'Sampai: ${DateFormat('d MMM yyyy').format(customEnd)}',
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAll || isManual
                              ? '$count jadwal akan dihapus permanen.'
                              : '$count kemunculan jadwal akan dihapus.',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        if (!isAll && !isManual) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${DateFormat('d MMM yyyy').format(start)} – '
                            '${DateFormat('d MMM yyyy').format(end)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Untuk jadwal berulang, hanya tanggal dalam '
                            'rentang ini yang dihapus. Pengulangan di luar '
                            'rentang tetap dipertahankan.',
                            style: TextStyle(fontSize: 11),
                          ),
                        ] else if (isAll) ...[
                          const SizedBox(height: 4),
                          const Text(
                            'Semua jadwal beserta pola pengulangannya akan '
                            'dihapus dan tidak dapat dipulihkan.',
                            style: TextStyle(fontSize: 11),
                          ),
                        ] else ...[
                          const SizedBox(height: 4),
                          const Text(
                            'Jadwal yang dipilih beserta seluruh pengulangannya akan dihapus.',
                            style: TextStyle(fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: loading
                    ? null
                    : () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: loading || count == 0
                    ? null
                    : () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (confirmContext) => AlertDialog(
                            title: const Text('Konfirmasi Penghapusan'),
                            content: Text(
                              isAll
                                  ? 'Yakin ingin menghapus seluruh $count jadwal?'
                                  : isManual
                                      ? 'Yakin ingin menghapus $count jadwal yang dipilih beserta seluruh pengulangannya?'
                                      : 'Yakin ingin menghapus $count kemunculan '
                                          'jadwal pada periode yang dipilih?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(confirmContext, false),
                                child: const Text('Kembali'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () =>
                                    Navigator.pop(confirmContext, true),
                                child: const Text('Ya, hapus'),
                              ),
                            ],
                          ),
                        );

                        if (confirmed != true) return;
                        setDialogState(() => loading = true);
                        try {
                          if (isAll) {
                            await _firestoreService.deleteAllSchedules();
                          } else if (isManual) {
                            await _firestoreService.deleteSchedulesByIds(
                              selectedScheduleIds,
                            );
                          } else {
                            await _firestoreService.deleteScheduleOccurrences(
                              startDate: start,
                              endDate: end,
                            );
                          }
                          if (!mounted) return;
                          Navigator.pop(dialogContext, true);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isAll
                                    ? 'Semua jadwal berhasil dihapus.'
                                    : isManual
                                        ? '$count jadwal pilihan berhasil dihapus.'
                                        : '$count kemunculan jadwal berhasil dihapus.',
                              ),
                            ),
                          );
                        } catch (e) {
                          setDialogState(() => loading = false);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            SnackBar(content: Text('Gagal menghapus jadwal: $e')),
                          );
                        }
                      },
                child: loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Hapus'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true && mounted) {
      setState(() {});
    }
  }

  Widget _detailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }

  void _showDetail(ScheduleModel item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          item.subject,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(
              Icons.access_time,
              '${item.startTime} - ${item.endTime}',
            ),
            if (item.date != null)
              _detailRow(
                Icons.calendar_today_outlined,
                'Mulai ${DateFormat('EEEE, d MMM yyyy').format(item.date!)}',
              ),
            _detailRow(
              Icons.place_outlined,
              item.roomOrLocation.isEmpty ? 'Ruang Kelas' : item.roomOrLocation,
            ),
            _detailRow(
              Icons.person_outline,
              item.teacherOrTutor.isEmpty ? 'Tidak diisi' : item.teacherOrTutor,
            ),
            _detailRow(Icons.repeat, item.repeatDescription),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _confirmDeleteSchedule(context, item);
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            icon: const Icon(Icons.edit, size: 16, color: Colors.white),
            label: const Text('Edit', style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AddScheduleScreen(existing: item),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // Navigasi tampilan mingguan.
  Widget _buildWeekHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () => _changeWeek(-1),
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Minggu sebelumnya',
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '${DateFormat('d MMM').format(_weekStart)} - '
                  '${DateFormat('d MMM yyyy').format(_weekEnd)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Pilih hari untuk melihat jadwal',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _changeWeek(1),
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Minggu berikutnya',
          ),
        ],
      ),
    );
  }

  // Daftar hari dalam satu minggu.
  Widget _buildWeekDays() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: List.generate(7, (index) {
          final date = _weekStart.add(Duration(days: index));
          final isSelected = DateUtils.isSameDay(date, _selectedDate);

          return Expanded(
            child: GestureDetector(
              onTap: () => _selectDate(date),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      _days[index].substring(0, 3),
                      style: TextStyle(
                        fontSize: 10,
                        color: isSelected
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${date.day}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isSelected
                            ? Colors.white
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // Kalender bulanan.
  Widget _buildMonthCalendar(List<ScheduleModel> allSchedules) {
    final firstDay = DateTime(_displayedMonth.year, _displayedMonth.month, 1);

    final totalDays = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;

    // Kalender dimulai dari Senin.
    final leadingDays = firstDay.weekday - 1;
    final totalCells = leadingDays + totalDays;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _changeMonth(-1),
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Bulan sebelumnya',
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_displayedMonth),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _changeMonth(1),
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Bulan berikutnya',
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Nama hari.
          Row(
            children: _days.map((day) {
              return Expanded(
                child: Center(
                  child: Text(
                    day.substring(0, 3),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 8),

          // Tanggal dalam kalender.
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 5,
              crossAxisSpacing: 3,
              childAspectRatio: 1.05,
            ),
            itemBuilder: (context, index) {
              if (index < leadingDays) {
                return const SizedBox.shrink();
              }

              final day = index - leadingDays + 1;
              final date = DateTime(
                _displayedMonth.year,
                _displayedMonth.month,
                day,
              );

              final isSelected = DateUtils.isSameDay(date, _selectedDate);

              final isToday = DateUtils.isSameDay(date, DateTime.now());

              final hasSchedule = allSchedules.any(
                (schedule) => schedule.occursOn(date),
              );

              return GestureDetector(
                onTap: () => _selectDate(date),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: isToday && !isSelected
                        ? Border.all(color: AppColors.primary)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected || isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hasSchedule
                              ? (isSelected ? Colors.white : AppColors.primary)
                              : Colors.transparent,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // Daftar jadwal pada tanggal yang dipilih.
  Widget _buildScheduleList(List<ScheduleModel> allSchedules) {
    final schedules =
        allSchedules
            .where((schedule) => schedule.occursOn(_selectedDate))
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    if (schedules.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              size: 60,
              color: AppColors.primaryLight,
            ),
            const SizedBox(height: 12),
            Text(
              'Belum Ada Jadwal di Hari ${_days[_selectedDate.weekday - 1]}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            const Text(
              'Klik tombol + untuk menambah jadwal pelajaran barumu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: schedules.length,
      itemBuilder: (context, index) {
        final item = schedules[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _showDetail(item),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        Text(
                          item.startTime,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            fontSize: 13,
                          ),
                        ),
                        const Text(
                          's/d',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                          ),
                        ),
                        Text(
                          item.endTime,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.subject,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (item.repeatType != RepeatType.once) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.repeat,
                                size: 14,
                                color: AppColors.primaryLight,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.roomOrLocation.isEmpty
                              ? 'Ruang Kelas'
                              : item.roomOrLocation,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        if (item.repeatType != RepeatType.once)
                          Text(
                            item.repeatDescription,
                            style: const TextStyle(
                              color: AppColors.primaryLight,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
                      size: 22,
                    ),
                    tooltip: 'Hapus Jadwal',
                    onPressed: () {
                      _confirmDeleteSchedule(context, item);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text(
          'Jadwal Pelajaran',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.document_scanner_outlined,
              color: AppColors.primary,
            ),
            tooltip: 'Scan Jadwal dari Foto',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ScanScheduleScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_sweep_outlined,
              color: Colors.red,
            ),
            tooltip: 'Hapus Jadwal Massal',
            onPressed: () async {
              final schedules = await _firestoreService.streamAllSchedules().first;
              if (!mounted) return;
              await _showBulkDeleteDialog(schedules);
            },
          ),
          IconButton(
            icon: const Icon(
              Icons.add_circle,
              color: AppColors.primary,
              size: 28,
            ),
            tooltip: 'Tambah Jadwal',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddScheduleScreen()),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<ScheduleModel>>(
        stream: _schedulesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Gagal memuat jadwal: ${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            );
          }

          final allSchedules = snapshot.data ?? [];

          return Column(
            children: [
              // Pilihan tampilan mingguan atau bulanan.
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildViewButton(
                        title: 'Mingguan',
                        icon: Icons.view_week_outlined,
                        selected: !_isMonthlyView,
                        onTap: () {
                          setState(() {
                            _isMonthlyView = false;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildViewButton(
                        title: 'Bulanan',
                        icon: Icons.calendar_month_outlined,
                        selected: _isMonthlyView,
                        onTap: () {
                          setState(() {
                            _isMonthlyView = true;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),

              if (_isMonthlyView) ...[
                _buildMonthCalendar(allSchedules),
              ] else ...[
                _buildWeekHeader(),
                _buildWeekDays(),
              ],

              const Divider(height: 1),

              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Text(
                  DateFormat('EEEE, d MMMM yyyy').format(_selectedDate),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              Expanded(child: _buildScheduleList(allSchedules)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildViewButton({
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.background,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
