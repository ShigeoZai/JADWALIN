import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_colors.dart';
import '../models/task_model.dart';
import '../services/firestore_service.dart';
import 'add_task_screen.dart';
import 'task_detail_screen.dart';

class TaskScreen extends StatefulWidget {
  const TaskScreen({super.key});

  @override
  State<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends State<TaskScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _searchController = TextEditingController();

  late final Stream<List<TaskModel>> _tasksStream;

  Timer? _searchDebounce;

  String _selectedFilter = 'Semua';
  String _selectedStatus = 'Semua';
  String _sortBy = 'Deadline terdekat';

  @override
  void initState() {
    super.initState();
    _tasksStream = _firestoreService.streamTasks();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Color _getPriorityColor(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.tinggi:
        return AppColors.priorityHigh;
      case TaskPriority.sedang:
        return AppColors.priorityMedium;
      case TaskPriority.rendah:
        return AppColors.priorityLow;
    }
  }

  bool _isOverdue(DateTime deadline) => _deadlineGroup(deadline) == 'Terlambat';

  String _deadlineGroup(DateTime deadline) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(deadline.year, deadline.month, deadline.day);

    // Deadline yang sudah lewat pada hari ini tetap masuk grup Hari Ini.
    // Status terlambat ditentukan berdasarkan tanggal kalender, bukan jam.
    if (date.isBefore(today)) return 'Terlambat';
    if (date == today) return 'Hari Ini';
    if (date == today.add(const Duration(days: 1))) return 'Besok';

