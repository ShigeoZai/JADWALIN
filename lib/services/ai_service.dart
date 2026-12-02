import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';

import '../models/schedule_model.dart';

const _modelName = 'gemini-3.5-flash-lite';

// ======================================================
// HASIL PEMBACAAN JADWAL DARI GAMBAR
// ======================================================

class ScannedSchedule {
  final String subject;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final String room;
  final String teacher;

  final RepeatType repeatType;
  final int repeatInterval;
  final DateTime? date;

  ScannedSchedule({
    required this.subject,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room = '',
    this.teacher = '',
    this.repeatType = RepeatType.weekly,
    this.repeatInterval = 1,
    this.date,
  });
}

class AiService {
  static const int _maxAttempts = 3;
  static const Duration _requestTimeout = Duration(seconds: 10);

  // ======================================================
  // MODEL CHAT
  // ======================================================

  late final GenerativeModel _chatModel = FirebaseAI.googleAI().generativeModel(
    model: _modelName,
    systemInstruction: Content.system(
      'Kamu adalah JADWALIN AI, tutor belajar dan asisten '
      'pengatur jadwal pribadi untuk siswa SMA/SMK. '
      'Jawab menggunakan Bahasa Indonesia yang santai, '
      'ramah, jelas, dan mudah dipahami. '
      'Jangan mengarang informasi, terutama mengenai jadwal pengguna. '
      'Gunakan data jadwal yang diberikan dalam setiap pertanyaan '
      'sebagai sumber utama untuk menjawab pertanyaan terkait jadwal. '
      'Jika informasi tidak tersedia, katakan dengan jujur. '
      'Gunakan teks biasa dan format yang mudah dibaca.',
    ),
  );

  // ======================================================
  // MODEL SCAN GAMBAR
  // ======================================================

  late final GenerativeModel _scanModel = FirebaseAI.googleAI().generativeModel(
    model: _modelName,
    generationConfig: GenerationConfig(
      responseMimeType: 'application/json',
      responseSchema: Schema.array(
        items: Schema.object(
          properties: {
            'mata_pelajaran': Schema.string(
              description: 'Nama pelajaran atau kegiatan',
            ),
            'hari': Schema.string(
              description: 'Hari kegiatan: Senin, Selasa, Rabu, Kamis, Jumat, Sabtu, Minggu',
            ),
            'jam_mulai': Schema.string(
              description: 'Jam mulai dalam format HH:mm',
            ),
            'jam_selesai': Schema.string(
              description: 'Jam selesai dalam format HH:mm',
            ),
            'ruang': Schema.string(description: 'Ruang atau lokasi kegiatan'),
            'guru': Schema.string(description: 'Nama guru atau pembimbing'),
            'repeat_type': Schema.string(
              description:
                  'Jenis pengulangan: once, daily, weekly, atau monthly',
            ),
            'repeat_interval': Schema.integer(
              description:
                  'Interval pengulangan. Setiap minggu = 1, '
                  'setiap 2 minggu = 2, setiap 3 minggu = 3',
            ),
            'tanggal': Schema.string(
              description:
                  'Tanggal kegiatan jika tertulis pada gambar, '
                  'format YYYY-MM-DD. Kosongkan jika tidak ada tanggal khusus.',
            ),
          },
          optionalProperties: ['ruang', 'guru', 'tanggal'],
        ),
      ),
    ),
  );

  // ======================================================
  // TANYA JAWAB AI DENGAN RIWAYAT PERCAKAPAN
  // ======================================================

