import 'student_performance.dart';
import 'teacher_models.dart';

class TeacherCircleReport {
  TeacherCircleReport.fromMap(
    ReportMap data,
    TeacherSession Function(ReportMap) sessionFromMap,
  )   : students = List.unmodifiable(
          (data['students'] as List)
              .cast<ReportMap>()
              .map(TeacherStudentSummary.fromMap),
        ),
        sessions = List.unmodifiable(
          (data['sessions'] as List).cast<ReportMap>().map(
                (row) =>
                    TeacherSessionSummary.fromMap(row, sessionFromMap(row)),
              ),
        );

  final List<TeacherStudentSummary> students;
  final List<TeacherSessionSummary> sessions;

  AttendanceRate get attendance => AttendanceRate(
        sessions.fold(
            0, (total, session) => total + session.attendance.attended),
        sessions.fold(
            0, (total, session) => total + session.attendance.recorded),
      );

  num? get pages {
    final recorded = sessions.map((session) => session.pages).whereType<num>();
    return recorded.isEmpty
        ? null
        : recorded.fold<num>(0, (sum, pages) => sum + pages);
  }
}

class TeacherStudentSummary {
  TeacherStudentSummary.fromMap(ReportMap row)
      : ranking = StudentRanking.fromMap({
          ...row,
          'circle_ranks': {
            'assigned': {'name': row['circle_names'], 'rank': row['rank']},
          },
        }),
        pages = row['pages'] as num?,
        lowAttendance = row['low_attendance'] as bool,
        declining = row['declining'] as bool;

  final StudentRanking ranking;
  final num? pages;
  final bool lowAttendance, declining;
}

class TeacherSessionSummary {
  TeacherSessionSummary.fromMap(ReportMap row, this.session)
      : present = row['present'] as int,
        late = row['late'] as int,
        absent = row['absent'] as int,
        excused = row['excused'] as int,
        expected = row['expected'] as int,
        recorded = row['roster_recorded'] as int,
        pages = row['pages'] as num?;

  final TeacherSession session;
  final int present, late, absent, excused, expected, recorded;
  final num? pages;

  AttendanceRate get attendance =>
      AttendanceRate(present + late, present + late + absent + excused);

  String get completionLabel {
    if (expected == 0) return 'لا يوجد طلاب مسجلون للجلسة';
    if (recorded == 0) return 'لم يبدأ التفقد';
    if (recorded >= expected) return 'اكتمل التفقد';
    return 'التفقد غير مكتمل';
  }
}
