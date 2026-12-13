import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';
import '../../services/supabase_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialError});

  final AppError? initialError;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  late String? error = widget.initialError?.message;

  Future<void> login() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await SupabaseService.instance.signIn(username.text, password.text);
    } on AppError catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                const Icon(Icons.mosque_rounded, size: 64),
                const SizedBox(height: 12),
                const Text('منصة الحلقات',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
                const SizedBox(height: 22),
                TextField(
                    controller: username,
                    decoration:
                        const InputDecoration(labelText: 'اسم المستخدم')),
                const SizedBox(height: 10),
                TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة السر')),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: Colors.red))
                ],
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: loading ? null : login,
                    child: Text(loading ? 'جارٍ الدخول...' : 'تسجيل الدخول')),
                const SizedBox(height: 28),
                const Divider(),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
