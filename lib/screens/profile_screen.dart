import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/theme/app_colors.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../models/task_model.dart';
import '../models/schedule_model.dart';
import 'edit_profile_screen.dart';
import 'change_password_screen.dart';
import 'set_reminder_screen.dart';
import 'focus_mode_screen.dart';
import 'ai_assistant_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;
  late final Stream<List<TaskModel>> _tasksStream;
  late final Stream<List<ScheduleModel>> _todaySchedulesStream;

  // Hindari decode foto Base64 berulang setiap StreamBuilder memicu rebuild.
  String? _cachedPhotoBase64;
  ImageProvider? _cachedAvatar;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _profileStream = user == null
        ? const Stream.empty()
        : FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots();
    _tasksStream = _firestoreService.streamTasks();
    _todaySchedulesStream = _firestoreService.streamTodaySchedules();
  }

  // Menampilkan foto profil dalam ukuran penuh.
  void _showFullProfilePhoto(ImageProvider image) {
    Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(context),
              ),
              title: const Text(
                'Foto Profil',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            body: Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4,
                child: Image(
                  image: image,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(
                      Icons.broken_image,
                      color: Colors.white,
                      size: 60,
                    );
                  },
                ),
              ),
            ),
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: const Text(
          'Profil Siswa',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _profileStream,
        builder: (context, snapshot) {
          final data = snapshot.data?.data() as Map<String, dynamic>?;

          final displayName =
              (data?['fullName'] != null &&
                  data!['fullName'].toString().isNotEmpty)
              ? data['fullName'].toString()
              : (user?.displayName ?? 'Siswa JADWALIN');

          final schoolGrade = data?['schoolGrade'] ?? 'Siswa SMA/SMK';

          final email = user?.email ?? '-';

          // Foto galeri Base64 menjadi prioritas.
          final b64 = data?['photoBase64']?.toString() ?? '';
          final url = data?['photoUrl']?.toString() ?? user?.photoURL ?? '';

          if (_cachedPhotoBase64 != b64) {
            _cachedPhotoBase64 = b64;
            _cachedAvatar = null;

            if (b64.isNotEmpty) {
              try {
                _cachedAvatar = MemoryImage(base64Decode(b64));
              } catch (_) {
                _cachedAvatar = null;
              }
            }
          }

          // Gunakan hasil decode yang sudah tersimpan; fallback ke URL.
          ImageProvider? avatar = _cachedAvatar;
          if (avatar == null && url.isNotEmpty) {
            avatar = NetworkImage(url);
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Header Profil Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: avatar == null
                          ? null
                          : () => _showFullProfilePhoto(avatar!),
                      child: Hero(
                        tag: 'profile-photo',
                        child: CircleAvatar(
                          radius: 44,
                          backgroundColor: AppColors.primarySurface,
                          backgroundImage: avatar,
                          child: avatar == null
                              ? const Icon(
                                  Icons.person,
                                  size: 48,
                                  color: AppColors.primary,
                                )
                              : null,
                        ),
                      ),
                    ),

                    if (avatar != null) ...[
                      const SizedBox(height: 5),
                      const Text(
                        'Ketuk foto untuk melihat ukuran penuh',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    Text(
                      displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: AppColors.textPrimary,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      schoolGrade.toString(),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 2),

                    Text(
                      email,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),

                    const SizedBox(height: 14),

                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const EditProfileScreen(),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.edit,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      label: const Text(
                        'Edit Nama & Profil',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Statistik Ringkas
              StreamBuilder<List<TaskModel>>(
                stream: _tasksStream,
                builder: (context, taskSnap) {
                  final tasks = taskSnap.data ?? [];

                  final completed = tasks.where((t) => t.isCompleted).length;

                  final pending = tasks.where((t) => !t.isCompleted).length;

                  return StreamBuilder<List<ScheduleModel>>(
                    stream: _todaySchedulesStream,
                    builder: (context, schSnap) {
                      final schedules = schSnap.data ?? [];

                      return Row(
                        children: [
                          _buildStatCard(
                            'Jadwal',
                            schedules.length.toString(),
                            Icons.calendar_today,
                            Colors.blue,
                          ),
                          const SizedBox(width: 10),
                          _buildStatCard(
                            'Tugas Aktif',
                            pending.toString(),
                            Icons.assignment_late,
                            Colors.orange,
                          ),
                          const SizedBox(width: 10),
                          _buildStatCard(
                            'Tuntas',
                            completed.toString(),
                            Icons.task_alt,
                            AppColors.primary,
                          ),
                        ],
                      );
                    },
                  );
                },
              ),

              const SizedBox(height: 20),

              // Menu Pengaturan
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primarySurface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      title: const Text(
                        'JADWALIN AI Tutor',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      subtitle: const Text(
                        'Tanya PR, rumus & ngobrol bebas',
                        style: TextStyle(fontSize: 11),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AiAssistantScreen(),
                          ),
                        );
                      },
                    ),

                    const Divider(height: 1),

                    ListTile(
                      leading: const Icon(
                        Icons.lock_outline,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Ganti Kata Sandi',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ChangePasswordScreen(),
                          ),
                        );
                      },
                    ),

                    const Divider(height: 1),

                    ListTile(
                      leading: const Icon(Icons.alarm, color: Colors.orange),
                      title: const Text(
                        'Atur Pengingat & Alarm Belajar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SetReminderScreen(),
                          ),
                        );
                      },
                    ),

                    const Divider(height: 1),

                    ListTile(
                      leading: const Icon(
                        Icons.timer_outlined,
                        color: Colors.deepPurple,
                      ),
                      title: const Text(
                        'Mode Fokus Belajar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const FocusModeScreen(),
                          ),
                        );
                      },
                    ),

                    const Divider(height: 1),

                    ListTile(
                      leading: const Icon(Icons.logout, color: Colors.red),
                      title: const Text(
                        'Keluar dari Akun',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Konfirmasi Keluar'),
                            content: const Text(
                              'Apakah kamu yakin ingin keluar dari akun JADWALIN?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Batal'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                ),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  AuthService().signOut();
                                },
                                child: const Text(
                                  'Keluar',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String count,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              count,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
