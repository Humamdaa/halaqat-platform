import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/errors/app_error.dart';

import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'features/auth/auth_gate.dart';
import 'features/auth/join_registration_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (_) => const Center(
        child: Text(
          'حدث خطأ غير متوقع.',
          textDirection: TextDirection.rtl,
        ),
      );
  ErrorWidget.builder = (_) => const Center(
        child: Text(
          'حدث خطأ غير متوقع.',
          textDirection: TextDirection.rtl,
        ),
      );

  try {
    await dotenv.load(fileName: '.env');

    AppConfig.validate();

    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );

    runApp(const HalaqatApp());
  } catch (error) {
    runApp(StartupErrorApp(error: AppError.from(error)));
  }
}

class HalaqatApp extends StatelessWidget {
  const HalaqatApp({super.key});

  String? _joinTokenFromUrl() {
    final uri = Uri.base;

    // Supports:
    // https://domain.com/join/TOKEN
    final segments = uri.pathSegments;

    if (segments.length >= 2 &&
        segments[0] == 'join' &&
        segments[1].trim().isNotEmpty) {
      return Uri.decodeComponent(
        segments[1].trim(),
      );
    }

    // Also supports hash-style URLs if needed:
    // https://domain.com/#/join/TOKEN
    final fragment = uri.fragment;

    if (fragment.isNotEmpty) {
      final cleanFragment =
          fragment.startsWith('/') ? fragment.substring(1) : fragment;

      final fragmentSegments =
          cleanFragment.split('/').where((e) => e.isNotEmpty).toList();

      if (fragmentSegments.length >= 2 &&
          fragmentSegments[0] == 'join' &&
          fragmentSegments[1].trim().isNotEmpty) {
        return Uri.decodeComponent(
          fragmentSegments[1].trim(),
        );
      }
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final joinToken = _joinTokenFromUrl();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Halaqat',
      theme: AppTheme.light(),
      home: joinToken != null
          ? JoinRegistrationScreen(
              token: joinToken,
            )
          : const AuthGate(),
    );
  }
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({
    super.key,
    required this.error,
  });

  final AppError error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: ListView(
                children: [
                  const Text(
                    'تعذر تشغيل التطبيق',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(error.message),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
