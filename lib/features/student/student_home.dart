import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/errors/app_error.dart';
import '../../models/domain.dart';
import '../../models/point_adjustment.dart';
import '../../models/student_performance.dart';
import '../../services/point_adjustment_service.dart';
import '../shared/point_adjustment_history.dart';
import '../shared/profile_screen.dart';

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
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return Center(
                child: TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: Text(AppError.from(snapshot.error).message),
            ));
          }
          final history = data.sessions;
          final present =
              history.where((r) => r['attendance_status'] == 'present').length;
          final absent =
              history.where((r) => r['attendance_status'] == 'absent').length;
          final late =
              history.where((r) => r['attendance_status'] == 'late').length;
          final excused =
              history.where((r) => r['attendance_status'] == 'excused').length;
          final effective = present + late + excused;
          final rate = history.isEmpty ? 0.0 : effective / history.length * 100;
          final latest = history.isNotEmpty ? history.first : null;
          return ListView(padding: const EdgeInsets.all(18), children: [
            const Text('تقدمي',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _Metric('النقاط', data.score.total.toString())),
              const SizedBox(width: 8),
              Expanded(
                  child: _Metric('الحضور', '$effective/${history.length}')),
              const SizedBox(width: 8),
              Expanded(child: _Metric('النسبة', '${rate.toStringAsFixed(0)}%')),
            ]),
            const SizedBox(height: 8),
            _Metric('ترتيبي في المسجد', '#${data.score.rank}'),
            const SizedBox(height: 10),
            Card(
                child: Column(children: [
              ListTile(
                  title: const Text('آخر تسميع'),
                  subtitle: Text(
                      latest?['memorization_text']?.toString().isNotEmpty ==
                              true
                          ? latest!['memorization_text'].toString()
                          : 'لا يوجد')),
              const Divider(height: 1),
              ListTile(
                  title: const Text('المطلوب القادم'),
                  subtitle: Text(latest?['next_memorization_text']
                              ?.toString()
                              .isNotEmpty ==
                          true
                      ? latest!['next_memorization_text'].toString()
                      : 'لا يوجد')),
            ])),
            const SizedBox(height: 12),
            SizedBox(
                height: 220,
                child: Card(
                    child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BarChart(BarChartData(
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: false),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (v, m) {
                                const labels = [
                                  'حاضر',
                                  'غائب',
                                  'متأخر',
                                  'بعذر'
                                ];
                                final i = v.toInt();
                                return Text(i >= 0 && i < labels.length
                                    ? labels[i]
                                    : '');
                              })),
                    ),
                    barGroups: [
                      _bar(0, present),
                      _bar(1, absent),
                      _bar(2, late),
                      _bar(3, excused)
                    ],
                  )),
                ))),
            const SizedBox(height: 12),
            PointAdjustmentHistory(
                load: (offset) => service.history(
                      studentId: data.score.studentId,
                      offset: offset,
                    )),
            const SizedBox(height: 16),
            const Text('سجل الجلسات',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            for (final r in history)
              Card(
                  child: ExpansionTile(
                title: Text(
                    (r['sessions'] as Map?)?['session_date']?.toString() ?? ''),
                subtitle: Text(r['attendance_status']?.toString() ?? ''),
                childrenPadding: const EdgeInsets.all(10),
                children: [
                  ListTile(
                      title: const Text('التسميع'),
                      subtitle: Text(r['memorization_text']?.toString() ?? '')),
                  ListTile(
                      title: const Text('عدد الصفحات'),
                      trailing: Text('${r['memorized_pages'] ?? 0}')),
                  ListTile(
                      title: const Text('المطلوب'),
                      subtitle:
                          Text(r['next_memorization_text']?.toString() ?? '')),
                  ListTile(
                      title: const Text('ملاحظات'),
                      subtitle: Text(r['notes']?.toString() ?? '')),
                ],
              )),
          ]);
        },
      );

  static BarChartGroupData _bar(int x, int y) => BarChartGroupData(
      x: x, barRods: [BarChartRodData(toY: y.toDouble(), width: 22)]);
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Card(
          child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text(label),
        ]),
      ));
}
