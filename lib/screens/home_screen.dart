import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/task_model.dart';
import '../models/schedule_model.dart';
import '../services/firestore_service.dart';
import '../services/auth_service.dart';
import 'add_schedule_screen.dart';
import 'add_task_screen.dart';
import 'scan_schedule_screen.dart';
import 'task_screen.dart';
import 'task_detail_screen.dart';
import 'focus_mode_screen.dart';
import 'ai_assistant_screen.dart';
import '../widgets/open_scan_schedule_button.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigateToTab;

  const HomeScreen({super.key, this.onNavigateToTab});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FirestoreService _firestoreService = FirestoreService();

  late final Stream<List<ScheduleModel>> _todaySchedulesStream;
  late final Stream<List<TaskModel>> _tasksStream;

  @override
  void initState() {
    super.initState();
    // Stream dibuat sekali, bukan setiap build.
    _todaySchedulesStream = _firestoreService.streamTodaySchedules();
    _tasksStream = _firestoreService.streamTasks();
  }

  void _openTasks() {
    if (widget.onNavigateToTab != null) {
      widget.onNavigateToTab!(2);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TaskScreen()),
    );
  }

  Future<void> _confirmSignOut() async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Kamu perlu masuk kembali untuk mengakses JADWALIN.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (shouldSignOut == true && mounted) {
      await AuthService().signOut();
    }
  }

  void _openTaskDetail(TaskModel task) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailScreen(task: task)),
    );
  }

  String _formatDeadline(DateTime deadline) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(deadline.year, deadline.month, deadline.day);

    if (date == today) return 'Hari ini, ${DateFormat('HH:mm').format(deadline)}';
    if (date == today.add(const Duration(days: 1))) {
      return 'Besok, ${DateFormat('HH:mm').format(deadline)}';
    }
    return DateFormat('EEE, d MMM • HH:mm', 'id_ID').format(deadline);
  }

  bool _isOverdue(TaskModel task) {
    if (task.isCompleted) return false;
    return task.deadline.isBefore(DateTime.now());
  }

  Color _priorityColor(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.tinggi:
        return AppColors.priorityHigh;
      case TaskPriority.sedang:
        return AppColors.priorityMedium;
      case TaskPriority.rendah:
        return AppColors.priorityLow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!.trim().split(' ').first
        : 'Siswa';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 20,
        title: Row(
          children: [
            Image.asset(
              'assets/images/jadwalin_logo.png',
              width: 42,
              height: 42,
              fit: BoxFit.contain,
              semanticLabel: 'Logo JADWALIN',
            ),
            const SizedBox(width: 11),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('JADWALIN',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .3,
                    )),
                Text('Belajar lebih teratur',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    )),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout_rounded,
                color: AppColors.textSecondary),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<List<TaskModel>>(
          stream: _tasksStream,
          builder: (context, taskSnapshot) {
            final allTasks = taskSnapshot.data ?? const <TaskModel>[];
            final activeTasks = allTasks.where((task) => !task.isCompleted).toList()
              ..sort((a, b) => a.deadline.compareTo(b.deadline));
            final overdueCount = activeTasks.where(_isOverdue).length;
            final today = DateTime.now();
            final todayCount = activeTasks.where((task) =>
                task.deadline.year == today.year &&
                task.deadline.month == today.month &&
                task.deadline.day == today.day).length;
            final previewTasks = activeTasks.take(3).toList();

            return ListView(
              key: const PageStorageKey<String>('jadwalin_home_list'),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Text(
                  'Hai, $displayName! 👋',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Siapkan aktivitas dan target belajarmu.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 18),

                // Ringkasan ringkas membuat area beranda lebih informatif.
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF059669), Color(0xFF047857)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: .16),
                        blurRadius: 16,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SummaryMetric(
                          value: taskSnapshot.connectionState == ConnectionState.waiting
                              ? '—'
                              : '${activeTasks.length}',
                          label: 'Tugas aktif',
                          icon: Icons.assignment_outlined,
                        ),
                      ),
                      Container(width: 1, height: 42, color: Colors.white24),
                      Expanded(
                        child: _SummaryMetric(
                          value: taskSnapshot.connectionState == ConnectionState.waiting
                              ? '—'
                              : '$todayCount',
                          label: 'Deadline hari ini',
                          icon: Icons.today_rounded,
                        ),
                      ),
                      Container(width: 1, height: 42, color: Colors.white24),
                      Expanded(
                        child: _SummaryMetric(
                          value: taskSnapshot.connectionState == ConnectionState.waiting
                              ? '—'
                              : '$overdueCount',
                          label: 'Terlambat',
                          icon: Icons.warning_amber_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        label: 'Jadwal Baru',
                        icon: Icons.add_rounded,
                        color: AppColors.primary,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AddScheduleScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickAction(
                        label: 'Tambah Tugas',
                        icon: Icons.playlist_add_rounded,
                        color: const Color(0xFF065F46),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AddTaskScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OpenScanScheduleButton(
                  destinationBuilder: (_) => const ScanScheduleScreen(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FocusModeScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.timer_rounded, size: 18),
                        label: const Text('Mulai Fokus'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AiAssistantScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('AI Tutor'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                _SectionHeading(
                  title: 'Jadwal hari ini',
                  subtitle: DateFormat('EEEE, d MMMM', 'id_ID').format(DateTime.now()),
                  icon: Icons.calendar_month_rounded,
                  trailing: TextButton(
                    onPressed: () => widget.onNavigateToTab?.call(1),
                    child: const Text('Lihat semua'),
                  ),
                ),
                const SizedBox(height: 11),
                StreamBuilder<List<ScheduleModel>>(
                  stream: _todaySchedulesStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const _LoadingCard();
                    }
                    if (snapshot.hasError) {
                      return const _ErrorCard(
                        message: 'Jadwal belum dapat dimuat. Periksa koneksi internetmu.',
                      );
                    }
                    final schedules = snapshot.data ?? const <ScheduleModel>[];
                    if (schedules.isEmpty) {
                      return const _EmptyCard(
                        icon: Icons.event_available_rounded,
                        title: 'Belum ada jadwal hari ini',
                        subtitle: 'Jadwal kuliah atau kegiatanmu akan tampil di sini.',
                      );
                    }
                    final visibleSchedules = schedules.take(3).toList();
                    return Column(
                      children: [
                        ...visibleSchedules.map((schedule) => _ScheduleTile(
                          subject: schedule.subject,
                          time: '${schedule.startTime} – ${schedule.endTime}',
                          location: schedule.roomOrLocation,
                        )),
                        if (schedules.length > visibleSchedules.length)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                widget.onNavigateToTab?.call(1);
                              },
                              child: Text(' +${schedules.length - visibleSchedules.length} jadwal lainnya'),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),

                _SectionHeading(
                  title: 'Tugas yang perlu dikerjakan',
                  subtitle: activeTasks.isEmpty
                      ? 'Semua tugas sudah beres'
                      : '${activeTasks.length} tugas aktif',
                  icon: Icons.task_alt_rounded,
                  trailing: TextButton(
                    onPressed: _openTasks,
                    child: const Text('Lihat semua'),
                  ),
                ),
                const SizedBox(height: 11),

                if (taskSnapshot.connectionState == ConnectionState.waiting &&
                    !taskSnapshot.hasData)
                  const _LoadingCard()
                else if (taskSnapshot.hasError)
                  const _ErrorCard(
                    message: 'Tugas belum dapat dimuat. Periksa koneksi internetmu.',
                  )
                else if (activeTasks.isEmpty)
                  const _EmptyCard(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'Semua tugas beres!',
                    subtitle: 'Tugas yang sudah selesai tersimpan di menu Riwayat.',
                  )
                else ...[
                  if (overdueCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              color: AppColors.priorityHigh, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            '$overdueCount tugas melewati deadline',
                            style: const TextStyle(
                              color: AppColors.priorityHigh,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ...previewTasks.map((task) => _TaskPreviewTile(
                    task: task,
                    deadlineText: _formatDeadline(task.deadline),
                    priorityColor: _priorityColor(task.priority),
                    overdue: _isOverdue(task),
                    onTap: () => _openTaskDetail(task),
                  )),
                  if (activeTasks.length > previewTasks.length)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: OutlinedButton(
                        onPressed: _openTasks,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: Text(
                          'Lihat ${activeTasks.length - previewTasks.length} tugas lainnya',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;

  const _SummaryMetric({
    required this.value,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: Colors.white70, size: 18),
        const SizedBox(height: 7),
        Text(value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            )),
        const SizedBox(height: 2),
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 10)),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? trailing;

  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: AppColors.primary, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  )),
              Text(subtitle,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  )),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _ScheduleTile extends StatelessWidget {
  final String subject;
  final String time;
  final String location;

  const _ScheduleTile({
    required this.subject,
    required this.time,
    required this.location,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: .7)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.access_time_rounded,
                color: AppColors.primary, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    )),
                const SizedBox(height: 5),
                Text('$time  •  $location',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskPreviewTile extends StatelessWidget {
  final TaskModel task;
  final String deadlineText;
  final Color priorityColor;
  final bool overdue;
  final VoidCallback onTap;

  const _TaskPreviewTile({
    required this.task,
    required this.deadlineText,
    required this.priorityColor,
    required this.overdue,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border.withValues(alpha: .7)),
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 47,
                  decoration: BoxDecoration(
                    color: priorityColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          )),
                      const SizedBox(height: 5),
                      Text(task.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          )),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Icon(
                            overdue ? Icons.warning_amber_rounded : Icons.schedule_rounded,
                            size: 13,
                            color: overdue ? AppColors.priorityHigh : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              overdue ? 'Terlambat • $deadlineText' : deadlineText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: overdue ? AppColors.priorityHigh : AppColors.textSecondary,
                                fontSize: 10,
                                fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded,
                    color: AppColors.textSecondary, size: 21),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border.withValues(alpha: .8)),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 31),
          const SizedBox(height: 9),
          Text(title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              )),
          const SizedBox(height: 4),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                height: 1.4,
              )),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded,
              color: AppColors.textSecondary, size: 22),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 22),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
