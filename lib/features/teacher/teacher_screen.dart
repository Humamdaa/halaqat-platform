import 'package:flutter/material.dart';

import '../../models/teacher_circle_report.dart';
import '../../models/teacher_models.dart';
import '../supervisor/student_performance_screen.dart';
import 'teacher_circle_screen.dart';
import 'teacher_controller.dart';
import 'teacher_date_format.dart';

class TeacherScreen extends StatefulWidget {
  const TeacherScreen({super.key});

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  late final TeacherHomeController controller;

  @override
  void initState() {
    super.initState();
    controller = TeacherHomeController()..load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _openCircle(TeacherCircle circle) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TeacherCircleScreen(
        circle: circle,
        initialReport: controller.reportFor(circle.id),
        onReportChanged: (report) => controller.updateReport(circle.id, report),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => LayoutBuilder(builder: (context, constraints) {
          final inset =
              ((constraints.maxWidth - 1100) / 2).clamp(16.0, double.infinity);
          final circles = controller.circles;
          final width = constraints.maxWidth - 2 * inset;
          final columns = width >= 980
              ? 3
              : width >= 660
                  ? 2
                  : 1;
          const gap = 12.0;
          final cardWidth = (width - (columns - 1) * gap) / columns;
          return RefreshIndicator(
            onRefresh: controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(inset, 22, inset, 24),
              children: [
                Text('حلقاتي',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                if (controller.isLoading) const LinearProgressIndicator(),
                if (controller.errorMessage case final message?)
                  Card(
                      child: ListTile(
                    title: Text(message),
                    trailing: IconButton(
                      onPressed: controller.load,
                      tooltip: 'إعادة المحاولة',
                      icon: const Icon(Icons.refresh),
                    ),
                  )),
                if (!controller.isLoading &&
                    controller.errorMessage == null &&
                    circles.isEmpty)
                  const Card(
                      child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('لا توجد حلقات مسندة إليك حالياً.'),
                  )),
                Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final circle in circles)
                    SizedBox(
                        width: cardWidth,
                        child: _CircleCard(
                          circle: circle,
                          report: controller.reportFor(circle.id),
                          reportFailed: controller.reportFailed(circle.id),
                          onOpen: () => _openCircle(circle),
                        )),
                ]),
              ],
            ),
          );
        }),
      );
}

class _CircleCard extends StatelessWidget {
  const _CircleCard({
    required this.circle,
    required this.report,
    required this.reportFailed,
    required this.onOpen,
  });

  final TeacherCircle circle;
  final TeacherCircleReport? report;
  final bool reportFailed;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final metadataStyle =
        theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    final logo = circle.logoUrl?.trim();
    final data = report;
    final latestSession = data?.sessions.firstOrNull?.session;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
                foregroundImage:
                    logo == null || logo.isEmpty ? null : NetworkImage(logo),
                child: const Icon(Icons.menu_book_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(circle.name,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(circle.termName, style: metadataStyle),
                  ])),
              const Icon(Icons.chevron_left_rounded),
            ]),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: circle.canCreateSession
                      ? colors.primaryContainer
                      : colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    circle.canCreateSession ? 'الحلقة الحالية' : 'للقراءة فقط',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: circle.canCreateSession
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 24),
            if (data == null)
              Text(
                  reportFailed
                      ? 'تعذّر تحميل ملخص الحلقة'
                      : 'جارٍ تحميل ملخص الحلقة…',
                  style: metadataStyle)
            else ...[
              Wrap(spacing: 16, runSpacing: 8, children: [
                _CircleFact(
                    Icons.groups_outlined, '${data.students.length} طالب'),
                _CircleFact(Icons.how_to_reg_outlined,
                    'الحضور الفعلي: ${attendanceText(data.attendance)}'),
              ]),
              const SizedBox(height: 8),
              _CircleFact(
                  Icons.event_outlined,
                  latestSession == null
                      ? 'لا توجد جلسات'
                      : 'آخر جلسة: ${formatTeacherDate(latestSession.sessionDate)}'),
              if (latestSession?.title case final title?
                  when title.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 24, top: 4),
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: metadataStyle),
                ),
              if (reportFailed)
                Text('تعذّر تحديث الملخص', style: metadataStyle),
            ],
          ]),
        ),
      ),
    );
  }
}

class _CircleFact extends StatelessWidget {
  const _CircleFact(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
        ],
      );
}
