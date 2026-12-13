import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/point_adjustment.dart';
import '../models/student_performance.dart';
import 'supabase_service.dart';

class PointAdjustmentService {
  const PointAdjustmentService();

  static const pageSize = 20;

  Future<void> submit({
    required String studentId,
    required String circleId,
    required String termId,
    required PointAdjustmentRequest request,
  }) async {
    try {
      await SupabaseService.instance.client
          .rpc<String>('adjust_student_points', params: {
        'p_circle_id': circleId,
        'p_term_id': termId,
        'p_student_id': studentId,
        'p_amount': request.amount,
        'p_reason': request.reason,
        'p_request_id': request.id,
      });
    } on PostgrestException catch (error) {
      if (kDebugMode) {
        debugPrint('Point adjustment failed: ${error.runtimeType}');
      }
      if (error.code == '42501') throw PointAdjustmentRejection.permission;
      if (error.code == '22023') throw PointAdjustmentRejection.validation;
      rethrow;
    }
  }

  Future<StudentScore> studentScore(String mosqueId) async =>
      StudentScore.fromMap(
        await SupabaseService.instance.client.rpc<ReportMap>(
            'my_adjusted_student_score',
            params: {'p_mosque_id': mosqueId}),
      );

  Future<({StudentScore score, List<ReportMap> sessions})> studentProgress(
      String mosqueId) async {
    final score = await studentScore(mosqueId);
    final sessions =
        await SupabaseService.instance.studentHistory(score.studentId);
    return (score: score, sessions: sessions);
  }

  Future<List<PointAdjustment>> history({
    required String studentId,
    String? circleId,
    String? termId,
    int offset = 0,
  }) async {
    var query = SupabaseService.instance.client
        .from('student_point_adjustments')
        .select('amount,reason,teacher_name,created_at')
        .eq('student_id', studentId);
    if (circleId != null) query = query.eq('circle_id', circleId);
    if (termId != null) query = query.eq('term_id', termId);
    try {
      final rows = await query
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + pageSize);
      return rows.map(PointAdjustment.fromMap).toList();
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Point adjustment history failed: ${error.runtimeType}');
      }
      rethrow;
    }
  }
}
