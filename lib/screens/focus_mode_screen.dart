import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import '../services/notification_service.dart';

class FocusModeScreen extends StatefulWidget {
  const FocusModeScreen({super.key});

  @override
  State<FocusModeScreen> createState() => _FocusModeScreenState();
}

class _FocusModeScreenState extends State<FocusModeScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _dndChannel = MethodChannel(
    'com.example.jadwalin/focus_mode',
  );

  int _focusDurationSeconds = 25 * 60;
  int _breakDurationSeconds = 5 * 60;

  late int _remainingSeconds;

  bool _isRunning = false;
  bool _isBreak = false;
  bool _completionDialogShown = false;

  Timer? _timer;
  DateTime? _endTime;

  final NotificationService _notificationService = NotificationService();

  int get _currentDurationSeconds =>
      _isBreak ? _breakDurationSeconds : _focusDurationSeconds;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _remainingSeconds = _focusDurationSeconds;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning) {
      _updateTimerFromEndTime();
    }
  }

  // =========================================================
  // DND ANDROID
  // =========================================================

  Future<bool> _hasDndPermission() async {
    try {
      return await _dndChannel.invokeMethod<bool>('isDndAccessGranted') ??
          false;
    } catch (e) {
      debugPrint('Gagal memeriksa izin DND: $e');
      return false;
    }
  }

  Future<void> _requestDndPermission() async {
    try {
      await _dndChannel.invokeMethod<bool>('requestDndAccess');
    } catch (e) {
      debugPrint('Gagal membuka pengaturan DND: $e');
    }
  }

  Future<bool> _enableDnd() async {
    final granted = await _hasDndPermission();

    if (!granted) {
      if (!mounted) return false;

      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Izin Jangan Ganggu'),
          content: const Text(
            'JADWALIN membutuhkan izin Do Not Disturb '
            'agar notifikasi aplikasi lain tidak mengganggu '
            'sesi belajar.\n\n'
            'Silakan berikan izin melalui pengaturan Android.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Nanti'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Buka Pengaturan'),
            ),
          ],
        ),
      );

      if (openSettings == true) {
        await _requestDndPermission();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Berikan akses Jangan Ganggu, lalu tekan Mulai Belajar kembali.',
              ),
            ),
          );
        }
      }

      return false;
    }

    try {
      await _dndChannel.invokeMethod<bool>('setDndEnabled', {'enabled': true});

      return true;
    } catch (e) {
      debugPrint('Gagal mengaktifkan DND: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengaktifkan DND: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }

      return false;
    }
  }

  Future<void> _restoreDnd() async {
    try {
      await _dndChannel.invokeMethod<bool>('setDndEnabled', {'enabled': false});
    } catch (e) {
      debugPrint('Gagal mengembalikan pengaturan DND: $e');
    }
  }

  // =========================================================
  // TIMER
  // =========================================================

  Future<void> _startTimer() async {
    if (_isRunning || _remainingSeconds <= 0) return;

    if (!_isBreak) {
      final success = await _enableDnd();

      if (!success || !mounted) return;
    } else {
      await _restoreDnd();
    }

    if (!mounted) return;

    final endTime = DateTime.now().add(Duration(seconds: _remainingSeconds));

    setState(() {
      _isRunning = true;
      _endTime = endTime;
      _completionDialogShown = false;
    });

    _timer?.cancel();

    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateTimerFromEndTime(),
    );

    try {
      await _notificationService.scheduleFocusAlarm(
        dateTime: endTime,
        title: _isBreak
            ? '☕ Waktu Istirahat Selesai!'
            : '🎉 Sesi Belajar Selesai!',
        body: _isBreak
            ? 'Yuk kembali fokus belajar materi selanjutnya!'
            : 'Kerja luar biasa! Saatnya beristirahat.',
      );
    } catch (e) {
      debugPrint('Gagal menjadwalkan alarm: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Alarm belum dapat dijadwalkan: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  void _updateTimerFromEndTime() {
    if (!_isRunning || _endTime == null || !mounted) return;

    final remaining = _endTime!.difference(DateTime.now()).inSeconds;

    if (remaining <= 0) {
      _timer?.cancel();

      setState(() {
        _remainingSeconds = 0;
        _isRunning = false;
        _endTime = null;
      });

      _handleSessionComplete();
      return;
    }

    setState(() {
      _remainingSeconds = remaining;
    });
  }

  Future<void> _pauseTimer() async {
    if (!_isRunning) return;

    final remaining = _endTime == null
        ? _remainingSeconds
        : _endTime!.difference(DateTime.now()).inSeconds;

    _timer?.cancel();

    setState(() {
      _isRunning = false;
      _endTime = null;
      _remainingSeconds = remaining.clamp(0, _currentDurationSeconds).toInt();
    });

    try {
      await _notificationService.cancelFocusAlarm();
    } catch (e) {
      debugPrint('Gagal membatalkan alarm: $e');
    }

    await _restoreDnd();
  }

  Future<void> _resetTimer() async {
    _timer?.cancel();

    setState(() {
      _isRunning = false;
      _endTime = null;
      _completionDialogShown = false;
      _remainingSeconds = _currentDurationSeconds;
    });

    try {
      await _notificationService.cancelFocusAlarm();
      await _notificationService.stopFocusAlarm();
    } catch (e) {
      debugPrint('Gagal mereset alarm: $e');
    }

    await _restoreDnd();
  }

  Future<void> _switchMode(bool breakMode) async {
    _timer?.cancel();

    setState(() {
      _isBreak = breakMode;
      _isRunning = false;
      _endTime = null;
      _completionDialogShown = false;
      _remainingSeconds = breakMode
          ? _breakDurationSeconds
          : _focusDurationSeconds;
    });

    try {
      await _notificationService.cancelFocusAlarm();
      await _notificationService.stopFocusAlarm();
    } catch (e) {
      debugPrint('Gagal mengganti mode alarm: $e');
    }

    await _restoreDnd();
  }

  // =========================================================
  // PENGATURAN DURASI
  // =========================================================

  Future<void> _openDurationSettings() async {
    final result = await showDialog<List<int>>(
      context: context,
      builder: (dialogContext) {
        return _DurationSettingsDialog(
          focusDurationSeconds: _focusDurationSeconds,
          breakDurationSeconds: _breakDurationSeconds,
        );
      },
    );

    if (result == null || !mounted) return;

    _timer?.cancel();

    setState(() {
      _focusDurationSeconds = result[0];
      _breakDurationSeconds = result[1];

      _isRunning = false;
      _endTime = null;
      _completionDialogShown = false;
      _remainingSeconds = _currentDurationSeconds;
    });

    try {
      await _notificationService.cancelFocusAlarm();
      await _notificationService.stopFocusAlarm();
    } catch (e) {
      debugPrint('Gagal memperbarui durasi alarm: $e');
    }

    await _restoreDnd();
  }

  String _formatTime(int seconds) {
    final safe = seconds.clamp(0, 999999).toInt();

    final hours = (safe ~/ 3600).toString().padLeft(2, '0');

    final minutes = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');

    final secs = (safe % 60).toString().padLeft(2, '0');

    return '$hours:$minutes:$secs';
  }

  // =========================================================
  // TIMER SELESAI
  // =========================================================

  Future<void> _handleSessionComplete() async {
    if (_completionDialogShown || !mounted) return;

    _completionDialogShown = true;

    await _restoreDnd();

    if (!mounted) return;

    final title = _isBreak
        ? '☕ Waktu Istirahat Selesai!'
        : '🎉 Sesi Belajar Selesai!';

    final body = _isBreak
        ? 'Yuk kembali fokus belajar materi selanjutnya!'
        : 'Kerja luar biasa! Istirahatlah sejenak selama ${_formatTime(_breakDurationSeconds)}.';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);

              try {
                await _notificationService.stopFocusAlarm();
              } catch (e) {
                debugPrint('Gagal menghentikan alarm: $e');
              }

              if (mounted) {
                await _switchMode(!_isBreak);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: Text(
              _isBreak ? 'Mulai Belajar' : 'Mulai Istirahat',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // KEMBALI
  // =========================================================

  Future<void> _handleBack() async {
    if (_isRunning) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Keluar dari Mode Fokus?'),
          content: const Text(
            'Timer akan dijeda dan Mode Jangan Ganggu akan dikembalikan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Keluar'),
            ),
          ],
        ),
      );

      if (leave != true || !mounted) return;

      await _pauseTimer();
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  // =========================================================
  // TAMPILAN UTAMA
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final totalDuration = _currentDurationSeconds;

    final progress = totalDuration <= 0
        ? 0.0
        : (1.0 - (_remainingSeconds / totalDuration))
              .clamp(0.0, 1.0)
              .toDouble();

    final foregroundColor = _isBreak ? AppColors.textPrimary : Colors.white;

    return Scaffold(
      backgroundColor: _isBreak
          ? const Color(0xFFF0FDF4)
          : const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: foregroundColor),
          onPressed: _handleBack,
        ),
        title: Text(
          _isBreak ? '☕ Waktu Istirahat' : '⚡ Mode Fokus Belajar',
          style: TextStyle(color: foregroundColor, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.tune, color: foregroundColor),
            tooltip: 'Atur Durasi',
            onPressed: _openDurationSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: ChoiceChip(
                      label: Text(
                        'Belajar (${_formatTime(_focusDurationSeconds)})',
                      ),
                      selected: !_isBreak,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(
                        color: !_isBreak ? Colors.white : Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (_) => _switchMode(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: ChoiceChip(
                      label: Text(
                        'Istirahat (${_formatTime(_breakDurationSeconds)})',
                      ),
                      selected: _isBreak,
                      selectedColor: Colors.teal,
                      labelStyle: TextStyle(
                        color: _isBreak ? Colors.white : Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (_) => _switchMode(true),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 36),

              // TIMER
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 250,
                    height: 250,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 10,
                      backgroundColor: _isBreak
                          ? Colors.grey.shade300
                          : Colors.white24,
                      color: _isBreak ? Colors.teal : AppColors.primaryLight,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(_remainingSeconds),
                        style: TextStyle(
                          fontSize: 43,
                          fontWeight: FontWeight.bold,
                          color: foregroundColor,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isRunning ? 'Sedang Berjalan...' : 'Timer Berhenti',
                        style: TextStyle(
                          color: _isBreak
                              ? Colors.grey.shade600
                              : Colors.white60,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 40),

              // TOMBOL KONTROL
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isRunning ? _pauseTimer : _startTimer,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isRunning
                          ? Colors.amber.shade700
                          : AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 25,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    icon: Icon(
                      _isRunning ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                    ),
                    label: Text(
                      _isRunning ? 'Jeda' : 'Mulai',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _resetTimer,
                    icon: Icon(Icons.refresh, color: foregroundColor, size: 28),
                    tooltip: 'Reset Timer',
                  ),
                  IconButton(
                    onPressed: _openDurationSettings,
                    icon: Icon(
                      Icons.settings_outlined,
                      color: foregroundColor,
                      size: 26,
                    ),
                    tooltip: 'Ubah Durasi',
                  ),
                ],
              ),

              const SizedBox(height: 30),

              // STATUS DND
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isBreak
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isRunning && !_isBreak
                          ? Icons.notifications_off
                          : Icons.notifications_active_outlined,
                      color: _isRunning && !_isBreak
                          ? Colors.green
                          : (_isBreak ? Colors.grey.shade700 : Colors.white70),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isRunning && !_isBreak
                            ? 'Mode Jangan Ganggu sedang aktif'
                            : 'Mode Jangan Ganggu tidak aktif',
                        style: TextStyle(
                          color: _isBreak
                              ? AppColors.textSecondary
                              : Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // TIPS
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _isBreak
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lightbulb_outline,
                      color: AppColors.primaryLight,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isBreak
                            ? 'Minum air putih, regangkan otot leher, dan hindari layar HP agar matamu rileks.'
                            : 'Jauhkan distraksi media sosial dan fokus tuntas pada satu tugas hingga alarm berbunyi!',
                        style: TextStyle(
                          color: _isBreak
                              ? AppColors.textSecondary
                              : Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================
// DIALOG PENGATURAN DURASI
// =============================================================

class _DurationSettingsDialog extends StatefulWidget {
  final int focusDurationSeconds;
  final int breakDurationSeconds;

  const _DurationSettingsDialog({
    required this.focusDurationSeconds,
    required this.breakDurationSeconds,
  });

  @override
  State<_DurationSettingsDialog> createState() =>
      _DurationSettingsDialogState();
}

class _DurationSettingsDialogState extends State<_DurationSettingsDialog> {
  late final TextEditingController focusHour;
  late final TextEditingController focusMinute;
  late final TextEditingController focusSecond;

  late final TextEditingController breakHour;
  late final TextEditingController breakMinute;
  late final TextEditingController breakSecond;

  String? errorMessage;

  @override
  void initState() {
    super.initState();

    final focus = _splitDuration(widget.focusDurationSeconds);
    final rest = _splitDuration(widget.breakDurationSeconds);

    focusHour = TextEditingController(text: focus[0]);
    focusMinute = TextEditingController(text: focus[1]);
    focusSecond = TextEditingController(text: focus[2]);

    breakHour = TextEditingController(text: rest[0]);
    breakMinute = TextEditingController(text: rest[1]);
    breakSecond = TextEditingController(text: rest[2]);
  }

  List<String> _splitDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;

    return [
      hours.toString().padLeft(2, '0'),
      minutes.toString().padLeft(2, '0'),
      secs.toString().padLeft(2, '0'),
    ];
  }

  int _readValue(TextEditingController controller) {
    return int.tryParse(controller.text) ?? 0;
  }

  Widget _timeInput({
    required TextEditingController controller,
    required String label,
  }) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 6),
          SizedBox(
            height: 48,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              decoration: InputDecoration(
                hintText: '00',
                counterText: '',
                filled: true,
                fillColor: Colors.grey.withValues(alpha: 0.10),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _durationInput({
    required String title,
    required TextEditingController hour,
    required TextEditingController minute,
    required TextEditingController second,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _timeInput(controller: hour, label: 'Jam'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5),
              child: Text(':', style: TextStyle(fontSize: 22)),
            ),
            _timeInput(controller: minute, label: 'Menit'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5),
              child: Text(':', style: TextStyle(fontSize: 22)),
            ),
            _timeInput(controller: second, label: 'Detik'),
          ],
        ),
      ],
    );
  }

  void _applyDuration() {
    final fh = _readValue(focusHour);
    final fm = _readValue(focusMinute);
    final fs = _readValue(focusSecond);

    final bh = _readValue(breakHour);
    final bm = _readValue(breakMinute);
    final bs = _readValue(breakSecond);

    final valid =
        fh <= 23 && bh <= 23 && fm <= 59 && fs <= 59 && bm <= 59 && bs <= 59;

    final focusTotal = (fh * 3600) + (fm * 60) + fs;
    final breakTotal = (bh * 3600) + (bm * 60) + bs;

    if (!valid || focusTotal < 1 || breakTotal < 1) {
      setState(() {
        errorMessage = 'Durasi tidak valid. Minimal 1 detik dan pastikan angka sesuai batas.';
      });
      return;
    }

    Navigator.of(context).pop([focusTotal, breakTotal]);
  }

  @override
  void dispose() {
    focusHour.dispose();
    focusMinute.dispose();
    focusSecond.dispose();

    breakHour.dispose();
    breakMinute.dispose();
    breakSecond.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Atur Durasi Waktu',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _durationInput(
              title: 'Durasi Belajar',
              hour: focusHour,
              minute: focusMinute,
              second: focusSecond,
            ),
            const Divider(height: 30),
            _durationInput(
              title: 'Durasi Istirahat',
              hour: breakHour,
              minute: breakMinute,
              second: breakSecond,
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                errorMessage!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Masukkan angka 00–23 untuk jam dan 00–59 untuk menit serta detik.',
              style: TextStyle(color: Colors.grey, fontSize: 11),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: _applyDuration,
          child: const Text('Terapkan', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
