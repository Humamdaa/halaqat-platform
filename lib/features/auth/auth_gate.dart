import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/app_error.dart';
import '../../models/domain.dart';
import '../../services/offline_session_service.dart';
import '../../services/supabase_service.dart';
import '../student/student_home.dart';
import '../supervisor/supervisor_home.dart';
import '../teacher/teacher_home.dart';
import 'auth_sign_out_button.dart';
import 'login_screen.dart';
import 'pending_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _service = SupabaseService.instance;
  late final StreamSubscription<AuthState> _subscription;
  Future<({Membership? data, AppError? error})>? _membership;
  AppError? _authError;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    final auth = _service.client.auth;
    if (auth.currentSession != null) {
      _membership = _loadMembership();
    }
    _subscription = auth.onAuthStateChange.listen((state) {
      setState(() {
        _authError = state.signOutReason == SignOutReason.sessionExpired
            ? AppError.sessionExpired
            : null;
        if (state.session == null) {
          _membership = null;
        } else if (state.event != AuthChangeEvent.initialSession ||
            _membership == null) {
          _membership = _loadMembership();
        }
      });
    }, onError: (Object error) {
      final failure = AppError.from(error);
      if (auth.currentSession != null &&
          (failure == AppError.network || failure == AppError.timeout)) {
        setState(() => _membership = _loadMembership());
        return;
      }
      setState(() => _authError = failure);
    });
  }

  Future<({Membership? data, AppError? error})> _loadMembership() async {
    final uid = _service.userId;
    try {
      final member = await _service.currentMembership().timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw AppError.timeout,
          );
      if (uid != null && member?.role != AppRole.teacher) {
        try {
          await SessionStore.forget(uid);
        } catch (e) {
          debugPrint('Roster invalidation: ${e.runtimeType}');
        }
      }
      return (data: member, error: null);
    } on AppError catch (error) {
      if (uid != null && (error == AppError.network || error == AppError.timeout)) {
        try {
          final cached = await SessionStore.restore(uid);
          if (cached != null && uid == _service.userId) {
            return (data: cached, error: null);
          }
        } catch (e) {
          debugPrint('Roster restore: ${e.runtimeType}');
        }
      }
      return (data: null, error: error);
    }
  }

  Future<void> _retryAuth() async {
    setState(() => _refreshing = true);
    try {
      await _service.refreshSession();
    } on AppError catch (error) {
      if (mounted) setState(() => _authError = error);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  Widget _errorScreen(AppError error, VoidCallback? retry) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error.message, textAlign: TextAlign.center),
                if (error != AppError.sessionExpired)
                  TextButton(
                    onPressed: retry,
                    child: const Text('إعادة المحاولة'),
                  ),
                const AuthSignOutButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_service.client.auth.currentSession == null) {
      return LoginScreen(key: ValueKey(_authError), initialError: _authError);
    }
    final authError = _authError;
    if (authError != null) {
      return _errorScreen(authError, _refreshing ? null : _retryAuth);
    }
    return FutureBuilder<({Membership? data, AppError? error})>(
      future: _membership,
      builder: (context, snapshot) {
        final previous = snapshot.data?.data;
        final keepTeacher = previous?.role == AppRole.teacher &&
            previous?.profileId == _service.userId;
        if (snapshot.connectionState != ConnectionState.done && !keepTeacher) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data?.error case final error?) {
          return _errorScreen(
            error,
            () => setState(() => _membership = _loadMembership()),
          );
        }
        final membership = snapshot.data?.data;
        if (membership == null) return const PendingScreen();
        return switch (membership.role) {
          AppRole.supervisor => SupervisorHome(membership: membership),
          AppRole.teacher => TeacherHome(
              key: ValueKey(membership.id), membership: membership),
          AppRole.student => StudentHome(membership: membership),
        };
      },
    );
  }
}
