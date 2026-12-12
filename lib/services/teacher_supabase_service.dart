import '../models/student_performance.dart';
import '../models/teacher_circle_report.dart';
import '../models/teacher_models.dart';
import 'supabase_service.dart';

extension TeacherSupabaseService on SupabaseService {
  Future<TeacherCircleReport> getTeacherCircleReport(
          TeacherCircle circle) async =>
      TeacherCircleReport.fromMap(
          await _teacherReport(circle), _sessionFromMap);

  Future<StudentPerformance> getTeacherStudentPerformance(
    TeacherCircle circle,
    String studentId,
    int offset,
  ) async =>
      StudentPerformance.fromMap(await _teacherReport(
        circle,
        studentId: studentId,
        offset: offset,
      ));

  Future<ReportMap> _teacherReport(TeacherCircle circle,
          {String? studentId, int offset = 0}) async =>
      await client.rpc<ReportMap>('teacher_circle_report', params: {
        'p_circle_id': circle.id,
        'p_term_id': circle.termId,
        'p_student_id': studentId,
        'p_offset': offset,
      });

  Future<List<TeacherCircle>> getTeacherCircles() async {
    final membershipId = await activeMembershipId();

    final teacher = await client
        .from('teachers')
        .select('id')
        .eq('membership_id', membershipId)
        .maybeSingle();

    if (teacher == null) {
      return [];
    }

    final rows = await client.from('circle_teachers').select(
      '''
          circles!inner(
            id,
            name,
            logo_url,
            term_id,
            is_active,
            terms!inner(
              id,
              name,
              is_active
            )
          )
          ''',
    ).eq('teacher_id', teacher['id']);

    final circles = <TeacherCircle>[];

    for (final row in rows) {
      final circle = _asMap(row['circles']);

      if (circle == null) {
        continue;
      }

      final term = _asMap(circle['terms']);

      if (term == null) {
        continue;
      }

      circles.add(
        TeacherCircle(
          id: circle['id'].toString(),
          name: circle['name']?.toString() ?? '',
          termId: circle['term_id'].toString(),
          termName: term['name']?.toString() ?? '',
          circleIsActive: circle['is_active'] == true,
          termIsActive: term['is_active'] == true,
          logoUrl: circle['logo_url']?.toString(),
        ),
      );
    }

    circles.sort((a, b) {
      if (a.termIsActive != b.termIsActive) {
        return a.termIsActive ? -1 : 1;
      }

      return a.name.compareTo(b.name);
    });

    return circles;
  }

  Future<List<TeacherSession>> getTeacherCircleSessions({
    required String circleId,
    required String termId,
  }) async {
    final rows = await client
        .from('sessions')
        .select(
          'id,circle_id,term_id,session_date,title,notes,created_at',
        )
        .eq('circle_id', circleId)
        .eq('term_id', termId)
        .order('session_date', ascending: false)
        .order('created_at', ascending: false);

    return rows
        .map<TeacherSession>(
          (row) => _sessionFromMap(
            Map<String, dynamic>.from(row),
          ),
        )
        .toList();
  }

  Future<TeacherSession> createTeacherSession({
    required String circleId,
    required String termId,
    required DateTime sessionDate,
    String? title,
  }) async {
    final row = await client
        .from('sessions')
        .insert({
          'circle_id': circleId,
          'term_id': termId,
          'session_date': _dateOnly(sessionDate),
          'title': _nullIfEmpty(title),
          'created_by': userId,
        })
        .select(
          'id,circle_id,term_id,session_date,title,notes',
        )
        .single();

    return _sessionFromMap(
      Map<String, dynamic>.from(row),
    );
  }

  Future<void> deleteTeacherSession(
    String sessionId,
  ) async {
    await client.from('sessions').delete().eq('id', sessionId);
  }

  Future<List<StudentSessionRecord>> getTeacherSessionStudents({
    required TeacherSession session,
  }) async {
    // ==========================================================
    // 1. LOAD STUDENTS
    // ==========================================================

    final rosterResponse = await client.rpc(
      'teacher_session_roster',
      params: {
        'p_session_id': session.id,
      },
    );

    final rosterRows = List<Map<String, dynamic>>.from(
      rosterResponse as List,
    );

    // ==========================================================
    // 2. LOAD EXISTING SESSION RECORDS
    // ==========================================================

    final recordRows = await client
        .from('student_session_records')
        .select()
        .eq('session_id', session.id);

    final recordsByStudent = <String, Map<String, dynamic>>{
      for (final row in recordRows)
        row['student_id'].toString(): Map<String, dynamic>.from(row),
    };

    // ==========================================================
    // 3. MERGE ROSTER + EXISTING RECORDS
    // ==========================================================

    final result = <StudentSessionRecord>[];

    for (final row in rosterRows) {
      final studentId = row['student_id'].toString();

      result.add(
        StudentSessionRecord.fromDatabase(
          studentId: studentId,
          fullName: row['full_name']?.toString() ?? '',
          username: row['username']?.toString() ?? '',
          record: recordsByStudent[studentId],
        ),
      );
    }

    result.sort(
      (a, b) => a.fullName.compareTo(b.fullName),
    );

    return result;
  }

  Future<void> saveTeacherSessionRecord({
    required String sessionId,
    required StudentSessionRecord record,
  }) async {
    await client.from('student_session_records').upsert(
          record.toDatabaseMap(
            sessionId: sessionId,
            updatedBy: userId,
          ),
          onConflict: 'session_id,student_id',
        );
  }

  Future<void> saveTeacherSessionRecords({
    required String sessionId,
    required List<StudentSessionRecord> records,
  }) async {
    if (records.isEmpty) {
      return;
    }

    final payload = records
        .map(
          (record) => record.toDatabaseMap(
            sessionId: sessionId,
            updatedBy: userId,
          ),
        )
        .toList();

    await client.from('student_session_records').upsert(
          payload,
          onConflict: 'session_id,student_id',
        );
  }
}

TeacherSession _sessionFromMap(
  Map<String, dynamic> row,
) {
  return TeacherSession(
    id: row['id'].toString(),
    circleId: row['circle_id'].toString(),
    termId: row['term_id'].toString(),
    sessionDate: DateTime.parse(row['session_date'].toString()),
    title: row['title']?.toString(),
    notes: row['notes']?.toString(),
  );
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }

  if (value is List && value.isNotEmpty && value.first is Map) {
    return Map<String, dynamic>.from(value.first as Map);
  }

  return null;
}

String _dateOnly(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');

  return '$year-$month-$day';
}

String? _nullIfEmpty(String? value) {
  final clean = value?.trim() ?? '';
  return clean.isEmpty ? null : clean;
}
