import 'package:flutter/material.dart';

import '../../models/teacher_models.dart';
import '../../models/teacher_circle_report.dart';
import '../../services/point_adjustment_service.dart';
import '../../services/supabase_service.dart';
import '../../services/teacher_supabase_service.dart';
import '../supervisor/student_performance_screen.dart';
import 'widgets/teacher_circle_overview.dart';
import 'teacher_controller.dart';
import 'teacher_date_format.dart';
import 'teacher_session_screen.dart';
import 'offline_controller.dart';
import 'widgets/pending_sessions.dart';

class TeacherCircleScreen extends StatefulWidget {
  const TeacherCircleScreen({
    super.key,
    required this.circle,
    required this.offline,
    this.initialReport,
    this.onReportChanged,
  });

  final TeacherCircle circle;
  final OfflineController offline;
  final TeacherCircleReport? initialReport;
  final ValueChanged<TeacherCircleReport>? onReportChanged;

  @override
  State<TeacherCircleScreen> createState() => _TeacherCircleScreenState();
}

class _TeacherCircleScreenState extends State<TeacherCircleScreen> {
  late final TeacherCircleController controller;
  late int confirmed;

  @override
  void initState() {
    super.initState();

    controller = TeacherCircleController(
      circle: widget.circle,
      initialReport: widget.initialReport,
    );

    confirmed = widget.offline.confirmed;
    widget.offline.addListener(_syncChanged);
    if (widget.initialReport == null) _refresh();
  }

  void _syncChanged() {
    if (confirmed == widget.offline.confirmed) return;
    confirmed = widget.offline.confirmed;
    _refresh();
  }

  Future<void> _refresh() async {
    await controller.load();
    if (!mounted) return;
    if (controller.report case final report?) {
      widget.onReportChanged?.call(report);
    }
  }

