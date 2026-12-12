import 'package:flutter/material.dart';

import '../../services/supabase_service.dart';
import 'auth_gate.dart';

class JoinRegistrationScreen extends StatefulWidget {
  const JoinRegistrationScreen({
    super.key,
    required this.token,
  });

  final String token;

  @override
  State<JoinRegistrationScreen> createState() => _JoinRegistrationScreenState();
}

class _JoinRegistrationScreenState extends State<JoinRegistrationScreen> {
  final service = SupabaseService.instance;

  final fullName = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();

  final father = TextEditingController();
  final mother = TextEditingController();

  final studentWhats = TextEditingController();
  final parentWhats = TextEditingController();

  final teacherWhats = TextEditingController();

  bool loadingInvite = true;
  bool submitting = false;

  String? error;

  String? mosqueName;
  String? mosqueId;
  String? role;
  String? joinLinkId;

  @override
  void initState() {
    super.initState();
    _resolveInvite();
  }

  Future<void> _resolveInvite() async {
    try {
      final result = await service.client.rpc(
        'resolve_join_link',
        params: {
          'p_token': widget.token,
        },
      );

      final rows = List<Map<String, dynamic>>.from(result as List);

      if (rows.isEmpty) {
        throw Exception(
          'رابط الانضمام غير صالح أو تم إيقافه.',
        );
      }

      final link = rows.first;

      if (!mounted) return;

      setState(() {
        mosqueName = link['mosque_name']?.toString();
        mosqueId = link['mosque_id']?.toString();
        role = link['role']?.toString();
        joinLinkId = link['join_link_id']?.toString();

        loadingInvite = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingInvite = false;
        error = _cleanError(e);
      });
    }
  }

  String _cleanError(Object e) {
    var text = e.toString();

    if (text.startsWith('Exception: ')) {
      text = text.substring('Exception: '.length);
    }

    return text;
  }

  String get roleLabel {
    if (role == 'teacher') {
      return 'أستاذ';
    }

    return 'طالب';
  }

  bool _validate() {
    if (fullName.text.trim().isEmpty) {
      error = 'يرجى إدخال الاسم الكامل.';
      return false;
    }

    if (username.text.trim().isEmpty) {
      error = 'يرجى إدخال اسم المستخدم.';
      return false;
    }

    if (password.text.length < 6) {
      error = 'يجب أن تتكون كلمة السر من 6 محارف على الأقل.';
      return false;
    }

    if (father.text.trim().isEmpty) {
      error = 'يرجى إدخال اسم الأب.';
      return false;
    }

    if (role == 'student') {
      if (mother.text.trim().isEmpty) {
        error = 'يرجى إدخال اسم الأم.';
        return false;
      }

      if (parentWhats.text.trim().isEmpty) {
        error = 'يرجى إدخال رقم واتساب أحد الوالدين.';
        return false;
      }
    }

    if (role == 'teacher' && teacherWhats.text.trim().isEmpty) {
      error = 'يرجى إدخال رقم واتساب الأستاذ.';
      return false;
    }

    return true;
  }

  Future<void> submit() async {
    if (role == null) {
      return;
    }

    setState(() {
      error = null;
    });

    if (!_validate()) {
      setState(() {});
      return;
    }

    setState(() {
      submitting = true;
    });

    try {
      final applicationData = role == 'student'
          ? {
              'father_name': father.text.trim(),
              'mother_name': mother.text.trim(),
              'student_whatsapp': studentWhats.text.trim(),
              'parent_whatsapp': parentWhats.text.trim(),
            }
          : {
              'father_name': father.text.trim(),
              'whatsapp': teacherWhats.text.trim(),
            };

      await service.registerFromToken(
        token: widget.token,
        role: role!,
        username: username.text.trim(),
        password: password.text,
        fullName: fullName.text.trim(),
        applicationData: applicationData,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال طلب الانضمام إلى المشرف.',
          ),
        ),
      );

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const AuthGate(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = _cleanError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          submitting = false;
        });
      }
    }
  }

  @override
  void dispose() {
    fullName.dispose();
    username.dispose();
    password.dispose();

    father.dispose();
    mother.dispose();

    studentWhats.dispose();
    parentWhats.dispose();

    teacherWhats.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('طلب الانضمام'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 600,
            ),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (loadingInvite) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (role == null ||
        mosqueName == null ||
        mosqueId == null ||
        joinLinkId == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.link_off,
              size: 70,
            ),
            const SizedBox(height: 16),
            const Text(
              'رابط الانضمام غير صالح',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error ?? 'قد يكون الرابط منتهيًا أو تم إيقافه.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                const Icon(
                  Icons.mosque,
                  size: 50,
                ),
                const SizedBox(height: 12),
                const Text(
                  'طلب الانضمام إلى',
                  style: TextStyle(
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  mosqueName!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Chip(
                  avatar: Icon(
                    role == 'student' ? Icons.school : Icons.person,
                  ),
                  label: Text(
                    'التسجيل كـ $roleLabel',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: fullName,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'الاسم الكامل',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: username,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: password,
          obscureText: true,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'كلمة السر',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: father,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'اسم الأب',
          ),
        ),
        if (role == 'student') ...[
          const SizedBox(height: 8),
          TextField(
            controller: mother,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'اسم الأم',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: studentWhats,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'واتساب الطالب (اختياري)',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: parentWhats,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'واتساب أحد الوالدين',
            ),
          ),
        ] else ...[
          const SizedBox(height: 8),
          TextField(
            controller: teacherWhats,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'واتساب الأستاذ',
            ),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: const TextStyle(
              color: Colors.red,
            ),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: submitting ? null : submit,
          icon: submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(
                  Icons.send,
                ),
          label: Text(
            submitting ? 'جارٍ إرسال الطلب...' : 'إرسال طلب الانضمام',
          ),
        ),
      ],
    );
  }
}
