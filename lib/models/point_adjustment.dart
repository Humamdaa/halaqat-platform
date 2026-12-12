import 'student_performance.dart';

class PointAdjustment {
  PointAdjustment.fromMap(ReportMap row)
      : amount = row['amount'] as num,
        reason = row['reason'] as String,
        teacher = row['teacher_name'] as String,
        createdAt = DateTime.parse(row['created_at'] as String);

  final num amount;
  final String reason, teacher;
  final DateTime createdAt;
}

class StudentScore {
  StudentScore.fromMap(ReportMap row)
      : studentId = row['student_id'] as String,
        rank = row['rank'] as int,
        total = row['total'] as num;

  final String studentId;
  final int rank;
  final num total;
}

class PointAdjustmentRequest {
  const PointAdjustmentRequest(this.amount, this.reason, this.id);

  static const maximum = 10000;
  final num amount;
  final String reason, id;

  static num? parseMagnitude(String input) {
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var normalized = input.trim().replaceAll('٫', '.');
    for (var index = 0; index < 10; index++) {
      normalized = normalized
          .replaceAll(eastern[index], '$index')
          .replaceAll(persian[index], '$index');
    }
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) return null;
    final value = num.tryParse(normalized);
    return value != null && value > 0 && value <= maximum ? value : null;
  }
}

enum PointAdjustmentRejection implements Exception { permission, validation }
