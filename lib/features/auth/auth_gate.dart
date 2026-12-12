import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/domain.dart';
import '../../services/supabase_service.dart';
import 'login_screen.dart';
import 'pending_screen.dart';
import '../supervisor/supervisor_home.dart';
import '../teacher/teacher_home.dart';
import '../student/student_home.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (Supabase.instance.client.auth.currentSession == null) {
          return const LoginScreen();
        }
        return FutureBuilder<Membership?>(
          future: SupabaseService.instance.currentMembership(),
          builder: (context, m) {
            if (m.connectionState != ConnectionState.done) {
              return const Scaffold(
                  body: Center(child: CircularProgressIndicator()));
            }
            if (m.data == null) return const PendingScreen();
            return switch (m.data!.role) {
              AppRole.supervisor => SupervisorHome(membership: m.data!),
              AppRole.teacher => TeacherHome(membership: m.data!),
              AppRole.student => StudentHome(membership: m.data!),
            };
          },
        );
      },
    );
  }
}