    return 'Mendatang';
  }

  void _confirmDeleteTask(TaskModel task) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'Hapus Tugas?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Apakah kamu yakin ingin menghapus "${task.title}" secara permanen?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogContext);

              try {
                await _firestoreService.deleteTask(task.id);

                if (!mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Tugas berhasil dihapus.')),
                );
              } catch (e) {
                if (!mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Gagal menghapus tugas: $e')),
                );
              }
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _openTask(TaskModel task) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailScreen(task: task)),
    );
  }

  // Membuka form edit dengan data tugas yang sudah terisi.
  Future<void> _editTask(TaskModel task) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddTaskScreen(task: task)),
    );
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();

    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {});
  }

  void _resetFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _selectedFilter = 'Semua';
      _selectedStatus = 'Semua';
      _sortBy = 'Deadline terdekat';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text(
          'Daftar Tugas & PR',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.playlist_add,
              color: AppColors.primary,
              size: 28,
            ),
            tooltip: 'Tambah Tugas',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddTaskScreen()),
              );
            },
          ),
        ],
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
                  'Gagal memuat tugas.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final allTasks = snapshot.data ?? [];

          final activeTasks = allTasks
              .where((task) => !task.isCompleted)
              .toList();

          final completedTasks = allTasks
              .where((task) => task.isCompleted)
              .length;

          final inProgressTasks = activeTasks
              .where((task) => task.status == TaskStatus.proses)
              .length;

          final overdueTasks = activeTasks
              .where((task) => _isOverdue(task.deadline))
              .length;

          final query = _searchController.text.trim().toLowerCase();

          var filteredTasks = activeTasks.where((task) {
            final matchesSearch =
                task.title.toLowerCase().contains(query) ||
                task.subject.toLowerCase().contains(query) ||
                task.description.toLowerCase().contains(query) ||
                task.notes.toLowerCase().contains(query);

            final matchesPriority =
                _selectedFilter == 'Semua' ||
                task.priority.name == _selectedFilter.toLowerCase();

            final matchesStatus =
                _selectedStatus == 'Semua' ||
                (_selectedStatus == 'Belum' &&
                    task.status == TaskStatus.belum) ||
                (_selectedStatus == 'Proses' &&
                    task.status == TaskStatus.proses);

            return matchesSearch && matchesPriority && matchesStatus;
          }).toList();

          if (_sortBy == 'Deadline terdekat') {
            filteredTasks.sort((a, b) => a.deadline.compareTo(b.deadline));
          } else if (_sortBy == 'Prioritas tertinggi') {
            const priorityOrder = {
              TaskPriority.tinggi: 0,
              TaskPriority.sedang: 1,
              TaskPriority.rendah: 2,
            };

            filteredTasks.sort(
              (a, b) => priorityOrder[a.priority]!.compareTo(
                priorityOrder[b.priority]!,
              ),
            );
          } else if (_sortBy == 'Nama tugas') {
            filteredTasks.sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            );
          }

          final groups = <String, List<TaskModel>>{
            'Terlambat': [],
            'Hari Ini': [],
            'Besok': [],
            'Mendatang': [],
          };

          for (final task in filteredTasks) {
            groups[_deadlineGroup(task.deadline)]!.add(task);
          }

          return ListView(
            key: const PageStorageKey<String>('jadwalin_task_list'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            children: [
              _buildSummary(
                activeTasks.length,
                inProgressTasks,
                overdueTasks,
                completedTasks,
              ),

              const SizedBox(height: 20),

              const Text(
                'Cari Tugas',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),

              const SizedBox(height: 8),

              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Cari nama tugas atau mata pelajaran...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 18),

              _buildFilterSection(),

              const SizedBox(height: 14),

              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Daftar Pengerjaan',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _sortBy,
                      icon: const Icon(Icons.sort, color: AppColors.primary),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textPrimary,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Deadline terdekat',
                          child: Text('Deadline'),
                        ),
                        DropdownMenuItem(
                          value: 'Prioritas tertinggi',
                          child: Text('Prioritas'),
                        ),
                        DropdownMenuItem(
                          value: 'Nama tugas',
                          child: Text('Nama'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _sortBy = value);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              if (filteredTasks.isEmpty)
                _buildEmptyState()
              else
                ...groups.entries
                    .where((entry) => entry.value.isNotEmpty)
                    .map((entry) => _buildTaskGroup(entry.key, entry.value)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummary(int active, int inProgress, int overdue, int completed) {
    return Card(
      elevation: 1,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ringkasan Tugas',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _summaryItem(
                  'Aktif',
                  active,
                  AppColors.primary,
                  Icons.assignment_outlined,
                ),
                _summaryItem(
                  'Proses',
                  inProgress,
                  Colors.blue,
                  Icons.pending_actions,
                ),
                _summaryItem(
                  'Terlambat',
                  overdue,
                  Colors.red,
                  Icons.warning_amber_rounded,
                ),
                _summaryItem(
                  'Selesai',
                  completed,
                  Colors.green,
                  Icons.check_circle_outline,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem(String label, int value, Color color, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Prioritas',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Semua', 'Tinggi', 'Sedang', 'Rendah'].map((filter) {
              final selected = _selectedFilter == filter;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(filter),
                  selected: selected,
                  selectedColor: AppColors.primarySurface,
                  labelStyle: TextStyle(
                    color: selected
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: (_) {
                    setState(() => _selectedFilter = filter);
                  },
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: selected ? AppColors.primary : AppColors.border,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Status',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Semua', 'Belum', 'Proses'].map((status) {
              final selected = _selectedStatus == status;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(status),
                  selected: selected,
                  selectedColor: AppColors.primarySurface,
                  labelStyle: TextStyle(
                    color: selected
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontSize: 12,
                  ),
                  onSelected: (_) {
                    setState(() => _selectedStatus = status);
                  },
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskGroup(String title, List<TaskModel> tasks) {
    final isLate = title == 'Terlambat';

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isLate)
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                  size: 18,
                )
              else
                const Icon(
                  Icons.calendar_today,
                  color: AppColors.primary,
                  size: 16,
                ),
              const SizedBox(width: 7),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isLate ? Colors.red : AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isLate
                      ? Colors.red.withValues(alpha: 0.10)
                      : AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${tasks.length}',
                  style: TextStyle(
                    color: isLate ? Colors.red : AppColors.primary,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ...tasks.map(_buildTaskCard),
        ],
      ),
    );
  }

  Widget _buildTaskCard(TaskModel task) {
    final priorityColor = _getPriorityColor(task.priority);
    final hasChecklist = task.checklist.isNotEmpty;
    final progress = task.progress;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openTask(task),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.more_vert,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (value) {
                      if (value == 'detail') {
                        _openTask(task);
                      } else if (value == 'edit') {
                        _editTask(task);
                      } else if (value == 'delete') {
                        _confirmDeleteTask(task);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'detail',
                        child: Text('Detail tugas'),
                      ),
                      PopupMenuItem(value: 'edit', child: Text('Edit tugas')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Hapus tugas'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                task.subject,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  _tag(task.priority.name.toUpperCase(), priorityColor),
                  _tag(
                    task.status == TaskStatus.proses
                        ? 'SEDANG DIKERJAKAN'
                        : 'BELUM DIMULAI',
                    task.status == TaskStatus.proses
                        ? Colors.blue
                        : AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.access_time,
                    size: 14,
                    color: _isOverdue(task.deadline)
                        ? Colors.red
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      DateFormat('dd MMM yyyy, HH:mm').format(task.deadline),
                      style: TextStyle(
                        fontSize: 11,
                        color: _isOverdue(task.deadline)
                            ? Colors.red
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              if (hasChecklist) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Progress checklist',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      '${task.completedChecklistCount}/${task.totalChecklistCount} • ${(progress * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: AppColors.primarySurface,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasFilter =
        _searchController.text.isNotEmpty ||
        _selectedFilter != 'Semua' ||
        _selectedStatus != 'Semua';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 50, horizontal: 20),
      child: Column(
        children: [
          Icon(
            hasFilter ? Icons.search_off : Icons.task_alt,
            size: 58,
            color: AppColors.primaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            hasFilter ? 'Tugas Tidak Ditemukan' : 'Tidak Ada Tugas Aktif',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            hasFilter ? 'Coba ubah kata kunci atau filter yang dipilih.' : 'Semua tugas sudah selesai atau belum ada tugas yang dicatat.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (hasFilter) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _resetFilters,
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: const Text('Reset Pencarian & Filter'),
            ),
          ] else ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddTaskScreen()),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Tugas'),
            ),
          ],
        ],
      ),
    );
  }
}
