import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/point_adjustment.dart';
import '../../models/student_performance.dart';
import '../shared/point_adjustment_dialog.dart';
import '../shared/point_adjustment_history.dart';
import '../../models/teacher_models.dart';
import 'supervisor_students_controller.dart';

String reportNumber(num value) {
  if (value == 0) return '0';
  return value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';
}

String reportAverage(List<StudentRanking> rows) =>
    (rows.fold<num>(0, (total, row) => total + row.points) / rows.length)
        .toStringAsFixed(1);

String attendanceText(AttendanceRate rate) {
  final fraction = rate.fraction;
  return fraction == null
      ? 'غير مسجّل'
      : '${(fraction * 100).round()}٪ (${rate.attended} من ${rate.recorded})';
}

class ReportMetric extends StatelessWidget {
  const ReportMetric({super.key, required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

class ReportRetry extends StatelessWidget {
  const ReportRetry({super.key, required this.label, required this.retry});
  final String label;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(label,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة')),
        ],
      );
}

class StudentPerformanceScreen extends StatefulWidget {
  const StudentPerformanceScreen({
    super.key,
    required this.student,
    required this.scope,
    required this.showCircles,
    required this.load,
    this.loadAdjustments,
    this.submitAdjustment,
    this.reloadRanking,
  });

  final StudentRanking student;
  final String scope;
  final bool showCircles;
  final Future<StudentPerformance> Function(int offset) load;
  final Future<List<PointAdjustment>> Function(int offset)? loadAdjustments;
  final Future<void> Function(PointAdjustmentRequest)? submitAdjustment;
  final Future<StudentRanking?> Function()? reloadRanking;

  @override
  State<StudentPerformanceScreen> createState() =>
      _StudentPerformanceScreenState();
}

class _StudentPerformanceScreenState extends State<StudentPerformanceScreen> {
  late final StudentPerformanceController controller;
  StudentRanking? _updatedRanking;
  int _adjustmentHistoryVersion = 0;

  Future<void> _refresh() async {
    await controller.load();
    if (mounted) setState(() => _adjustmentHistoryVersion++);
  }

  Future<void> _adjust(num balance) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PointAdjustmentDialog(
        balance: balance,
        submit: widget.submitAdjustment!,
      ),
    );
    if (!mounted || saved != true) return;
    await _refresh();
    if (!mounted) return;
    final ranking = await widget.reloadRanking?.call();
    if (mounted && ranking != null) {
      setState(() => _updatedRanking = ranking);
    }
  }

  @override
  void initState() {
    super.initState();
    controller = StudentPerformanceController(widget.load)..load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
              title:
                  Text(widget.student.name, overflow: TextOverflow.ellipsis)),
          body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final data = controller.summary;
                final ranking = _updatedRanking ?? widget.student;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: Center(
                      child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Text(widget.scope,
                            style: Theme.of(context).textTheme.titleLarge),
                        if (widget.showCircles) Text(widget.student.circles),
                        const SizedBox(height: 12),
                        if (data != null) ...[
                          if (data.canAdjust && widget.submitAdjustment != null)
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: FilledButton.icon(
                                  onPressed: controller.loading
                                      ? null
                                      : () => _adjust(data.points.total),
                                  icon: const Icon(Icons.tune),
                                  label: const Text('تعديل النقاط'),
                                ),
                              ),
                            ),
                          _Section(title: 'ملخص الأداء', children: [
                            Wrap(spacing: 24, runSpacing: 12, children: [
                              ReportMetric(
                                  label: 'مجموع النقاط',
                                  value: reportNumber(data.points.total)),
                              ReportMetric(
                                  label: 'الجلسات المسجلة',
                                  value: '${data.recorded}'),
                              ReportMetric(
                                  label: 'الصفحات المسمّعة',
                                  value: data.pages == null
                                      ? 'غير مسجّل'
                                      : reportNumber(data.pages!)),
                              ReportMetric(
                                  label: 'الحضور الفعلي',
                                  value: attendanceText(data.rate)),
                              if (ranking.mosqueRank != null)
                                ReportMetric(
                                    label: 'ترتيب المسجد',
                                    value: '${ranking.mosqueRank}'),
                              for (final circle in ranking.circleRanks)
                                ReportMetric(
                                    label: 'ترتيب حلقة ${circle.name}',
                                    value: '${circle.rank}'),
                            ]),
                            if (data.latest != null)
                              _DetailLine(
                                  'آخر تسميع • ${_date(context, data.latest!.date)}',
                                  data.latest!.memorization),
                            if (data.assignment != null)
                              _DetailLine(
                                  'آخر مطلوب للدرس القادم • ${_date(context, data.assignment!.date)}',
                                  data.assignment!.assignment),
                          ]),
                          _Section(title: 'التفقد والدوام', children: [
                            const Text(
                                'الحضور الفعلي يحسب الحاضر والمتأخر من الحالات المسجلة.'),
                            const SizedBox(height: 8),
                            for (final status in [
                              ...AttendanceStatus.values,
                              null
                            ])
                              _AttendanceBar(status, data.attendance[status]!,
                                  data.rate.recorded + data.attendance[null]!),
                          ]),
                          _Section(title: 'تفاصيل النقاط', children: [
                            _Points(data.points),
                            if (data.history.length > 1)
                              _PointsTrend(data.history
                                  .take(StudentPerformanceController.pageSize)
                                  .toList()),
                          ]),
                          if (widget.loadAdjustments case final load?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: PointAdjustmentHistory(
                                key: ValueKey(_adjustmentHistoryVersion),
                                load: load,
                              ),
                            ),
                          Text('سجل الجلسات والتسميع',
                              style: Theme.of(context).textTheme.titleLarge),
                          if (controller.sessions.isEmpty)
                            const Text('لا توجد جلسات مسجلة في هذا النطاق'),
                          for (final session in controller.sessions)
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              childrenPadding: const EdgeInsetsDirectional.only(
                                  start: 12, bottom: 12),
                              expandedCrossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              title: Text(_date(context, session.date)),
                              subtitle: Text([
                                if (widget.showCircles) session.circle,
                                _status(session.attendance),
                                session.pages == null
                                    ? 'الصفحات غير مسجلة'
                                    : '${reportNumber(session.pages!)} صفحة',
                                '${reportNumber(session.points.total)} نقطة',
                              ].join(' • ')),
                              children: [
                                _DetailLine('المسمّع', session.memorization),
                                _DetailLine(
                                    'المطلوب للدرس القادم', session.assignment),
                                _DetailLine(
                                    'عدد الصفحات',
                                    session.pages == null
                                        ? ''
                                        : reportNumber(session.pages!)),
                                _Points(session.points),
                                if (session.notes.isNotEmpty)
                                  _DetailLine('ملاحظات المدرّس', session.notes),
                              ],
                            ),
                        ],
                        if (controller.loading) const LinearProgressIndicator(),
                        if (controller.failed)
                          ReportRetry(
                              label: 'تعذر تحميل بيانات الطالب',
                              retry: controller.retry),
                        if (controller.hasMore &&
                            !controller.loading &&
                            !controller.failed)
                          TextButton(
                              onPressed: () => controller.load(append: true),
                              child: const Text('عرض جلسات أقدم')),
                      ],
                    ),
                  )),
                );
              }),
        ),
      );
}

