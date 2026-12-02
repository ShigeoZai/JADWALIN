import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme/app_colors.dart';
import '../core/conflict_checker.dart';
import '../models/schedule_model.dart';
import '../services/ai_service.dart';
import '../services/firestore_service.dart';

class ScanScheduleScreen extends StatefulWidget {
  const ScanScheduleScreen({super.key});

  @override
  State<ScanScheduleScreen> createState() => _ScanScheduleScreenState();
}

class _ScanScheduleScreenState extends State<ScanScheduleScreen> {
  final _ai = AiService();
  final _firestore = FirestoreService();
  final _picker = ImagePicker();

  Uint8List? _imageBytes;

  List<ScannedSchedule> _results = [];

  final Set<int> _selected = {};

  bool _isScanning = false;
  bool _isSaving = false;

  String? _error;

  // ======================================================
  // MENENTUKAN MIME TYPE GAMBAR
  // ======================================================

  String _mimeOf(Uint8List bytes) {
    if (bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50) {
      return 'image/png';
    }

    return 'image/jpeg';
  }

  // ======================================================
  // MEMILIH GAMBAR
  // ======================================================

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );

    if (picked == null) return;

    final bytes = await picked.readAsBytes();

    setState(() {
      _imageBytes = bytes;
      _results = [];
      _selected.clear();
      _error = null;
      _isScanning = true;
    });

    try {
      final res = await _ai.scanSchedule(bytes, _mimeOf(bytes));

      if (!mounted) return;

      setState(() {
        _results = res;

        _selected.addAll(List.generate(res.length, (i) => i));

        if (res.isEmpty) {
          _error =
              'Tidak ada jadwal yang terbaca. '
              'Coba foto yang lebih jelas.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal membaca gambar: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  // ======================================================
  // MENGUBAH HASIL SCAN MENJADI SCHEDULE MODEL
  // ======================================================

  ScheduleModel _toModel(ScannedSchedule s) {
    final now = DateTime.now();

    // Jika AI membaca tanggal khusus, gunakan tanggal tersebut.
    // Jika tidak, gunakan kemunculan terdekat pada hari yang dibaca.
    final diff = (s.dayOfWeek - now.weekday + 7) % 7;

    final nearestDate = now.add(Duration(days: diff));

    final selectedDate =
        s.date ??
        DateTime(nearestDate.year, nearestDate.month, nearestDate.day);

    return ScheduleModel(
      id: '',
      subject: s.subject,
      roomOrLocation: s.room.isEmpty ? 'Ruang Kelas' : s.room,
      teacherOrTutor: s.teacher,
      startTime: s.startTime,
      endTime: s.endTime,
      dayOfWeek: s.dayOfWeek,

      date: DateTime(selectedDate.year, selectedDate.month, selectedDate.day),

      // Mengikuti hasil pembacaan AI
      repeatType: s.repeatType,
      repeatInterval: s.repeatInterval,

      repeatDays: s.repeatType == RepeatType.weekly ? [s.dayOfWeek] : [],
    );
  }

  // ======================================================
  // MENYIMPAN JADWAL TERPILIH
  // ======================================================

  Future<void> _saveSelected() async {
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih minimal satu jadwal')),
      );

      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final models = (_selected.toList()..sort())
          .map((i) => _toModel(_results[i]))
          .toList();

      // Mengambil jadwal yang sudah tersimpan
      final existing = await _firestore.streamAllSchedules().first;

      // Memeriksa bentrok selama 4 minggu
      final conflicts = <String>{};

      for (final m in models) {
        final startDate = m.date!;

        for (int i = 0; i < 28; i++) {
          final day = startDate.add(Duration(days: i));

          if (!m.occursOn(day)) continue;

          conflicts.addAll(
            ConflictChecker.forSchedule(
              candidate: m,
              existing: existing,
              day: day,
            ).map((msg) => '[${m.subject}] $msg'),
          );
        }
      }

      if (!mounted) return;

      final proceed = await ConflictChecker.confirm(
        context,
        conflicts.toList(),
      );

      if (!proceed) return;

      // Simpan seluruh jadwal ke Firestore
      for (final m in models) {
        await _firestore.addSchedule(m);
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${models.length} jadwal berhasil disimpan 🎉')),
      );

      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ======================================================
  // TAMPILAN
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      appBar: AppBar(
        title: const Text(
          'Scan Jadwal dari Gambar',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Tombol galeri dan kamera
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isScanning
                      ? null
                      : () => _pick(ImageSource.gallery),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.photo_library, color: Colors.white),
                  label: const Text(
                    'Galeri',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isScanning
                      ? null
                      : () => _pick(ImageSource.camera),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.photo_camera,
                    color: AppColors.primary,
                  ),
                  label: const Text(
                    'Kamera',
                    style: TextStyle(color: AppColors.primary),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Preview gambar
          if (_imageBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(_imageBytes!, height: 180, fit: BoxFit.cover),
            ),

          // Loading scan
          if (_isScanning)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  SizedBox(height: 10),
                  Text(
                    'JADWALIN AI sedang membaca jadwalmu...',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),

          // Pesan error
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),

          // Hasil scan
          if (_results.isNotEmpty) ...[
            const SizedBox(height: 16),

            Text(
              'Ditemukan ${_results.length} jadwal. '
              'Periksa dulu sebelum disimpan:',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),

            const SizedBox(height: 8),

            ...List.generate(_results.length, (i) {
              final s = _results[i];

              final repeatDescription = s.repeatType == RepeatType.once
                  ? 'Sekali saja'
                  : s.repeatType == RepeatType.weekly
                  ? s.repeatInterval == 1
                        ? 'Setiap ${ScheduleModel.dayNames[s.dayOfWeek - 1]}'
                        : 'Setiap ${s.repeatInterval} minggu'
                  : s.repeatType == RepeatType.daily
                  ? 'Setiap ${s.repeatInterval == 1 ? 'hari' : '${s.repeatInterval} hari'}'
                  : 'Setiap ${s.repeatInterval == 1 ? 'bulan' : '${s.repeatInterval} bulan'}';

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CheckboxListTile(
                  activeColor: AppColors.primary,

                  value: _selected.contains(i),

                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selected.add(i);
                      } else {
                        _selected.remove(i);
                      }
                    });
                  },

                  title: Text(
                    s.subject,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),

                  subtitle: Text(
                    '${ScheduleModel.dayNames[s.dayOfWeek - 1]}'
                    ' • ${s.startTime} - ${s.endTime}'
                    '${s.room.isNotEmpty ? ' • ${s.room}' : ''}'
                    '${s.teacher.isNotEmpty ? '\n${s.teacher}' : ''}'
                    '\nPengulangan: $repeatDescription'
                    '${s.repeatType == RepeatType.once && s.date != null ? '\nTanggal: ${s.date!.day}/${s.date!.month}/${s.date!.year}' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              );
            }),

            const SizedBox(height: 12),

            // Tombol simpan
            ElevatedButton(
              onPressed: _isSaving ? null : _saveSelected,

              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),

              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      'Simpan ${_selected.length} Jadwal',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
