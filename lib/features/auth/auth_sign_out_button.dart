import 'package:flutter/material.dart';

import '../../core/errors/app_error.dart';
import '../../services/supabase_service.dart';

class AuthSignOutButton extends StatelessWidget {
  const AuthSignOutButton({super.key});

  Future<void> _signOut(BuildContext context) async {
    try {
      await SupabaseService.instance.signOut();
    } on AppError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: () => _signOut(context),
      child: const Text('تسجيل الخروج'),
    );
  }
}
