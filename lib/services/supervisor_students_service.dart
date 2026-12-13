import 'package:flutter/foundation.dart';

import '../features/supervisor/mosque_admin/mosque_admin_models.dart';
import '../models/student_performance.dart';
import 'supabase_service.dart';

class SupervisorStudentsService {
  const SupervisorStudentsService();

  Future<List<MosqueTerm>> terms(String mosqueId) => _load(
      'terms SELECT', () => SupabaseService.instance.termsForMosque(mosqueId));

  Future<RankingReport> ranking(
          String mosqueId, String termId, String? circleId) =>
      _load(
        'supervisor_student_report ranking (${circleId == null ? 'mosque' : 'circle'})',
        () async =>
            RankingReport.fromMap(await _report(mosqueId, termId, circleId)),
      );

  Future<StudentPerformance> performance(
    String mosqueId,
    String termId,
    String? circleId,
    String studentId,
    int offset,
  ) =>
      _load(
          'supervisor_student_report performance',
          () async => StudentPerformance.fromMap(
                await _report(mosqueId, termId, circleId, studentId, offset),
              ));

  Future<T> _load<T>(String operation, Future<T> Function() request) async {
    try {
      return await request();
    } catch (error, stack) {
      if (kDebugMode) {
        debugPrint('[Supervisor students] $operation failed: '
            '${error.runtimeType}');
        debugPrintStack(stackTrace: stack);
      }
      rethrow;
    }
  }

  Future<ReportMap> _report(String mosqueId, String termId, String? circleId,
      [String? studentId, int offset = 0]) async {
    return await SupabaseService.instance.client.rpc<ReportMap>(
      'supervisor_student_report',
      params: {
        'p_mosque_id': mosqueId,
        'p_term_id': termId,
        'p_circle_id': circleId,
        'p_student_id': studentId,
        'p_offset': offset,
      },
    );
  }
}
