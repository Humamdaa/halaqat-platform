import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';

class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            body: Center(
                child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.hourglass_top_rounded, size: 72),
            const SizedBox(height: 12),
            const Text('طلبك قيد المراجعة',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
                'بعد موافقة مشرف المسجد وإسنادك إلى الحلقة ستتمكن من استخدام التطبيق.',
                textAlign: TextAlign.center),
            const SizedBox(height: 18),
            OutlinedButton(
                onPressed: SupabaseService.instance.signOut,
                child: const Text('تسجيل الخروج')),
          ]),
        ))),
      );
}