  Future<String> askAi(
    String query, {
    String scheduleContext = '',
    List<Map<String, dynamic>> conversationHistory = const [],
  }) async {
    final cleanQuery = query.trim();

    if (cleanQuery.isEmpty) {
      return 'Tulis pertanyaanmu dulu ya.';
    }

    try {
      // Mengubah riwayat Firestore menjadi format percakapan Gemini.
      // Maksimal 20 pesan terakhir digunakan sebagai konteks.
      final recentHistory = conversationHistory.length > 20
          ? conversationHistory.sublist(conversationHistory.length - 20)
          : conversationHistory;

      final List<Content> history = [];

      for (final message in recentHistory) {
        final role = message['role']?.toString() ?? '';
        final text = message['text']?.toString().trim() ?? '';

        if (text.isEmpty) continue;

        if (role == 'user') {
          history.add(Content.text(text));
        } else if (role == 'assistant' || role == 'ai') {
          history.add(Content.model([TextPart(text)]));
        }
      }

      final prompt =
          '''
KONTEKS PERAN:
Kamu adalah JADWALIN AI, tutor belajar dan asisten pengatur jadwal pribadi siswa.

ATURAN MENJAWAB:
1. Jawab menggunakan Bahasa Indonesia yang santai, ramah, jelas, dan mudah dipahami.
2. Jawab pertanyaan pengguna secara langsung.
3. Pahami riwayat percakapan sebelumnya agar dapat menjawab pertanyaan lanjutan.
4. Jika pertanyaan berkaitan dengan jadwal, gunakan DATA JADWAL PENGGUNA di bawah sebagai sumber utama.
5. Jangan mengarang nama kegiatan, tanggal, hari, waktu, lokasi, atau guru.
6. Jika jadwal tidak ditemukan, katakan dengan jujur bahwa tidak ada jadwal yang tercatat.
7. Pahami kata "hari ini", "besok", "lusa", "minggu depan", dan "minggu lalu" berdasarkan tanggal hari ini pada konteks jadwal.
8. Pahami jadwal yang berulang setiap minggu maupun setiap 2 minggu.
9. Kegiatan dengan pengulangan "Sekali saja" hanya berlaku pada tanggal yang tercantum.
10. Jika pengguna menanyakan jadwal, tampilkan nama kegiatan, tanggal, waktu, dan lokasi jika tersedia.
11. Jika pengguna bertanya tentang waktu kosong, periksa seluruh jadwal pada tanggal tersebut sebelum menjawab.
12. Jika pengguna bertanya kapan suatu kegiatan berikutnya, cari tanggal terdekat dari daftar jadwal yang tersedia.
13. Data jadwal yang diberikan hanya mencakup rentang tanggal yang tertulis. Jangan menyimpulkan tidak ada jadwal di luar rentang tersebut.
14. Jika pertanyaan bukan tentang jadwal, jawab sebagai tutor belajar seperti biasa.
15. Jangan mengulang seluruh riwayat percakapan kecuali memang diperlukan.

DATA JADWAL PENGGUNA:
$scheduleContext

PERTANYAAN PENGGUNA SAAT INI:
$cleanQuery

Berikan jawaban yang relevan dan perhatikan konteks percakapan sebelumnya.
''';

      // Membuat sesi baru dengan riwayat percakapan yang tersimpan.
      final chatSession = _chatModel.startChat(history: history);

      // Mengirim pertanyaan terbaru ke Gemini.
      final response = await _retry(
        () => chatSession.sendMessage(Content.text(prompt)),
      );

      final responseText = response.text?.trim();

      if (responseText == null || responseText.isEmpty) {
        return 'Maaf, aku belum bisa memberikan jawaban saat ini.';
      }

      return responseText;
    } catch (e) {
      return 'Server AI sedang ramai atau mengalami gangguan. '
          'Tunggu sebentar, lalu coba kirim lagi ya.';
    }
  }

  // ======================================================
  // SCAN JADWAL DARI GAMBAR
  // ======================================================

