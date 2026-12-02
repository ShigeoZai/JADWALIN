import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/main_navigation_screen.dart';
import 'services/firestore_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  // Debug provider hanya untuk build pengembangan. Build release menggunakan
  // Play Integrity agar token debug tidak dipakai pada aplikasi produksi.
  await FirebaseAppCheck.instance.activate(
    androidProvider: kReleaseMode
        ? AndroidProvider.playIntegrity
        : AndroidProvider.debug,
  );

  await initializeDateFormatting('id_ID', null);
  Intl.defaultLocale = 'id_ID';

  runApp(const JadwalinApp());
}

class JadwalinApp extends StatelessWidget {
  const JadwalinApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JADWALIN',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _syncedUid;
  late final Stream<User?> _authStateStream;

  @override
  void initState() {
    super.initState();
    _authStateStream = FirebaseAuth.instance.authStateChanges();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStateStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        if (snapshot.hasData) {
          final user = snapshot.data!;

          if (_syncedUid != user.uid) {
            _syncedUid = user.uid;

            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (!mounted) return;

              try {
                await FirestoreService().syncAllNotifications();
              } catch (e) {
                debugPrint('Sinkronisasi notifikasi gagal: $e');
              }
            });
          }

          return const MainNavigationScreen();
        }

        _syncedUid = null;

        return const LoginScreen();
      },
    );
  }
}
