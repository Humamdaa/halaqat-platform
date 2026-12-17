import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';
import '../../models/domain.dart';
import '../../models/teacher_models.dart' show StudentSessionRecord;
import '../../models/point_adjustment.dart';
import '../../models/student_performance.dart';
import '../../services/point_adjustment_service.dart';
import '../shared/point_adjustment_history.dart';
import '../shared/profile_screen.dart';

part 'session_history.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key, required this.membership});
  final Membership membership;
  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      StudentProgress(membership: widget.membership),
      const ProfileScreen()
    ];
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(child: pages[index]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (v) => setState(() => index = v),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.insights), label: 'تقدمي'),
              NavigationDestination(
                  icon: Icon(Icons.person), label: 'معلوماتي'),
            ],
          ),
        ));
  }
}

class StudentProgress extends StatefulWidget {
  const StudentProgress({super.key, required this.membership});
  final Membership membership;

  @override
  State<StudentProgress> createState() => _StudentProgressState();
}

class _StudentProgressState extends State<StudentProgress> {
  static const service = PointAdjustmentService();
  late Future<({StudentScore score, List<ReportMap> sessions})> _progress;

  @override
  void initState() {
    super.initState();
    _progress = service.studentProgress(widget.membership.mosqueId);
  }

  void _retry() {
    setState(
        () => _progress = service.studentProgress(widget.membership.mosqueId));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _progress,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
                child: CircularProgressIndicator(
              semanticsLabel: 'جارٍ تحميل تقدمك',
            ));
          }
          final data = snapshot.data;
          if (data == null) {
            return Center(
                child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Icon(Icons.cloud_off_outlined, size: 40),
                const SizedBox(height: 12),
                Text(AppError.from(snapshot.error).message,
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة')),
              ]),
            ));
          }
          final history = data.sessions;
          final latest = history.isEmpty ? null : history.first;
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                    children: [
                      Text('تقدمي',
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      _Pair(
                        _Metric(
                            Icons.stars_rounded,
                            'مجموع النقاط',
                            '${data.score.total}',
                            colors.primary,
                            colors.onPrimary),
                        _Metric(
                            Icons.emoji_events_rounded,
                            'ترتيبي في المسجد',
                            '#${data.score.rank}',
                            colors.secondaryContainer,
                            colors.onSecondaryContainer),
                      ),
                      const SizedBox(height: 12),
                      _Pair(
                        _Reading(
                            Icons.menu_book_rounded,
                            'آخر تسميع',
                            latest?['memorization_text'],
                            'لم يُسجّل تسميع بعد'),
                        _Reading(
                            Icons.bookmark_added_outlined,
                            'المطلوب القادم',
                            latest?['next_memorization_text'],
                            'لم يُحدّد المطلوب بعد'),
                        minimum: 280,
                      ),
                      const SizedBox(height: 12),
                      _Attendance(history),
                      const SizedBox(height: 24),
                      PointAdjustmentHistory(
                          expandable: true,
                          load: (offset) => service.history(
                              studentId: data.score.studentId, offset: offset)),
                      const SizedBox(height: 24),
                      _SessionHistory(history),
                    ]),
              ));
        },
      );
}

class _Pair extends StatelessWidget {
  const _Pair(this.first, this.second, {this.minimum = 130});
  final Widget first, second;
  final double minimum;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (box.maxWidth < minimum * 2 * scale + 8) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, const SizedBox(height: 8), second]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: first),
          const SizedBox(width: 8),
          Expanded(child: second)
        ]);
      });
}

class _Metric extends StatelessWidget {
  const _Metric(
      this.icon, this.label, this.value, this.background, this.foreground);
  final IconData icon;
  final String label, value;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) => Card(
      color: background,
      elevation: 0,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
          child: Column(children: [
            Icon(icon, color: foreground, size: 28),
            const SizedBox(height: 6),
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: foreground, fontWeight: FontWeight.bold))),
            Text(label,
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: foreground, fontWeight: FontWeight.w600)),
          ])));
}

String _display(Object? raw, [String fallback = 'غير مسجّل']) {
  final text = raw?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

class _Reading extends StatelessWidget {
  const _Reading(this.icon, this.title, this.value, this.empty);
  final IconData icon;
  final String title, empty;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(color: theme.colorScheme.primary)))
              ]),
              const SizedBox(height: 8),
              Text(_display(value, empty),
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.65)),
            ])));
  }
}

const _statuses = {
  'present': ('حاضر', Color(0xff15836b)),
  'absent': ('غائب', Color(0xffce4557)),
  'late': ('متأخر', Color(0xffdc901b)),
  'excused': ('بعذر', Color(0xff4974cc)),
  'unknown': ('غير مسجّل', Color(0xff89919d)),
};

String _status(ReportMap row) {
  final code = row['attendance_status']?.toString();
  return code != null && _statuses.containsKey(code) ? code : 'unknown';
}

class _Attendance extends StatelessWidget {
  const _Attendance(this.history);
  final List<ReportMap> history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = {for (final code in _statuses.keys) code: 0};
    for (final row in history) {
      counts.update(_status(row), (count) => count + 1);
    }
    final effective = counts['present']! + counts['late']! + counts['excused']!;
    final total = history.length;
    final rate =
        total == 0 ? '—' : '${(effective / total * 100).toStringAsFixed(0)}%';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('الحضور', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (total == 0)
                    const Text('لا توجد جلسات لعرض نسبة الحضور بعد.')
                  else ...[
                    _Pair(
                        Center(
                            child: SizedBox.square(
                                dimension: 144,
                                child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      ExcludeSemantics(
                                          child: PieChart(PieChartData(
                                        centerSpaceRadius: 51,
                                        sectionsSpace: 2,
                                        startDegreeOffset: -90,
                                        pieTouchData:
                                            PieTouchData(enabled: false),
                                        sections: [
                                          for (final item in counts.entries)
                                            if (item.value > 0)
                                              PieChartSectionData(
                                                  value: item.value.toDouble(),
                                                  color:
                                                      _statuses[item.key]!.$2,
                                                  radius: 17,
                                                  showTitle: false)
                                        ],
                                      ))),
                                      SizedBox(
                                          width: 88,
                                          child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(rate,
                                                  semanticsLabel:
                                                      'نسبة الحضور $rate',
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  style: theme
                                                      .textTheme.headlineSmall
                                                      ?.copyWith(
                                                          fontWeight: FontWeight
                                                              .bold)))),
                                    ]))),
                        Column(children: [
                          for (final item in counts.entries)
                            if (item.key != 'unknown' || item.value > 0)
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(children: [
                                    Icon(Icons.circle,
                                        size: 12,
                                        color: _statuses[item.key]!.$2),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(_statuses[item.key]!.$1)),
                                    Text('${item.value}',
                                        style: theme.textTheme.titleMedium),
                                  ])),
                        ]),
                        minimum: 146),
                    const Divider(height: 24),
                    Text(
                        'الحضور المحتسب $effective من $total، ويشمل التأخر والغياب بعذر.',
                        style: theme.textTheme.bodyMedium),
                  ],
                ])));
  }
}
