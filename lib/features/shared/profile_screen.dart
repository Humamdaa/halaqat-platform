import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';
import '../../models/domain.dart';
import '../../services/supabase_service.dart';
import '../auth/auth_sign_out_button.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final service = SupabaseService.instance;
  String? _loadError;
  Membership? membership;
  Map<String, dynamic>? profile;
  Map<String, dynamic>? detail;

  final name = TextEditingController();
  final username = TextEditingController();
  final whatsapp = TextEditingController();
  final father = TextEditingController();
  final mother = TextEditingController();
  final parentWhatsapp = TextEditingController();
  final studentWhatsapp = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => _loadError = null);
    try {
      final m = await service.currentMembership();
      if (m == null) throw AppError.permission;
      final p = await service.currentProfile();
      if (p == null) throw AppError.unexpected;
      Map<String, dynamic>? d;
      if (m.role == AppRole.teacher) d = await service.teacherMe();
      if (m.role == AppRole.student) d = await service.studentMe();
      final raw = await service.activeMembershipRaw();

      if (!mounted) return;
      setState(() {
        membership = m;
        profile = p;
        detail = d;
        name.text = p['full_name']?.toString() ?? '';
        username.text = p['username']?.toString() ?? '';
        if (m.role == AppRole.teacher) {
          father.text = d?['father_name']?.toString() ?? '';
          whatsapp.text = d?['whatsapp']?.toString() ?? '';
        } else if (m.role == AppRole.student) {
          father.text = d?['father_name']?.toString() ?? '';
          mother.text = d?['mother_name']?.toString() ?? '';
          parentWhatsapp.text = d?['parent_whatsapp']?.toString() ?? '';
          studentWhatsapp.text = d?['student_whatsapp']?.toString() ?? '';
        } else if (m.role == AppRole.supervisor) {
          whatsapp.text = raw?['contact_whatsapp']?.toString() ?? '';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _loadError = AppError.from(error).message);
    }
  }

  Future<void> save() async {
    try {
      await service.updateProfile({
        'full_name': name.text.trim(),
        'username': username.text.trim(),
      });

      if (membership?.role == AppRole.teacher) {
        await service.updateTeacherMe({
          'father_name': father.text.trim(),
          'whatsapp': whatsapp.text.trim(),
        });
      } else if (membership?.role == AppRole.student) {
        await service.updateStudentMe({
          'father_name': father.text.trim(),
          'mother_name': mother.text.trim(),
          'parent_whatsapp': parentWhatsapp.text.trim(),
          'student_whatsapp': studentWhatsapp.text.trim().isEmpty
              ? null
              : studentWhatsapp.text.trim(),
        });
      } else if (membership?.role == AppRole.supervisor) {
        await service.updateSupervisorWhatsapp(whatsapp.text.trim());
      }

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تم الحفظ')));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppError.from(error).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError case final message?) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            TextButton(onPressed: load, child: const Text('إعادة المحاولة')),
            const AuthSignOutButton(),
          ],
        ),
      );
    }
    if (profile == null || membership == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('معلوماتي',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'الاسم الكامل')),
      const SizedBox(height: 8),
      TextField(
          controller: username,
          decoration: const InputDecoration(labelText: 'اسم المستخدم')),
      if (membership!.role == AppRole.supervisor) ...[
        const SizedBox(height: 8),
        TextField(
            controller: whatsapp,
            decoration: const InputDecoration(labelText: 'رقم واتساب المشرف')),
      ],
      if (membership!.role == AppRole.teacher) ...[
        const SizedBox(height: 8),
        TextField(
            controller: father,
            decoration: const InputDecoration(labelText: 'اسم الأب')),
        const SizedBox(height: 8),
        TextField(
            controller: whatsapp,
            decoration: const InputDecoration(labelText: 'رقم واتساب الأستاذ')),
      ],
      if (membership!.role == AppRole.student) ...[
        const SizedBox(height: 8),
        TextField(
            controller: father,
            decoration: const InputDecoration(labelText: 'اسم الأب')),
        const SizedBox(height: 8),
        TextField(
            controller: mother,
            decoration: const InputDecoration(labelText: 'اسم الأم')),
        const SizedBox(height: 8),
        TextField(
            controller: studentWhatsapp,
            decoration:
                const InputDecoration(labelText: 'واتساب الطالب (اختياري)')),
        const SizedBox(height: 8),
        TextField(
            controller: parentWhatsapp,
            decoration:
                const InputDecoration(labelText: 'واتساب أحد الوالدين')),
      ],
      const SizedBox(height: 12),
      FilledButton(onPressed: save, child: const Text('حفظ')),
      const SizedBox(height: 18),
      const AuthSignOutButton(),
    ]);
  }
}
