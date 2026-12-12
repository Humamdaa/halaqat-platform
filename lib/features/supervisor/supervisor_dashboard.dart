import 'package:flutter/material.dart';

import '../../models/domain.dart';
import '../../models/student_performance.dart';
import '../../services/point_adjustment_service.dart';
import '../../services/supervisor_students_service.dart';
import 'mosque_admin/mosque_admin_models.dart';
import 'student_performance_screen.dart';
import 'supervisor_students_controller.dart';

class SupervisorDashboard extends StatefulWidget {
  const SupervisorDashboard({
    super.key,
    required this.membership,
    this.service = const SupervisorStudentsService(),
  });

  final Membership membership;
  final SupervisorStudentsService service;

  @override
  State<SupervisorDashboard> createState() => _SupervisorDashboardState();
}

class _SupervisorDashboardState extends State<SupervisorDashboard> {
  late final SupervisorStudentsController controller;
  final searchInput = TextEditingController();

  @override
  void initState() {
    super.initState();
    controller = SupervisorStudentsController(
        widget.membership.mosqueId, widget.service);
    controller.refresh();
  }

  @override
  void dispose() {
    searchInput.dispose();
    controller.dispose();
    super.dispose();
  }

  void _open(StudentRanking student) {
    final term = controller.term!;
    final circleId = controller.byCircle ? controller.circleId : null;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StudentPerformanceScreen(
        student: student,
        scope: circleId == null
            ? term.name
            : '${term.name} • ${controller.circles[circleId]}',
        showCircles: circleId == null,
        loadAdjustments: (offset) => const PointAdjustmentService().history(
          studentId: student.id,
          circleId: circleId,
          termId: term.id,
          offset: offset,
        ),
        load: (offset) => widget.service.performance(
          widget.membership.mosqueId,
          term.id,
          circleId,
          student.id,
          offset,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 820;
            final padding =
                (constraints.maxWidth - 1100).clamp(32.0, double.infinity) / 2;
            final report = controller.report;
            final rows = controller.visibleRows;
            final noCircles =
                controller.byCircle && controller.circleId == null;
            return RefreshIndicator(
              onRefresh: controller.refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(padding, 20, padding, 12),
                    sliver: SliverToBoxAdapter(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('إدارة الطلاب',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall),
                              Text(widget.membership.mosqueName),
                            ],
                          )),
                          IconButton(
                              onPressed: controller.loading
                                  ? null
                                  : controller.refresh,
                              icon: const Icon(Icons.refresh),
                              tooltip: 'تحديث'),
                        ]),
                        const SizedBox(height: 16),
                        if (controller.terms.isNotEmpty) ...[
                          DropdownButtonFormField<MosqueTerm>(
                            key: ObjectKey(controller.term),
                            initialValue: controller.term,
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: 'الدورة'),
                            items: [
                              for (final term in controller.terms)
                                DropdownMenuItem(
                                    value: term,
                                    child: Text(
                                      term.isActive
                                          ? '${term.name} (الحالية)'
                                          : term.name,
                                      overflow: TextOverflow.ellipsis,
                                    )),
                            ],
                            onChanged: (term) {
                              if (term != null) controller.selectTerm(term);
                            },
                          ),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            ChoiceChip(
                                label: const Text('على مستوى المسجد'),
                                selected: !controller.byCircle,
                                onSelected: (selected) {
                                  if (selected) controller.selectMode(false);
                                }),
                            ChoiceChip(
                                label: const Text('على مستوى الحلقة'),
                                selected: controller.byCircle,
                                onSelected: (selected) {
                                  if (selected) controller.selectMode(true);
                                }),
                          ]),
                          if (controller.byCircle &&
                              controller.circles.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              key: ValueKey(controller.circleId),
                              initialValue: controller.circleId,
                              isExpanded: true,
                              decoration:
                                  const InputDecoration(labelText: 'الحلقة'),
                              items: [
                                for (final circle in controller.circles.entries)
                                  DropdownMenuItem(
                                      value: circle.key,
                                      child: Text(circle.value,
                                          overflow: TextOverflow.ellipsis)),
                              ],
                              onChanged: (id) {
                                if (id != null) controller.selectCircle(id);
                              },
                            ),
                          ],
                        ],
                        if (controller.loading) ...[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                        ],
                        if (controller.failed)
                          ReportRetry(
                              label: 'تعذر تحميل الترتيب',
                              retry: controller.refresh),
                        if (report != null && !noCircles) ...[
                          const SizedBox(height: 16),
                          Wrap(spacing: 20, runSpacing: 8, children: [
                            ReportMetric(
                                label: 'الطلاب المسجلون',
                                value: '${report.rows.length}'),
                            if (!controller.byCircle)
                              ReportMetric(
                                  label: 'الحلقات',
                                  value: '${report.circles.length}'),
                            if (report.rows.isNotEmpty)
                              ReportMetric(
                                  label: 'متوسط النقاط',
                                  value: reportAverage(report.rows)),
                            ReportMetric(
                                label: 'الحضور الفعلي',
                                value: attendanceText(report.attendance)),
                          ]),
                          const SizedBox(height: 20),
                          Text('ترتيب الطلاب',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          TextField(
                            controller: searchInput,
                            onChanged: controller.search,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              labelText: 'البحث بالاسم أو اسم المستخدم',
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<RankingSort>(
                            initialValue: controller.sort,
                            decoration:
                                const InputDecoration(labelText: 'فرز حسب'),
                            items: [
                              for (final sort in RankingSort.values)
                                DropdownMenuItem(
                                    value: sort, child: Text(sort.label)),
                            ],
                            onChanged: (sort) {
                              if (sort != null) controller.selectSort(sort);
                            },
                          ),
                          const SizedBox(height: 12),
                          if (rows.isEmpty)
                            Text(report.rows.isEmpty
                                ? 'لا يوجد طلاب مسجلون'
                                : 'لا توجد نتائج مطابقة'),
                          if (wide && rows.isNotEmpty)
                            const _RankingColumns(cells: [
                              Text('المركز'),
                              Text('الطالب'),
                              Text('الحلقة'),
                              Text('النقاط'),
                              Text('الحضور الفعلي'),
                              Text('السجلات'),
                            ]),
                        ],
                        if (!controller.loading &&
                            !controller.failed &&
                            controller.term == null)
                          const Text('لا توجد دورات لهذا المسجد'),
                        if (!controller.loading &&
                            !controller.failed &&
                            noCircles)
                          const Text('لا توجد حلقات في هذه الدورة'),
                      ],
                    )),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(padding, 0, padding, 24),
                    sliver: SliverList.builder(
                      itemCount: noCircles ? 0 : rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final colors = Theme.of(context).colorScheme;
                        final rank = CircleAvatar(
                          radius: 18,
                          backgroundColor: row.rank <= 3
                              ? colors.primaryContainer
                              : colors.surfaceContainerHigh,
                          foregroundColor: row.rank <= 3
                              ? colors.onPrimaryContainer
                              : colors.onSurface,
                          child: Text('${row.rank}',
                              semanticsLabel: 'المركز ${row.rank}'),
                        );
                        return Column(children: [
                          if (wide)
                            InkWell(
                              onTap: () => _open(row),
                              child: _RankingColumns(cells: [
                                Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: rank),
                                Text(row.name),
                                Text(row.circles),
                                Text(reportNumber(row.points)),
                                Text(attendanceText(row.attendance)),
                                Row(children: [
                                  Expanded(child: Text('${row.sessions}')),
                                  const Icon(Icons.chevron_right,
                                      textDirection: TextDirection.rtl),
                                ]),
                              ]),
                            )
                          else
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 4),
                              leading: rank,
                              title: Text(row.name),
                              subtitle: Text([
                                if (!controller.byCircle) row.circles,
                                '${reportNumber(row.points)} نقطة • ${row.sessions} سجل',
                                'الحضور الفعلي: ${attendanceText(row.attendance)}',
                              ].join('\n')),
                              trailing: const Icon(Icons.chevron_right,
                                  textDirection: TextDirection.rtl),
                              onTap: () => _open(row),
                            ),
                          const Divider(height: 1),
                        ]);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RankingColumns extends StatelessWidget {
  const _RankingColumns({required this.cells});
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    const widths = [2, 5, 4, 2, 4, 2];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        for (var index = 0; index < cells.length; index++)
          Expanded(
              flex: widths[index],
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: cells[index],
              )),
      ]),
    );
  }
}
