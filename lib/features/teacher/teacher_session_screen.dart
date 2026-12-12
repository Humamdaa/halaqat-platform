import 'package:flutter/material.dart';

import '../../models/teacher_models.dart';
import 'teacher_controller.dart';
import 'teacher_date_format.dart';
import 'widgets/student_session_card.dart';

class TeacherSessionScreen extends StatefulWidget {
  const TeacherSessionScreen({
    super.key,
    required this.circle,
    required this.session,
  });

  final TeacherCircle circle;
  final TeacherSession session;

  @override
  State<TeacherSessionScreen> createState() => _TeacherSessionScreenState();
}

class _TeacherSessionScreenState extends State<TeacherSessionScreen> {
  late final TeacherSessionController controller;

  @override
  void initState() {
    super.initState();

    controller = TeacherSessionController(
      session: widget.session,
      readOnly: !widget.circle.canCreateSession,
    );

    controller.load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.session.title?.trim().isNotEmpty == true
              ? widget.session.title!
              : 'جلسة ${formatTeacherDate(widget.session.sessionDate)}',
        ),
      ),
      bottomNavigationBar: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          if (controller.readOnly ||
              controller.isLoading ||
              controller.records.isEmpty) {
            return const SizedBox.shrink();
          }

          return SafeArea(
            minimum: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: controller.isSavingAll ? null : _saveAll,
              icon: controller.isSavingAll
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(
                      Icons.save_rounded,
                    ),
              label: const Text(
                'حفظ جميع الطلاب',
              ),
            ),
          );
        },
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          if (controller.isLoading) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (controller.errorMessage != null) {
            return _ErrorView(
              message: controller.errorMessage!,
              onRetry: controller.load,
            );
          }

          if (controller.records.isEmpty) {
            return const _EmptyStudents();
          }

          if (controller.readOnly) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final record in controller.records)
                  _ReadOnlyStudentRecord(record: record),
              ],
            );
          }

          final pointSettings = controller.pointSettings;

          if (pointSettings == null) {
            return _ErrorView(
              message: 'تعذر تحميل إعدادات نقاط المسجد.',
              onRetry: controller.load,
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              14,
              14,
              14,
              100,
            ),
            itemCount: controller.records.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (
              context,
              index,
            ) {
              final record = controller.records[index];

              return StudentSessionCard(
                key: ValueKey(
                  record.studentId,
                ),
                record: record,
                pointSettings: pointSettings,
                isSaving: controller.isStudentSaving(
                  record.studentId,
                ),
                onChanged: controller.updateDraft,
                onSave: () async {
                  final success = await controller.saveStudent(
                    record.studentId,
                  );

                  if (!context.mounted) {
                    return;
                  }

                  _showMessage(
                    success
                        ? 'تم حفظ بيانات ${record.fullName}.'
                        : controller.actionError ?? 'تعذر حفظ بيانات الطالب.',
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _saveAll() async {
    final success = await controller.saveAll();

    if (!mounted) {
      return;
    }

    _showMessage(
      success
          ? 'تم حفظ بيانات الجلسة بنجاح.'
          : controller.actionError ?? 'تعذر حفظ بيانات الجلسة.',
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
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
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

class _EmptyStudents extends StatelessWidget {
  const _EmptyStudents();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'لا يوجد طلاب مسجلون في هذه الحلقة بتاريخ هذه الجلسة.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ReadOnlyStudentRecord extends StatelessWidget {
  const _ReadOnlyStudentRecord({required this.record});
  final StudentSessionRecord record;

  @override
  Widget build(BuildContext context) {
    final attendance = switch (record.attendanceStatus) {
      AttendanceStatus.present => 'حاضر',
      AttendanceStatus.late => 'متأخر',
      AttendanceStatus.absent => 'غائب',
      AttendanceStatus.excused => 'غائب بعذر',
      null => 'التفقد غير مسجّل',
    };
    return Card(
        child: ExpansionTile(
      title: Text(record.fullName),
      subtitle: Text(attendance),
      childrenPadding: const EdgeInsets.all(16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (record.memorizationText.isNotEmpty)
          Text('المسمّع: ${record.memorizationText}'),
        if (record.nextMemorizationText.isNotEmpty)
          Text('المطلوب القادم: ${record.nextMemorizationText}'),
        if (record.notes.isNotEmpty) Text('ملاحظات: ${record.notes}'),
        Text('عدد الصفحات: ${record.memorizedPages}'),
        Text('مجموع النقاط: ${record.totalPoints}'),
      ],
    ));
  }
}