String _status(AttendanceStatus? status) => switch (status) {
      AttendanceStatus.present => 'حاضر',
      AttendanceStatus.absent => 'غائب',
      AttendanceStatus.late => 'متأخر',
      AttendanceStatus.excused => 'غائب بعذر',
      null => 'لم يُسجّل',
    };

String _date(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatCompactDate(date);

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  ...children,
                ]),
          ),
        ),
      );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          Text(value.isEmpty ? 'غير مسجّل' : value),
        ]),
      );
}

class _AttendanceBar extends StatelessWidget {
  const _AttendanceBar(this.status, this.count, this.total);
  final AttendanceStatus? status;
  final int count, total;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${_status(status)}: $count'),
          if (total > 0)
            ExcludeSemantics(
                child: LinearProgressIndicator(value: count / total)),
        ]),
      );
}

class _Points extends StatelessWidget {
  const _Points(this.points);
  final PointBreakdown points;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final item in points.components.entries)
          _line(
              item.key,
              item.value > 0
                  ? '+${reportNumber(item.value)}'
                  : reportNumber(item.value)),
        const Divider(),
        _line('المجموع', reportNumber(points.total)),
      ]);

  Widget _line(String name, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(name)),
          Text(value, textDirection: TextDirection.ltr),
        ]),
      );
}

class _PointsTrend extends StatelessWidget {
  const _PointsTrend(this.sessions);
  final List<PerformanceSession> sessions;

  @override
  Widget build(BuildContext context) {
    final ordered = sessions.reversed.toList();
    final points =
        ordered.map((session) => session.points.total.toDouble()).toList();
    final low = points.reduce((a, b) => a < b ? a : b);
    final high = points.reduce((a, b) => a > b ? a : b);
    final pad = low == high ? 1.0 : (high - low) * 0.1;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('النقاط في الجلسات الأخيرة'),
        const SizedBox(height: 8),
        Semantics(
          label: 'مجموع النقاط لكل جلسة مسجلة، من الأقدم إلى الأحدث',
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
                height: 112,
                child: LineChart(LineChartData(
                  minY: low - pad,
                  maxY: high + pad,
                  lineBarsData: [
                    LineChartBarData(
                      color: Theme.of(context).colorScheme.primary,
                      spots: [
                        for (var index = 0; index < points.length; index++)
                          FlSpot(index.toDouble(), points[index])
                      ],
                      dotData: const FlDotData(show: true),
                    )
                  ],
                  titlesData: const FlTitlesData(
                    topTitles: AxisTitles(),
                    rightTitles: AxisTitles(),
                    leftTitles: AxisTitles(
                        sideTitles:
                            SideTitles(showTitles: true, reservedSize: 44)),
                    bottomTitles: AxisTitles(),
                  ),
                ))),
          ),
        ),
        Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_date(context, ordered.first.date)),
                Text(_date(context, ordered.last.date))
              ],
            )),
      ]),
    );
  }
}
