import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/features/supervisor/mosque_admin/mosque_admin_models.dart';
import 'package:halaqat_real_app/features/supervisor/supervisor_dashboard.dart';
import 'package:halaqat_real_app/features/supervisor/supervisor_students_controller.dart';
import 'package:halaqat_real_app/models/domain.dart';
import 'package:halaqat_real_app/models/student_performance.dart';
import 'package:halaqat_real_app/services/supervisor_students_service.dart';

class FakeReportService extends SupervisorStudentsService {
  bool fail = false;
  bool empty = false;
  Completer<RankingReport>? delayed;
  bool activeTerm = false;
  final requests = <(String, String?)>[];

  @override
  Future<List<MosqueTerm>> terms(String mosqueId) async => [
        MosqueTerm(id: 'latest', name: 'دورة الشتاء', isActive: activeTerm),
        const MosqueTerm(id: 'previous', name: 'دورة الصيف', isActive: false),
      ];

  @override
  Future<RankingReport> ranking(
      String mosqueId, String termId, String? circleId) async {
    requests.add((termId, circleId));
    if (fail) throw StateError('Test failure');
    if (termId == 'previous' && delayed != null) return delayed!.future;
    return rankingFixture(circleId: circleId, empty: empty);
  }

  @override
  Future<StudentPerformance> performance(
    String mosqueId,
    String termId,
    String? circleId,
    String studentId,
    int offset,
  ) async =>
      performanceFixture();
}

RankingReport rankingFixture({String? circleId, bool empty = false}) {
  ReportMap row(String id, String name, int rank, num points) => {
        'student_id': id,
        'full_name': name,
        'username': 'user-$id',
        'circle_names': 'حلقة النور',
        'total': points,
        'rank': rank,
        'mosque_rank': rank,
        'recorded': id == '2' ? 0 : 1,
        'attended': id == '2' ? 0 : 1,
        'attendance_count': id == '2' ? 0 : 1,
        'circle_ranks': {
          'light': {'name': 'حلقة النور', 'rank': rank}
        },
      };
  return RankingReport.fromMap({
    'circles': [
      {'id': 'light', 'name': 'حلقة النور'},
      {'id': 'second', 'name': 'حلقة الفجر'},
    ],
    'rows': empty
        ? <ReportMap>[]
        : [
            if (circleId != 'second')
              row('1', 'أَحمد عبد الرحمن محمد عبد الله', 1, 0),
            row('2', 'علي', 1, 0),
            if (circleId != 'second') row('3', 'إبراهيم', 2, -2.5),
          ],
  });
}

StudentPerformance performanceFixture({int historyCount = 1}) {
  final points = <String, num>{
    'total': -2.5,
    'attendance_points': -0.5,
    'memorization_points': 1.5,
    'dua_points': 0,
    'participation_points': 0,
    'clothing_points': 0,
    'bonus_points': 0,
    'deduction_points': 3.5,
  };
  final session = <String, dynamic>{
    ...points,
    'session_date': '2024-01-03',
    'circle_name': 'حلقة النور',
    'attendance_status': 'late',
    'memorized_pages': 1.5,
    'memorization_text': 'آخر سورة البقرة',
  };
  return StudentPerformance.fromMap({
    ...points,
    'pages': 1.5,
    'recorded': 5,
    'present': 1,
    'late': 1,
    'absent': 1,
    'excused': 1,
    'unrecorded': 2,
    'latest': session,
    'history': List<ReportMap>.filled(historyCount, session),
  });
}

Widget dashboard(FakeReportService service) => MaterialApp(
      home: Scaffold(
          body: SupervisorDashboard(
        service: service,
        membership: Membership(
          id: 'm',
          profileId: 'p',
          mosqueId: 'mosque',
          mosqueName: 'المسجد',
          role: AppRole.supervisor,
        ),
      )),
    );

void main() {
  test('search, sort and circle changes preserve official ranks', () async {
    final service = FakeReportService();
    final controller = SupervisorStudentsController('mosque', service);
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.term!.id, 'latest');
    expect(controller.visibleRows.map((row) => row.rank), [1, 1, 2]);
    controller.search('احمد');
    expect(controller.visibleRows.single.id, '1');
    controller.search('USER-3');
    controller.selectSort(RankingSort.name);
    expect(controller.visibleRows.single.rank, 2);
    controller.search('');
    await controller.selectMode(true);
    expect(controller.circleId, 'light');
    await controller.selectCircle('second');
    await controller.refresh();
    expect(controller.circleId, 'second');
    expect(controller.visibleRows.single.id, '2');
    expect(service.requests.last, ('latest', 'second'));
  });

  test('ignores stale term response', () async {
    final service = FakeReportService()..activeTerm = true;
    final controller = SupervisorStudentsController('mosque', service);
    addTearDown(controller.dispose);
    await controller.refresh();
    service.delayed = Completer<RankingReport>();
    final previous = controller.selectTerm(controller.terms.last);
    await controller.selectTerm(controller.terms.first);
    service.delayed!.complete(rankingFixture(empty: true));
    await previous;
    expect(controller.term!.id, 'latest');
    expect(controller.visibleRows, isNotEmpty);
  });

  test('attendance denominator, signed deduction and fractional pages', () {
    final data = performanceFixture();
    expect(data.rate.attended, 2);
    expect(data.rate.recorded, 4);
    expect(data.rate.fraction, 0.5);
    expect(data.attendance[null], 2);
    expect(const AttendanceRate(0, 0).fraction, isNull);
    expect(data.pages, 1.5);
    expect(data.points.total, -2.5);
    expect(data.points.components['الخصم اليدوي'], -3.5);
  });

  test('history pages retain loaded entries and retry the failed offset',
      () async {
    final offsets = <int>[];
    final controller = StudentPerformanceController((offset) async {
      offsets.add(offset);
      if (offset > 0 && offsets.length == 2) throw StateError('Offline');
      return performanceFixture(historyCount: offset == 0 ? 21 : 1);
    });
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.sessions, hasLength(20));
    expect(controller.hasMore, isTrue);
    await controller.load(append: true);
    expect(controller.failed, isTrue);
    expect(controller.sessions, hasLength(20));
    await controller.retry();
    expect(offsets, [0, 20, 20]);
    expect(controller.sessions, hasLength(21));
    expect(controller.hasMore, isFalse);
  });

  for (final width in [360.0, 680.0, 1100.0]) {
    testWidgets('ranking and student navigation at $width px', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(dashboard(FakeReportService()));
      await tester.pumpAndSettle();
      expect(find.text('إدارة الطلاب'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'لا نتائج');
      await tester.pumpAndSettle();
      expect(find.text('لا توجد نتائج مطابقة'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'احمد');
      await tester.pumpAndSettle();
      final name = find.text('أَحمد عبد الرحمن محمد عبد الله');
      await tester.ensureVisible(name);
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(find.text('ملخص الأداء'), findsOneWidget);
      expect(find.text('1.5'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('احمد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('loading, network failure, retry and empty enrollment',
      (tester) async {
    final service = FakeReportService()..fail = true;
    await tester.pumpWidget(dashboard(service));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل الترتيب'), findsOneWidget);
    service
      ..fail = false
      ..empty = true;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('لا يوجد طلاب مسجلون'));
    expect(find.text('لا يوجد طلاب مسجلون'), findsOneWidget);
  });
}
