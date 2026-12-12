import 'package:flutter/material.dart';

import '../../models/domain.dart';
import '../../services/supabase_service.dart';

import 'mosque_admin/mosque_admin_controller.dart';
import 'mosque_admin/mosque_admin_models.dart';
import 'mosque_admin/term_expansion_tile.dart';

class MosqueAdminScreen extends StatefulWidget {
  const MosqueAdminScreen({
    super.key,
    required this.membership,
  });

  final Membership membership;

  @override
  State<MosqueAdminScreen> createState() => _MosqueAdminScreenState();
}

class _MosqueAdminScreenState extends State<MosqueAdminScreen> {
  final SupabaseService service = SupabaseService.instance;

  late final MosqueAdminController controller;

  // مؤقتاً
  static const String webBaseUrl = 'http://localhost:52665/#';

  @override
  void initState() {
    super.initState();

    controller = MosqueAdminController(
      mosqueId: widget.membership.mosqueId,
    );

    controller.loadTerms();
  }

  @override
  void dispose() {
    controller.dispose();

    super.dispose();
  }

  // ============================================================
  // CREATE TERM
  // ============================================================

  Future<void> createTerm() async {
    final textController = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('دورة جديدة'),
          content: TextField(
            controller: textController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'اسم الدورة',
              hintText: 'مثال: الدورة الشتوية 2026/2027',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  textController.text.trim(),
                );
              },
              child: const Text('إنشاء'),
            ),
          ],
        );
      },
    );

    textController.dispose();

    if (name == null || name.trim().isEmpty) {
      return;
    }

    final success = await controller.createTerm(
      name,
    );

    if (!mounted) {
      return;
    }

    _showActionResult(
      success: success,
      successMessage: 'تم إنشاء الدورة بنجاح.',
    );
  }

  // ============================================================
  // CREATE CIRCLE
  // ============================================================

  Future<void> createCircle() async {
    if (controller.terms.isEmpty) {
      _showMessage(
        'أنشئ دورة أولاً قبل إنشاء الحلقة.',
      );

      return;
    }

    final activeTerm = _preferredTerm(
      controller.terms,
    );

    final nameController = TextEditingController();

    String selectedTermId = activeTerm.id;

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (
            context,
            setDialogState,
          ) {
            return AlertDialog(
              title: const Text('حلقة جديدة'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedTermId,
                    decoration: const InputDecoration(
                      labelText: 'الدورة',
                    ),
                    items: [
                      for (final term in controller.terms)
                        DropdownMenuItem(
                          value: term.id,
                          child: Text(
                            term.name,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }

                      setDialogState(() {
                        selectedTermId = value;
                      });
                    },
                  ),
                  const SizedBox(
                    height: 12,
                  ),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'اسم الحلقة',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                    );
                  },
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameController.text.trim();

                    if (name.isEmpty) {
                      return;
                    }

                    Navigator.pop(
                      context,
                      {
                        'name': name,
                        'termId': selectedTermId,
                      },
                    );
                  },
                  child: const Text('إنشاء'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();

    if (result == null) {
      return;
    }

    final success = await controller.createCircle(
      termId: result['termId']!,
      name: result['name']!,
    );

    if (!mounted) {
      return;
    }

    _showActionResult(
      success: success,
      successMessage: 'تم إنشاء الحلقة بنجاح.',
    );
  }

  MosqueTerm _preferredTerm(
    List<MosqueTerm> terms,
  ) {
    for (final term in terms) {
      if (term.isActive) {
        return term;
      }
    }

    return terms.first;
  }

  // ============================================================
  // JOIN LINKS
  // ============================================================

  Future<void> createLinks() async {
    try {
      final studentToken = await service.createJoinLink(
        widget.membership.mosqueId,
        'student',
      );

      final teacherToken = await service.createJoinLink(
        widget.membership.mosqueId,
        'teacher',
      );

      final studentLink = '$webBaseUrl/join/$studentToken';

      final teacherLink = '$webBaseUrl/join/$teacherToken';

      if (!mounted) {
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('روابط الانضمام'),
            content: SizedBox(
              width: 500,
              child: SelectableText(
                'رابط الطلاب:\n'
                '$studentLink\n\n'
                'رابط الأساتذة:\n'
                '$teacherLink',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                  );
                },
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      );
    } catch (error, stackTrace) {
      debugPrint(
        'createLinks error: $error',
      );

      debugPrintStack(
        stackTrace: stackTrace,
      );

      if (!mounted) {
        return;
      }

      _showMessage(
        'تعذر إنشاء روابط الانضمام. حاول مرة أخرى.',
      );
    }
  }

  // ============================================================
  // SETTINGS
  // ============================================================

  Future<void> editSettings() async {
    try {
      final current = await service.mosqueSettings(
            widget.membership.mosqueId,
          ) ??
          {};

      if (!mounted) {
        return;
      }

      final keys = {
        'present_points': 'نقاط الحضور',
        'absent_points': 'نقاط الغياب',
        'late_points': 'نقاط التأخر',
        'excused_points': 'نقاط بعذر',
        'points_per_memorized_page': 'نقاط الصفحة',
        'max_dua_points': 'الحد الأعلى للدعاء',
        'max_participation_points': 'الحد الأعلى للمشاركة',
        'max_clothing_points': 'الحد الأعلى للباس',
      };

      final controllers = {
        for (final key in keys.keys)
          key: TextEditingController(
            text: '${current[key] ?? 0}',
          ),
      };

      final save = await showDialog<bool>(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('إعدادات النقاط'),
            content: SizedBox(
              width: 480,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final key in keys.keys)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: 8,
                      ),
                      child: TextField(
                        controller: controllers[key],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: keys[key],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                    false,
                  );
                },
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(
                    context,
                    true,
                  );
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      );

      if (save == true) {
        await service.saveSettings(
          widget.membership.mosqueId,
          {
            for (final key in keys.keys)
              key: double.tryParse(
                    controllers[key]!.text,
                  ) ??
                  0,
          },
        );

        if (mounted) {
          _showMessage(
            'تم حفظ إعدادات النقاط.',
          );
        }
      }

      for (final item in controllers.values) {
        item.dispose();
      }
    } catch (error, stackTrace) {
      debugPrint(
        'editSettings error: $error',
      );

      debugPrintStack(
        stackTrace: stackTrace,
      );

      if (!mounted) {
        return;
      }

      _showMessage(
        'تعذر حفظ إعدادات النقاط. حاول مرة أخرى.',
      );
    }
  }

  // ============================================================
  // UI HELPERS
  // ============================================================

  void _showActionResult({
    required bool success,
    required String successMessage,
  }) {
    _showMessage(
      success
          ? successMessage
          : controller.actionError ?? 'تعذر تنفيذ العملية.',
    );
  }

  void _showMessage(
    String message,
  ) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                'إدارة المسجد',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 16),
              _AdminActions(
                onCreateCircle: createCircle,
                onCreateTerm: createTerm,
                onCreateLinks: createLinks,
                onEditSettings: editSettings,
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Icon(
                    Icons.calendar_month_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'الدورات والحلقات',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (controller.loadingTermsList)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (controller.screenError != null)
                _ScreenError(
                  message: controller.screenError!,
                  onRetry: controller.loadTerms,
                )
              else if (controller.terms.isEmpty)
                const _NoTerms()
              else
                ...controller.terms.map(
                  (term) => TermExpansionTile(
                    term: term,
                    controller: controller,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AdminActions extends StatelessWidget {
  const _AdminActions({
    required this.onCreateCircle,
    required this.onCreateTerm,
    required this.onCreateLinks,
    required this.onEditSettings,
  });

  final VoidCallback onCreateCircle;
  final VoidCallback onCreateTerm;
  final VoidCallback onCreateLinks;
  final VoidCallback onEditSettings;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          onPressed: onCreateCircle,
          icon: const Icon(Icons.add),
          label: const Text('إنشاء حلقة'),
        ),
        OutlinedButton.icon(
          onPressed: onCreateTerm,
          icon: const Icon(
            Icons.calendar_month,
          ),
          label: const Text('إنشاء دورة'),
        ),
        OutlinedButton.icon(
          onPressed: onCreateLinks,
          icon: const Icon(Icons.link),
          label: const Text(
            'إنشاء روابط انضمام',
          ),
        ),
        OutlinedButton.icon(
          onPressed: onEditSettings,
          icon: const Icon(
            Icons.calculate_outlined,
          ),
          label: const Text(
            'إعدادات النقاط',
          ),
        ),
      ],
    );
  }
}

class _NoTerms extends StatelessWidget {
  const _NoTerms();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'لا توجد دورات حتى الآن. أنشئ دورة للبدء.',
        ),
      ),
    );
  }
}

class _ScreenError extends StatelessWidget {
  const _ScreenError({
    required this.message,
    required this.onRetry,
  });

  final String message;

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 40,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                onRetry();
              },
              icon: const Icon(
                Icons.refresh,
              ),
              label: const Text(
                'إعادة المحاولة',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
