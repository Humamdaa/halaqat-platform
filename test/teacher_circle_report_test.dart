import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/features/teacher/widgets/teacher_circle_overview.dart';
import 'package:halaqat_real_app/models/teacher_circle_report.dart';
import 'package:halaqat_real_app/models/teacher_models.dart';

TeacherCircleReport sampleReport({bool empty = false}) {
  Map<String, dynamic> session(String id,
          {int present = 0,
          int late = 0,
          int excused = 0,
          int absent = 0,
          int enrolled = 0,
          int recorded = 0,
          num? pages}) =>
      {
        'id': id,
        'session_date': '2026-12-01',
        'present': present,
        'late': late,
        'excused': excused,
        'absent': absent,
        'expected': enrolled,
        'roster_recorded': recorded,
        'pages': pages,
      };

  return TeacherCircleReport.fromMap(
      {
        'students': empty
            ? []
            : [
                {
                  'student_id': 'student',
                  'full_name': 'أحمد',
                  'circle_names': 'حلقة النور',
                  'total': -2.5,
                  'rank': 1,
                  'recorded': 3,
                  'attended': 1,
                  'attendance_count': 3,
                  'pages': 1.5,
                  'low_attendance': true,
                  'declining': true,
                },
              ],
        'sessions': empty
            ? []
            : [
                session('1',
                    present: 2,
                    excused: 1,
                    enrolled: 3,
                    recorded: 3,
                    pages: 1.5),
                session('2', late: 1, absent: 2, enrolled: 4, recorded: 3),
                session('3', enrolled: 4, pages: 0),
              ],
      },
      (row) => TeacherSession(
            id: row['id'] as String,
            circleId: 'circle',
            termId: 'term',
            sessionDate: DateTime.parse(row['session_date'] as String),
          ));
}

void main() {
  test(
      'keeps negative points, counts excused separately and preserves missing data',
      () {
    final report = sampleReport();
    expect(report.attendance.fraction, 0.5);
    expect(report.pages, 1.5);
    expect(report.students.single.ranking.points, -2.5);
    expect(report.students.single.ranking.mosqueRank, isNull);
    expect(report.students.single.ranking.circleRanks.single.rank, 1);
    expect(report.sessions.map((session) => session.completionLabel), [
      'اكتمل التفقد',
      'التفقد غير مكتمل',
      'لم يبدأ التفقد',
    ]);
    expect(report.sessions.last.attendance.fraction, isNull);
    expect(sampleReport(empty: true).pages, isNull);
  });

  for (final width in [360.0, 1000.0]) {
    testWidgets('renders overview and opens follow-up at $width px',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      TeacherStudentSummary? selected;
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TeacherCircleOverview(
                  report: sampleReport(),
                  onStudent: (student) => selected = student,
                ),
              ],
            ),
          ),
        ),
      ));
      expect(find.text('الطلاب المسجلون'), findsOneWidget);
      expect(find.text('الحضور الفعلي في آخر ١٢ جلسة'), findsOneWidget);
      expect(find.text('الصفحات المسمّعة في آخر ١٢ جلسة'), findsOneWidget);
      final charts =
          tester.widgetList<LineChart>(find.byType(LineChart)).toList();
      expect(charts, hasLength(2));
      final points = charts.last.data.lineBarsData.single.spots;
      expect(points.first.y, 0);
      expect(points[1], FlSpot.nullSpot);
      expect(points.last.y, 1.5);
      await tester.tap(find.text('أحمد'));
      expect(selected?.ranking.id, 'student');
      expect(tester.takeException(), isNull);
    });
  }
}
