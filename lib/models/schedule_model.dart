enum RepeatType { once, daily, weekly, monthly }

class ScheduleModel {
  static const dayNames = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  final String id;
  final String subject;
  final String roomOrLocation;
  final String teacherOrTutor;
  final String startTime; // "HH:mm"
  final String endTime; // "HH:mm"
  final int dayOfWeek; // 1 = Senin ... 7 = Minggu
  final DateTime? date; // tanggal mulai (atau tanggal tunggal jika sekali saja)
  final RepeatType repeatType;
  final int repeatInterval; // setiap N hari / minggu / bulan
  final List<int> repeatDays; // khusus mingguan: hari-hari terpilih (1-7)
  final List<String> excludedDates; // tanggal kemunculan yang dihapus: yyyy-MM-dd

  ScheduleModel({
    required this.id,
    required this.subject,
    required this.roomOrLocation,
    required this.teacherOrTutor,
    required this.startTime,
    required this.endTime,
    required this.dayOfWeek,
    this.date,
    this.repeatType = RepeatType.once,
    this.repeatInterval = 1,
    this.repeatDays = const [],
    this.excludedDates = const [],
  });

  int get startMinutes => _toMinutes(startTime);
  int get endMinutes => _toMinutes(endTime);

  static int _toMinutes(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  static DateTime _utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  /// Apakah jadwal ini muncul pada tanggal [day]?
  bool occursOn(DateTime day) {
    final dateKey = '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    if (excludedDates.contains(dateKey)) return false;
    final d = _utc(day);
    final start = date != null ? _utc(date!) : null;
    final interval = repeatInterval < 1 ? 1 : repeatInterval;

    if (repeatType == RepeatType.once) {
      return start != null && d == start;
    }

    if (start != null && d.isBefore(start)) return false;

    switch (repeatType) {
      case RepeatType.daily:
        if (start == null) return true;
        return d.difference(start).inDays % interval == 0;

      case RepeatType.weekly:
        final days = repeatDays.isEmpty ? [dayOfWeek] : repeatDays;
        if (!days.contains(d.weekday)) return false;
        if (interval == 1 || start == null) return true;
        final mondayD = d.subtract(Duration(days: d.weekday - 1));
        final mondayStart = start.subtract(Duration(days: start.weekday - 1));
        final weeks = mondayD.difference(mondayStart).inDays ~/ 7;
        return weeks % interval == 0;

      case RepeatType.monthly:
        if (start == null) return false;
        final months = (d.year - start.year) * 12 + (d.month - start.month);
        if (months % interval != 0) return false;
        final lastDay = DateTime.utc(d.year, d.month + 1, 0).day;
        final target = start.day > lastDay ? lastDay : start.day;
        return d.day == target;

      case RepeatType.once:
        return false;
    }
  }

  /// Teks ringkas pengulangan untuk ditampilkan di UI.
  String get repeatDescription {
    final n = repeatInterval < 1 ? 1 : repeatInterval;
    switch (repeatType) {
      case RepeatType.once:
        return 'Sekali saja';
      case RepeatType.daily:
        return n == 1 ? 'Setiap hari' : 'Setiap $n hari';
      case RepeatType.weekly:
        final days = (repeatDays.isEmpty ? [dayOfWeek] : [...repeatDays])
          ..sort();
        final names = days.map((e) => dayNames[e - 1]).join(', ');
        return n == 1 ? 'Setiap $names' : 'Setiap $n minggu pada $names';
      case RepeatType.monthly:
        final tgl = date?.day;
        final suffix = tgl != null ? ' (tanggal $tgl)' : '';
        return n == 1 ? 'Setiap bulan$suffix' : 'Setiap $n bulan$suffix';
    }
  }

  Map<String, dynamic> toMap() => {
    'subject': subject,
    'roomOrLocation': roomOrLocation,
    'teacherOrTutor': teacherOrTutor,
    'startTime': startTime,
    'endTime': endTime,
    'dayOfWeek': dayOfWeek,
    'date': date?.toIso8601String(),
    'repeatType': repeatType.name,
    'repeatInterval': repeatInterval,
    'repeatDays': repeatDays,
    'excludedDates': excludedDates,
  };

  factory ScheduleModel.fromFirestore(String docId, Map<String, dynamic> data) {
    return ScheduleModel(
      id: docId,
      subject: data['subject'] ?? '',
      roomOrLocation: data['roomOrLocation'] ?? '',
      teacherOrTutor: data['teacherOrTutor'] ?? '',
      startTime: data['startTime'] ?? '07:30',
      endTime: data['endTime'] ?? '09:00',
      dayOfWeek: data['dayOfWeek'] ?? DateTime.now().weekday,
      date: DateTime.tryParse(data['date'] ?? ''),
      // Data lama (tanpa repeatType) dianggap mingguan supaya tidak hilang
      repeatType: RepeatType.values.firstWhere(
        (e) => e.name == data['repeatType'],
        orElse: () => RepeatType.weekly,
      ),
      repeatInterval: (data['repeatInterval'] as num?)?.toInt() ?? 1,
      repeatDays: List<int>.from(
        (data['repeatDays'] as List?)?.map((e) => (e as num).toInt()) ??
            const [],
      ),
      excludedDates: List<String>.from(
        (data['excludedDates'] as List?)?.map((e) => e.toString()) ?? const [],
      ),
    );
  }
}
