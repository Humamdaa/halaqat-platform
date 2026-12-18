import 'package:uuid/uuid.dart';

import 'teacher_models.dart';

typedef SessionJson = Map<String, dynamic>;

class CircleRoster {
  CircleRoster(this.circle, this.students, this.settings);

  final TeacherCircle circle;
  final List<StudentSessionRecord> students;
  final TeacherPointSettings settings;

  factory CircleRoster.fromJson(SessionJson row) => CircleRoster(
        TeacherCircle(
          id: row['id'],
          name: row['name'],
          termId: row['term_id'],
          termName: row['term_name'],
          termIsActive: row['term_active'],
          circleIsActive: row['active'],
        ),
        List.unmodifiable((row['students'] as List).map((student) =>
            StudentSessionRecord.fromDatabase(
              studentId: student['student_id'],
              fullName: student['full_name'],
              username: '',
              record: student,
            ))),
        TeacherPointSettings.fromMap(row['settings']),
      );

  SessionJson toJson() => {
        'id': circle.id,
        'name': circle.name,
        'term_id': circle.termId,
        'term_name': circle.termName,
        'term_active': circle.termIsActive,
        'active': circle.circleIsActive,
        'students': [
          for (final student in students)
            {'student_id': student.studentId, 'full_name': student.fullName},
        ],
        'settings': {
          'present_points': settings.presentPoints,
          'absent_points': settings.absentPoints,
          'late_points': settings.latePoints,
          'excused_points': settings.excusedPoints,
          'points_per_memorized_page': settings.pointsPerMemorizedPage,
        },
      };
}

class PendingSession {
  PendingSession(this.roster, this.session, this.revision);

  final CircleRoster roster;
  final TeacherSession session;
  final String revision;
  String get id => session.id;

  factory PendingSession.create(CircleRoster roster, DateTime date, String title) =>
      PendingSession(
        roster,
        TeacherSession(
          id: const Uuid().v4(),
          circleId: roster.circle.id,
          termId: roster.circle.termId,
          sessionDate: date,
          title: title.isEmpty ? null : title,
        ),
        const Uuid().v4(),
      );

  PendingSession edit(List<StudentSessionRecord> records,
          {String? title, DateTime? date}) =>
      PendingSession(
        CircleRoster(roster.circle, List.unmodifiable(records), roster.settings),
        TeacherSession(
          id: id,
          circleId: session.circleId,
          termId: session.termId,
          sessionDate: date ?? session.sessionDate,
          title: title ?? session.title,
        ),
        const Uuid().v4(),
      );

  SessionJson payload() => {
        'id': id,
        'circle_id': session.circleId,
        'term_id': session.termId,
        'session_date': session.sessionDate.toIso8601String().split('T').first,
        'title': session.title,
        'records': [
          for (final student in roster.students)
            student.toDatabaseMap(sessionId: id, updatedBy: null)
              ..remove('updated_at')
              ..remove('updated_by')
              ..remove('session_id'),
        ],
      };

  SessionJson toJson() => {
        ...roster.toJson(),
        'session': payload(),
        'revision': revision,
      };

  factory PendingSession.fromJson(SessionJson json) {
    final data = json['session'] as SessionJson;
    final records = {
      for (final row in data['records'] as List) row['student_id']: row,
    };
    final roster = CircleRoster.fromJson({
      ...json,
      'students': [
        for (final student in json['students'] as List)
          {
            ...(student as SessionJson),
            ...(records[student['student_id']] as SessionJson),
          },
      ],
    });
    return PendingSession(
      roster,
      TeacherSession(
        id: data['id'],
        circleId: roster.circle.id,
        termId: roster.circle.termId,
        sessionDate: DateTime.parse(data['session_date']),
        title: data['title'],
      ),
      json['revision'],
    );
  }
}
