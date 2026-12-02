import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/task_model.dart';
import '../services/firestore_service.dart';
import 'task_detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _searchController = TextEditingController();

  String _period = 'Semua';
  late final Stream<List<TaskModel>> _tasksStream;

  @override
  void initState() {
    super.initState();
    _tasksStream = _firestoreService.streamTasks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openTask(TaskModel task) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(task: task)),
    );
  }

  Future<void> _restoreTask(TaskModel task) async {
    try {
      await _firestoreService.toggleTaskCompleted(task.id, false);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tugas "${task.title}" dikembalikan ke daftar aktif.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengembalikan tugas: $e')));
    }
  }

  bool _matchesPeriod(TaskModel task) {
    final now = DateTime.now();
    final completedDate = task.completedAt ?? task.deadline;

    if (_period == 'Hari ini') {
      return completedDate.year == now.year &&
          completedDate.month == now.month &&
          completedDate.day == now.day;
    }

    if (_period == 'Minggu ini') {
      final startOfWeek = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: now.weekday - 1));

      final endOfWeek = startOfWeek.add(const Duration(days: 7));

      return !completedDate.isBefore(startOfWeek) &&
          completedDate.isBefore(endOfWeek);
    }

    if (_period == 'Bulan ini') {
      return completedDate.year == now.year &&
          completedDate.month == now.month;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text(
          'Riwayat Pengerjaan',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: StreamBuilder<List<TaskModel>>(
        stream: _tasksStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Gagal memuat riwayat tugas.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final completedTasks = (snapshot.data ?? [])
              .where((task) => task.isCompleted)
              .toList();

          final query = _searchController.text.trim().toLowerCase();

          final filteredTasks = completedTasks.where((task) {
            final matchesSearch =
                task.title.toLowerCase().contains(query) ||
                task.subject.toLowerCase().contains(query) ||
                task.description.toLowerCase().contains(query);

            return matchesSearch && _matchesPeriod(task);
          }).toList()
            ..sort((a, b) => (b.completedAt ?? b.deadline)
                .compareTo(a.completedAt ?? a.deadline));

          return ListView(
            key: const PageStorageKey<String>('jadwalin_history_list'),
            padding: const EdgeInsets.all(16),
            children: [
              _buildStatistics(completedTasks),

              const SizedBox(height: 20),

              const Text(
                'Cari Riwayat',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),

              const SizedBox(height: 8),

              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Cari nama tugas atau mata pelajaran...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              const Text(
                'Periode Penyelesaian',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),

              const SizedBox(height: 8),

              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['Semua', 'Hari ini', 'Minggu ini', 'Bulan ini']
                      .map((period) {
                        final selected = _period == period;

                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(period),
                            selected: selected,
                            selectedColor: AppColors.primarySurface,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            onSelected: (_) {
                              setState(() => _period = period);
                            },
                          ),
                        );
                      })
                      .toList(),
                ),
              ),

              const SizedBox(height: 18),

              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Tugas Selesai',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${filteredTasks.length} tugas',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              if (filteredTasks.isEmpty)
                _buildEmptyState(completedTasks.isEmpty)
              else
                ...filteredTasks.map(_buildHistoryCard),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatistics(List<TaskModel> tasks) {
    final total = tasks.length;

    final highPriority = tasks
        .where((task) => task.priority == TaskPriority.tinggi)
        .length;

    final mediumPriority = tasks
        .where((task) => task.priority == TaskPriority.sedang)
        .length;

    final lowPriority = tasks
        .where((task) => task.priority == TaskPriority.rendah)
        .length;

    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pencapaian Tugas',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.emoji_events_outlined,
                  color: AppColors.primary,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$total tugas',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    const Text(
                      'Total tugas diselesaikan',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 26),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _priorityCount('Tinggi', highPriority, Colors.red),
                _priorityCount('Sedang', mediumPriority, Colors.orange),
                _priorityCount('Rendah', lowPriority, Colors.green),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _priorityCount(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(TaskModel task) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: () => _openTask(task),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        leading: IconButton(
          icon: const Icon(
            Icons.check_circle,
            color: AppColors.primary,
            size: 27,
          ),
          tooltip: 'Kembalikan ke tugas aktif',
          onPressed: () => _restoreTask(task),
        ),
        title: Text(
          task.title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            decoration: TextDecoration.lineThrough,
            color: AppColors.textSecondary,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.subject,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Deadline: ${DateFormat('dd MMM yyyy, HH:mm').format(task.deadline)}',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                ),
              ),
              if (task.checklist.isNotEmpty)
                Text(
                  'Checklist: ${task.completedChecklistCount}/${task.totalChecklistCount} langkah',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.primary,
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                'Diselesaikan: ${DateFormat('dd MMM yyyy, HH:mm').format(task.completedAt ?? task.deadline)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        trailing: const Icon(
          Icons.undo,
          color: AppColors.textSecondary,
          size: 18,
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool hasNoHistory) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 45, horizontal: 20),
      child: Column(
        children: [
          Icon(
            hasNoHistory ? Icons.history_edu_rounded : Icons.search_off,
            size: 60,
            color: AppColors.primaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            hasNoHistory
                ? 'Belum Ada Riwayat Tugas'
                : 'Riwayat Tidak Ditemukan',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            hasNoHistory
                ? 'Tugas yang sudah kamu selesaikan akan muncul di sini.'
                : 'Coba ubah kata kunci pencarian atau periode yang dipilih.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