  @override
  void dispose() {
    widget.offline.removeListener(_syncChanged);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(widget.circle.name),
              bottom: const TabBar(tabs: [
                Tab(text: 'نظرة عامة'),
                Tab(text: 'الطلاب'),
                Tab(text: 'الجلسات'),
              ]),
            ),
            body: ListenableBuilder(
              listenable: Listenable.merge([controller, widget.offline]),
              builder: (context, _) {
                final report = controller.report;
                final summaries = {
                  for (final item
                      in report?.sessions ?? <TeacherSessionSummary>[])
                    item.session.id: item,
                };
                return TabBarView(children: [
                  _tab('overview', [
                    if (widget.circle.canCreateSession) ...[
                      _createButton(),
                      const SizedBox(height: 16),
                    ],
                    if (report != null)
                      TeacherCircleOverview(
                          report: report, onStudent: _openStudent),
                  ]),
                  _tab('students', [
                    if (report == null)
                      for (final student in widget.offline.roster(widget.circle)?.students ?? <StudentSessionRecord>[])
                        ListTile(title: Text(student.fullName)),
                    if (report != null && report.students.isEmpty)
                      const Text('لا يوجد طلاب مسجلون في هذه الحلقة.'),
                    for (final student
                        in report?.students ?? <TeacherStudentSummary>[])
                      Card(
                          child: ListTile(
                        onTap: () => _openStudent(student),
                        leading: CircleAvatar(
                            child: Text('${student.ranking.rank}')),
                        title: Text(student.ranking.name),
                        subtitle: Text([
                          '${reportNumber(student.ranking.points)} نقطة',
                          student.pages == null
                              ? 'التسميع غير مسجّل'
                              : '${reportNumber(student.pages!)} صفحة',
                          'الحضور الفعلي: ${attendanceText(student.ranking.attendance)}',
                        ].join(' • ')),
                        trailing: const Icon(Icons.chevron_left),
                      )),
                  ]),
                  _tab('sessions', [
                    if (widget.circle.canCreateSession) _createButton(),
                    const SizedBox(height: 12),
                    if (!controller.isLoading &&
                        !widget.offline.pending.any((s) => s.session.circleId == widget.circle.id) &&
                        controller.sessions.isEmpty &&
                        controller.errorMessage == null)
                      const _EmptySessions(),
                    for (final session in controller.sessions)
                      _SessionCard(
                        session: session,
                        summary: summaries[session.id],
                        isDeleting: controller.isDeleting(session.id),
                        onOpen: () => _openSession(session),
                        onDelete: widget.circle.canCreateSession &&
                                widget.offline.online != false
                            ? () => _deleteSession(session)
                            : null,
                      ),
                  ]),
                ]);
              },
            ),
          ),
        ),
      );

  Widget _createButton() => Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          onPressed: controller.isCreating ? null : _createSession,
          icon: const Icon(Icons.add),
          label: Text(
              controller.isCreating ? 'جارٍ الإنشاء…' : 'إنشاء جلسة جديدة'),
        ),
      );

  Widget _tab(String key, List<Widget> children) => RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(builder: (context, constraints) {
          final inset =
              ((constraints.maxWidth - 960) / 2).clamp(16.0, double.infinity);
          return ListView(
            key: PageStorageKey(key),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(inset, 16, inset, 24),
            children: [
              Text(widget.circle.termName,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              PendingSessions(offline: widget.offline, circle: widget.circle),
              if (!widget.circle.canCreateSession) const _ReadOnlyBanner(),
              if (controller.isLoading) const LinearProgressIndicator(),
              if (controller.errorMessage case final message?)
                _ErrorCard(message: message, onRetry: _refresh),
              ...children,
            ],
          );
        }),
      );

  void _openStudent(TeacherStudentSummary student) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StudentPerformanceScreen(
        student: student.ranking,
        scope: '${widget.circle.termName} • ${widget.circle.name}',
        showCircles: false,
        loadAdjustments: (offset) => const PointAdjustmentService().history(
          studentId: student.ranking.id,
          circleId: widget.circle.id,
          termId: widget.circle.termId,
          offset: offset,
        ),
        submitAdjustment: widget.circle.canCreateSession
            ? (request) => const PointAdjustmentService().submit(
                  studentId: student.ranking.id,
                  circleId: widget.circle.id,
                  termId: widget.circle.termId,
                  request: request,
                )
            : null,
        reloadRanking: () async {
          await _refresh();
          return controller.report?.students
              .where((row) => row.ranking.id == student.ranking.id)
              .firstOrNull
              ?.ranking;
        },
        load: (offset) => SupabaseService.instance.getTeacherStudentPerformance(
          widget.circle,
          student.ranking.id,
          offset,
        ),
      ),
    ));
  }

  Future<void> _createSession() async {
    var selectedDate = DateTime.now();
    final titleController = TextEditingController();

    final result = await showDialog<_NewSessionData>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (
            context,
            setDialogState,
          ) {
            return AlertDialog(
              title: const Text('جلسة جديدة'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.calendar_today,
                    ),
                    title: const Text(
                      'تاريخ الجلسة',
                    ),
                    subtitle: Text(
                      formatTeacherDate(
                        selectedDate,
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );

                        if (picked != null) {
                          setDialogState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: const Text('تغيير'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الجلسة',
                      hintText: 'اختياري',
                      border: OutlineInputBorder(),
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
                    Navigator.pop(
                      context,
                      _NewSessionData(
                        date: selectedDate,
                        title: titleController.text.trim(),
                      ),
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

    titleController.dispose();

    if (result == null || !mounted) {
      return;
    }

    final offline = widget.offline;
    if (offline.refreshed || offline.roster(widget.circle) != null ||
        offline.online == false) {
      try {
        final draft = await offline.create(widget.circle, result.date, result.title);
        if (mounted) await openPending(context, offline, draft);
      } catch (e) {
        if (mounted) _showMessage('تعذّر حفظ الجلسة محلياً. تحقق من القائمة ومساحة التخزين.');
      }
      return;
    }

    final session = await controller.createSession(
      date: result.date,
      title: result.title,
    );

    if (!mounted) {
      return;
    }

    if (session == null) {
      _showMessage(
        controller.actionError ?? 'تعذر إنشاء الجلسة.',
      );

      return;
    }

    _openSession(session);
  }

  Future<void> _openSession(TeacherSession session) async {
    if (widget.offline.online == false) {
      _showMessage('تحتاج إلى اتصال لفتح جلسة محفوظة على الخادم.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: TeacherSessionScreen(circle: widget.circle, session: session),
      ),
    ));
    if (mounted && widget.circle.canCreateSession) await _refresh();
  }

  Future<void> _deleteSession(
    TeacherSession session,
  ) async {
    if (widget.offline.online == false) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('حذف الجلسة'),
          content: const Text(
            'سيتم حذف الجلسة وسجلات الطلاب المرتبطة بها. هل أنت متأكد؟',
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
              child: const Text('حذف'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    final success = await controller.deleteSession(
      session.id,
    );

    if (!mounted) {
      return;
    }

    if (success) await _refresh();
    if (!mounted) return;
    _showMessage(
      success ? 'تم حذف الجلسة.' : controller.actionError ?? 'تعذر حذف الجلسة.',
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.isDeleting,
    required this.summary,
    required this.onOpen,
    required this.onDelete,
  });

  final TeacherSession session;
  final bool isDeleting;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;
  final TeacherSessionSummary? summary;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onOpen,
        leading: const CircleAvatar(
          child: Icon(
            Icons.fact_check_outlined,
          ),
        ),
        title: Text(
          session.title?.trim().isNotEmpty == true
              ? session.title!
              : 'جلسة ${formatTeacherDate(session.sessionDate)}',
        ),
        subtitle: Text([
          formatTeacherDate(session.sessionDate),
          if (summary case final info?) ...[
            '${info.completionLabel}${info.expected == 0 ? '' : ' (${info.recorded}/${info.expected})'}',
            'حاضر ${info.present} • متأخر ${info.late} • غائب ${info.absent} • بعذر ${info.excused}',
          ],
        ].join('\n')),
        trailing: isDeleting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              )
            : onDelete == null
                ? null
                : PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'delete') {
                        onDelete?.call();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'حذف الجلسة',
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              Icons.lock_clock_outlined,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'يمكنك مراجعة بيانات هذه الحلقة للقراءة فقط.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySessions extends StatelessWidget {
  const _EmptySessions();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(22),
        child: Text(
          'لا توجد جلسات لهذه الحلقة حتى الآن.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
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

class _NewSessionData {
  const _NewSessionData({
    required this.date,
    required this.title,
  });

  final DateTime date;
  final String title;
}
