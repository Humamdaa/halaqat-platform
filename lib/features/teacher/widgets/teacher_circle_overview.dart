import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../models/teacher_circle_report.dart';
import '../../supervisor/student_performance_screen.dart';
import '../teacher_date_format.dart';

class TeacherCircleOverview extends StatelessWidget {
  const TeacherCircleOverview({
    super.key,
    required this.report,
    required this.onStudent,
  });

  final TeacherCircleReport report;
  final ValueChanged<TeacherStudentSummary> onStudent;

  @override
  Widget build(BuildContext context) {
    final sessions = report.sessions.take(12).toList().reversed.toList();
    final attendance = report.attendance;
    final pages = report.pages;
    final dates = [for (final item in sessions) item.session.sessionDate];
    final followUp =
        report.students.where((item) => item.lowAttendance || item.declining);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ResponsiveCards(maxColumns: 4, minWidth: 150, cards: [
        _Statistic(Icons.groups_outlined, 'الطلاب المسجلون',
            '${report.students.length}'),
        _Statistic(
            Icons.event_note_outlined, 'الجلسات', '${report.sessions.length}'),
        _Statistic(
          Icons.how_to_reg_outlined,
          'متوسط الحضور الفعلي',
          attendance.fraction == null
              ? 'غير مسجّل'
              : '${(attendance.fraction! * 100).round()}٪',
          detail: attendance.recorded == 0
              ? null
              : '${attendance.attended} من ${attendance.recorded} حالة',
        ),
        _Statistic(Icons.menu_book_outlined, 'الصفحات المسمّعة',
            pages == null ? 'غير مسجّل' : reportNumber(pages)),
      ]),
      const SizedBox(height: 24),
      Text('طلاب يحتاجون إلى متابعة',
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      if (followUp.isEmpty)
        const Card(
            child: ListTile(
          leading: Icon(Icons.fact_check_outlined),
          title: Text('لا توجد مؤشرات متابعة في السجلات الحالية.'),
        ))
      else
        _ResponsiveCards(maxColumns: 2, minWidth: 330, cards: [
          for (final student in followUp)
            _FollowUpCard(student: student, onTap: () => onStudent(student)),
        ]),
      const SizedBox(height: 24),
      _ResponsiveCards(maxColumns: 2, minWidth: 365, cards: [
        _TrendCard(
          title: 'الحضور الفعلي في آخر ١٢ جلسة',
          icon: Icons.insights_outlined,
          dates: dates,
          values: [
            for (final item in sessions)
              if (item.attendance.fraction case final fraction?)
                fraction * 100
              else
                null
          ],
          percentage: true,
        ),
        _TrendCard(
          title: 'الصفحات المسمّعة في آخر ١٢ جلسة',
          icon: Icons.auto_stories_outlined,
          dates: dates,
          values: [for (final item in sessions) item.pages?.toDouble()],
        ),
      ]),
    ]);
  }
}

class _ResponsiveCards extends StatelessWidget {
  const _ResponsiveCards(
      {required this.cards, required this.maxColumns, required this.minWidth});
  final List<Widget> cards;
  final int maxColumns;
  final double minWidth;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        const gap = 12.0;
        final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(1, maxColumns);
        final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card)
          ],
        );
      });
}

class _Statistic extends StatelessWidget {
  const _Statistic(this.icon, this.label, this.value, {this.detail});
  final IconData icon;
  final String label, value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 116),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Icon(icon, size: 18),
            ),
            const SizedBox(height: 8),
            Text(value,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text(label, style: theme.textTheme.bodyMedium),
            if (detail != null)
              Text(detail!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

class _FollowUpCard extends StatelessWidget {
  const _FollowUpCard({required this.student, required this.onTap});
  final TeacherStudentSummary student;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              CircleAvatar(
                foregroundColor: theme.colorScheme.onTertiaryContainer,
                backgroundColor: theme.colorScheme.tertiaryContainer,
                child: const Icon(Icons.flag_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(student.ranking.name,
                      style: theme.textTheme.titleMedium)),
            ]),
            const SizedBox(height: 12),
            if (student.lowAttendance)
              Text(
                  'حضور أقل من ٧٥٪ · ${attendanceText(student.ranking.attendance)}'),
            if (student.declining)
              const Text(
                  'انخفض متوسط الصفحات في آخر ٣ سجلات مقارنة بالثلاثة السابقة'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: Text('عرض ملف الطالب',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(color: theme.colorScheme.primary))),
              Icon(Icons.chevron_left, color: theme.colorScheme.primary),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.title,
    required this.icon,
    required this.dates,
    required this.values,
    this.percentage = false,
  });
  final String title;
  final IconData icon;
  final List<DateTime> dates;
  final List<double?> values;
  final bool percentage;

  String _valueLabel(double value) =>
      percentage ? '${value.round()}٪' : reportNumber(value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textStyle = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final points = [
      for (var index = 0; index < values.length; index++)
        if (values[index] case final value?)
          FlSpot(index.toDouble(), value)
        else
          FlSpot.nullSpot,
    ];
    final hasData = values.any((value) => value != null);
    final maximum = percentage
        ? 100.0
        : values.whereType<double>().fold<double>(
              0,
              (max, value) => value > max ? value : max,
            );
    final step = percentage
        ? 25.0
        : (maximum / 4).ceilToDouble().clamp(1.0, double.infinity);
    final maxY = percentage
        ? 100.0
        : (maximum / step).ceilToDouble().clamp(1.0, 4.0) * step;
    final last = dates.length - 1;
    final labelIndices = {0, if (dates.length > 4) last ~/ 2, last};

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
          ]),
          const SizedBox(height: 16),
          if (!hasData)
            const Text('لا توجد قياسات مسجلة بعد.')
          else
            Semantics(
              label: [
                title,
                for (var index = 0; index < values.length; index++)
                  '${formatTeacherDate(dates[index])} · ${values[index] == null ? 'غير مسجّل' : _valueLabel(values[index]!)}',
              ].join('\n'),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SizedBox(
                  height: 190,
                  child: LineChart(LineChartData(
                    minX: -0.5,
                    maxX: last + 0.5,
                    minY: 0,
                    maxY: maxY,
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: step,
                      getDrawingHorizontalLine: (_) => FlLine(
                          color: theme.colorScheme.outlineVariant,
                          strokeWidth: 1),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: points,
                        color: percentage
                            ? theme.colorScheme.primary
                            : theme.colorScheme.tertiary,
                        barWidth: 2,
                        dotData: const FlDotData(show: true),
                      ),
                    ],
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                        showTitles: true,
                        interval: step,
                        reservedSize: 45,
                        getTitlesWidget: (value, meta) => Text(
                            _valueLabel(value),
                            style: textStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      )),
                      bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        reservedSize: 27,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (value != index || !labelIndices.contains(index)) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            space: 6,
                            fitInside: SideTitleFitInsideData.fromTitleMeta(
                                meta,
                                distanceFromEdge: 0),
                            child: Text(
                                formatTeacherDate(dates[index],
                                    includeYear: false),
                                style: textStyle),
                          );
                        },
                      )),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) =>
                            theme.colorScheme.inverseSurface,
                        getTooltipItems: (spots) => [
                          for (final spot in spots)
                            LineTooltipItem(
                              '${formatTeacherDate(dates[spot.x.toInt()])}\n${_valueLabel(spot.y)}',
                              TextStyle(
                                  color: theme.colorScheme.onInverseSurface),
                            ),
                        ],
                      ),
                    ),
                  )),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
