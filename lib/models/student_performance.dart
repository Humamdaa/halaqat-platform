import 'teacher_models.dart';

typedef ReportMap = Map<String, dynamic>;

class StudentRanking {
  StudentRanking.fromMap(ReportMap row)
      : id = row['student_id'] as String,
        name = row['full_name'] as String? ?? 'طالب',
        username = row['username'] as String? ?? '',
        circles = row['circle_names'] as String,
        points = row['total'] as num,
        rank = row['rank'] as int,
        mosqueRank = row['mosque_rank'] as int?,
        sessions = row['recorded'] as int,
        attendance = AttendanceRate(
          row['attended'] as int,
          row['attendance_count'] as int,
        ),
        circleRanks = List.unmodifiable(
          (row['circle_ranks'] as ReportMap? ?? {}).values.map(
                (value) =>
                    (name: value['name'] as String, rank: value['rank'] as int),
              ),
        );

  final String id, name, username, circles;
  final num points;
  final int rank, sessions;
  final int? mosqueRank;
  final AttendanceRate attendance;
  final List<({String name, int rank})> circleRanks;
}

class AttendanceRate {
  const AttendanceRate(this.attended, this.recorded);
  final int attended, recorded;

  double? get fraction => recorded == 0 ? null : attended / recorded;
}

class RankingReport {
  RankingReport.fromMap(ReportMap data)
      : circles = Map.unmodifiable({
          for (final circle in data['circles'] as List)
            circle['id'] as String: circle['name'] as String,
        }),
        rows = List.unmodifiable(
          (data['rows'] as List).cast<ReportMap>().map(StudentRanking.fromMap),
        );

  final Map<String, String> circles;
  final List<StudentRanking> rows;

  AttendanceRate get attendance => AttendanceRate(
        rows.fold(0, (total, row) => total + row.attendance.attended),
        rows.fold(0, (total, row) => total + row.attendance.recorded),
      );
}

class PointBreakdown {
  PointBreakdown.fromMap(ReportMap data)
      : total = data['total'] as num,
        components = Map.unmodifiable({
          'التفقد': data['attendance_points'] as num,
          'التسميع': data['memorization_points'] as num,
          'الدعاء': data['dua_points'] as num,
          'المشاركة': data['participation_points'] as num,
          'اللباس': data['clothing_points'] as num,
          'نقاط إضافية': data['bonus_points'] as num,
          'الخصم اليدوي': -(data['deduction_points'] as num),
          if (data['adjustment_points'] case final num adjustments)
            'تعديلات خارج الجلسات': adjustments,
        });

  final num total;
  final Map<String, num> components;
}

class PerformanceSession {
  PerformanceSession.fromMap(ReportMap data)
      : date = DateTime.parse(data['session_date'] as String),
        circle = data['circle_name'] as String,
        attendance = AttendanceStatusDb.fromDb(data['attendance_status']),
        pages = data['memorized_pages'] as num?,
        memorization = (data['memorization_text'] as String?)?.trim() ?? '',
        assignment = (data['next_memorization_text'] as String?)?.trim() ?? '',
        notes = (data['notes'] as String?)?.trim() ?? '',
        points = PointBreakdown.fromMap(data);

  final DateTime date;
  final String circle, memorization, assignment, notes;
  final AttendanceStatus? attendance;
  final num? pages;
  final PointBreakdown points;
}

class StudentPerformance {
  StudentPerformance.fromMap(ReportMap data)
      : recorded = data['recorded'] as int,
        canAdjust = data['can_adjust'] == true,
        pages = data['pages'] as num?,
        points = PointBreakdown.fromMap(data),
        attendance = Map.unmodifiable({
          for (final status in AttendanceStatus.values)
            status: data[status.name] as int,
          null: data['unrecorded'] as int,
        }),
        latest = data['latest'] == null
            ? null
            : PerformanceSession.fromMap(data['latest'] as ReportMap),
        assignment = data['assignment'] == null
            ? null
            : PerformanceSession.fromMap(data['assignment'] as ReportMap),
        history = List.unmodifiable(
          (data['history'] as List)
              .cast<ReportMap>()
              .map(PerformanceSession.fromMap),
        );

  final int recorded;
  final bool canAdjust;
  final num? pages;
  final PointBreakdown points;
  final Map<AttendanceStatus?, int> attendance;
  final PerformanceSession? latest, assignment;
  final List<PerformanceSession> history;

  AttendanceRate get rate => AttendanceRate(
        attendance[AttendanceStatus.present]! +
            attendance[AttendanceStatus.late]!,
        AttendanceStatus.values
            .fold(0, (count, status) => count + attendance[status]!),
      );
}
