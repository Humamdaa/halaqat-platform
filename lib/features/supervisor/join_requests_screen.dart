import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';

import '../../models/domain.dart';
import '../../services/supabase_service.dart';

class JoinRequestsScreen extends StatefulWidget {
  const JoinRequestsScreen({
    super.key,
    required this.membership,
  });

  final Membership membership;

  @override
  State<JoinRequestsScreen> createState() => _JoinRequestsScreenState();
}

class _JoinRequestsScreenState extends State<JoinRequestsScreen> {
  final service = SupabaseService.instance;

  late Future<List<JoinRequestItem>> future;

  // الطلبات التي تم قبولها/رفضها بنجاح ونريد إخفاءها فورًا من الواجهة
  final Set<String> hiddenRequestIds = {};

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    future = service.pendingRequests(
      widget.membership.mosqueId,
    );
  }

  Future<void> decide(
    JoinRequestItem req,
    bool approve,
  ) async {
    // =========================
    // Reject request
    // =========================
    if (!approve) {
      try {
        await service.rejectRequest(req.id);

        if (!mounted) return;

        setState(() {
          hiddenRequestIds.add(req.id);
          reload();
        });

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'تم رفض طلب ${req.fullName}',
              ),
            ),
          );
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                AppError.from(e).message,
              ),
            ),
          );
      }

      return;
    }

    // =========================
    // Load circles and terms
    // =========================
    try {
      final circles = await service.circles(
        widget.membership.mosqueId,
      );

      final terms = await service.activeTerms(
        widget.membership.mosqueId,
      );

      if (!mounted) return;

      if (circles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أنشئ حلقة أولاً'),
          ),
        );
        return;
      }

      String circleId = circles.first['id'].toString();

      String? termId = terms.isEmpty ? null : terms.first['id'].toString();

      // =========================
      // Assignment dialog
      // =========================
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setLocal) => AlertDialog(
            title: Text(
              'قبول ${req.fullName}',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: circleId,
                  decoration: const InputDecoration(
                    labelText: 'الحلقة',
                  ),
                  items: [
                    for (final c in circles)
                      DropdownMenuItem<String>(
                        value: c['id'].toString(),
                        child: Text(
                          c['name'].toString(),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;

                    setLocal(() {
                      circleId = v;
                    });
                  },
                ),
                if (req.role == 'student') ...[
                  const SizedBox(height: 8),
                  if (terms.isEmpty)
                    const Text(
                      'أنشئ دورة فعالة أولاً',
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: termId,
                      decoration: const InputDecoration(
                        labelText: 'الدورة',
                      ),
                      items: [
                        for (final t in terms)
                          DropdownMenuItem<String>(
                            value: t['id'].toString(),
                            child: Text(
                              t['name'].toString(),
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        setLocal(() {
                          termId = v;
                        });
                      },
                    ),
                ],
              ],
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
                onPressed: req.role == 'student' && termId == null
                    ? null
                    : () {
                        Navigator.pop(
                          context,
                          true,
                        );
                      },
                child: const Text('إسناد'),
              ),
            ],
          ),
        ),
      );

      if (ok != true) return;

      // =========================
      // Perform assignment
      // =========================
      await service.approveRequest(
        requestId: req.id,
        circleId: circleId,
        termId: req.role == 'student' ? termId : null,
      );

      if (!mounted) return;

      final selectedCircle = circles.firstWhere(
        (c) => c['id'].toString() == circleId,
      );

      final circleName = selectedCircle['name'].toString();

      // نخفي الطلب فورًا ثم نعيد التحميل من Supabase
      setState(() {
        hiddenRequestIds.add(req.id);
        reload();
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'تم إسناد ${req.fullName} إلى حلقة $circleName بنجاح',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(AppError.from(e).message),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<JoinRequestItem>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(AppError.from(snap.error).message,
                      textAlign: TextAlign.center),
                  TextButton(
                    onPressed: () => setState(reload),
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }

        final data = (snap.data ?? [])
            .where(
              (req) => !hiddenRequestIds.contains(req.id),
            )
            .toList();

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'طلبات الانضمام',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            if (snap.connectionState != ConnectionState.done)
              const Center(
                child: CircularProgressIndicator(),
              )
            else if (data.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'لا توجد طلبات معلقة',
                  ),
                ),
              )
            else
              ...data.map(
                (req) => Card(
                  child: ExpansionTile(
                    title: Text(
                      req.fullName,
                    ),
                    subtitle: Text(
                      '${req.role == 'student' ? 'طالب' : 'أستاذ'} • @${req.username}',
                    ),
                    childrenPadding: const EdgeInsets.all(12),
                    children: [
                      for (final e in req.applicationData.entries)
                        ListTile(
                          dense: true,
                          title: Text(
                            e.key,
                          ),
                          trailing: Text(
                            e.value?.toString() ?? '',
                          ),
                        ),
                      const ListTile(
                        dense: true,
                        title: Text('كلمة السر'),
                        trailing: Text('********'),
                        subtitle: Text(
                          'لا تُخزّن ولا يمكن للمشرف رؤيتها',
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                decide(
                                  req,
                                  false,
                                );
                              },
                              child: const Text(
                                'رفض',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                decide(
                                  req,
                                  true,
                                );
                              },
                              child: const Text(
                                'قبول وإسناد',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