  Future<List<ScannedSchedule>> scanSchedule(
    Uint8List bytes,
    String mimeType,
  ) async {
    if (bytes.isEmpty) {
      throw Exception('Gambar jadwal tidak ditemukan.');
    }

    try {
      final response = await _retry(
        () => _scanModel.generateContent([
          Content.multi([
            TextPart(
              'Ini adalah gambar jadwal pelajaran atau kegiatan. '
              'Ekstrak setiap entri jadwal. '
              'Jika berbentuk tabel, satu sel jadwal adalah satu entri. '
              'PERHATIKAN INFORMASI PENGULANGAN: '
              '1. Jika tertulis setiap minggu atau setiap Sabtu, '
              'gunakan repeat_type weekly dan repeat_interval 1. '
              '2. Jika tertulis setiap 2 minggu sekali atau '
              'dua minggu sekali, gunakan repeat_type weekly '
              'dan repeat_interval 2. '
              '3. Jika tertulis setiap 3 minggu sekali, '
              'gunakan repeat_type weekly dan repeat_interval 3. '
              '4. Jika tertulis setiap hari, gunakan daily '
              'dan repeat_interval 1. '
              '5. Jika tertulis setiap bulan, gunakan monthly '
              'dan repeat_interval sesuai keterangan. '
              '6. Jika kegiatan hanya dilakukan satu kali '
              'dan tidak berulang, gunakan once dan interval 1. '
              'JANGAN mengartikan setiap 2 minggu sebagai '
              '2 kali dalam satu minggu. '
              'Jika tidak ada keterangan pengulangan, '
              'anggap sebagai jadwal mingguan dengan interval 1. '
              'Jika ada tanggal khusus, masukkan ke properti tanggal '
              'dengan format YYYY-MM-DD. Jika tidak ada, '
              'gunakan string kosong. '
              'Jangan menebak data yang tidak terbaca. '
              'Abaikan istirahat atau upacara jika tidak ada '
              'nama pelajaran atau kegiatannya.',
            ),
            InlineDataPart(mimeType, bytes),
          ]),
        ]),
      );

      final responseText = response.text?.trim() ?? '[]';

      if (responseText.isEmpty) {
        return [];
      }

      final decoded = jsonDecode(responseText);

      if (decoded is! List) {
        return [];
      }

      final schedules = <ScannedSchedule>[];

      for (final item in decoded) {
        if (item is! Map) continue;

        final data = Map<String, dynamic>.from(item);

        final subject = (data['mata_pelajaran'] ?? '').toString().trim();

        final day = _dayToInt((data['hari'] ?? '').toString());

        final startTime = _normTime((data['jam_mulai'] ?? '').toString());

        final endTime = _normTime((data['jam_selesai'] ?? '').toString());

        // Membaca jenis pengulangan.
        final repeatTypeText = (data['repeat_type'] ?? 'weekly')
            .toString()
            .toLowerCase()
            .trim();

        final repeatType = RepeatType.values.firstWhere(
          (e) => e.name == repeatTypeText,
          orElse: () => RepeatType.weekly,
        );

        // Membaca interval pengulangan.
        final intervalValue = data['repeat_interval'];

        final repeatInterval = intervalValue is num ? intervalValue.toInt() : 1;

        // Membaca tanggal khusus.
        final dateText = (data['tanggal'] ?? '').toString().trim();

        DateTime? eventDate;

        if (dateText.isNotEmpty) {
          eventDate = DateTime.tryParse(dateText);
        }

        // Validasi data.
        if (subject.isEmpty ||
            day == null ||
            startTime == null ||
            endTime == null) {
          continue;
        }

        if (_minutes(endTime) <= _minutes(startTime)) {
          continue;
        }

        schedules.add(
          ScannedSchedule(
            subject: subject,
            dayOfWeek: day,
            startTime: startTime,
            endTime: endTime,
            room: (data['ruang'] ?? '').toString().trim(),
            teacher: (data['guru'] ?? '').toString().trim(),
            repeatType: repeatType,
            repeatInterval: repeatInterval < 1 ? 1 : repeatInterval,
            date: eventDate,
          ),
        );
      }

      return schedules;
    } on FormatException {
      throw Exception(
        'Respons AI tidak dapat dibaca. '
        'Coba gunakan gambar jadwal yang lebih jelas.',
      );
    } catch (e) {
      throw Exception(
        'AI gagal memproses gambar. '
        'Periksa koneksi internet atau coba lagi. Detail: $e',
      );
    }
  }

  // ======================================================
  // RETRY OTOMATIS
  // ======================================================

  Future<T> _retry<T>(Future<T> Function() action) async {
    Object? lastError;

    for (int attempt = 0; attempt < _maxAttempts; attempt++) {
      try {
        return await action().timeout(_requestTimeout);
      } catch (e) {
        lastError = e;

        final isLastAttempt = attempt == _maxAttempts - 1;

        if (isLastAttempt) break;

        await Future.delayed(Duration(seconds: attempt + 1));
      }
    }

    throw lastError ?? Exception('Gagal menghubungi AI.');
  }

  // ======================================================
  // HELPER
  // ======================================================

  int? _dayToInt(String value) {
    final day = value
        .toLowerCase()
        .replaceAll("'", '')
        .replaceAll('"', '')
        .trim();

    for (int i = 0; i < ScheduleModel.dayNames.length; i++) {
      if (ScheduleModel.dayNames[i].toLowerCase() == day) {
        return i + 1;
      }
    }

    return null;
  }

  // Contoh: 7.30, 7:30, 07:30 menjadi 07:30.
  String? _normTime(String value) {
    final match = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(value.trim());

    if (match == null) return null;

    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);

    if (hour == null || minute == null) return null;

    if (hour > 23 || minute > 59) return null;

    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  int _minutes(String hhmm) {
    final parts = hhmm.split(':');

    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }
}
