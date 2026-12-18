enum AttendanceStatus {
  present,
  absent,
  late,
  excused,
}

extension AttendanceStatusDb on AttendanceStatus {
  String get dbValue => name;

  static AttendanceStatus? fromDb(
    dynamic value,
  ) {
    final raw = value?.toString();

    for (final status in AttendanceStatus.values) {
      if (status.dbValue == raw) {
        return status;
      }
    }

    return null;
  }
}

class TeacherCircle {
  const TeacherCircle({
    required this.id,
    required this.name,
    required this.termId,
    required this.termName,
    required this.circleIsActive,
    required this.termIsActive,
    this.logoUrl,
  });

  final String id;
  final String name;
  final String termId;
  final String termName;
  final bool circleIsActive;
  final bool termIsActive;
  final String? logoUrl;

  bool get canCreateSession => circleIsActive && termIsActive;
}

class TeacherSession {
  const TeacherSession({
    required this.id,
    required this.circleId,
    required this.termId,
    required this.sessionDate,
    this.title,
    this.notes,
  });

  final String id;
  final String circleId;
  final String termId;
  final DateTime sessionDate;
  final String? title;
  final String? notes;
}

class StudentSessionRecord {
  const StudentSessionRecord({
    required this.studentId,
    required this.fullName,
    required this.username,
    required this.attendanceStatus,
    required this.memorizationText,
    required this.memorizedPages,
    required this.nextMemorizationText,
    required this.attendancePoints,
    required this.memorizationPoints,
    required this.duaPoints,
    required this.participationPoints,
    required this.clothingPoints,
    required this.bonusPoints,
    required this.deductionPoints,
    required this.notes,
  });

  final String studentId;
  final String fullName;
  final String username;
  final AttendanceStatus? attendanceStatus;
  final String memorizationText;
  final double memorizedPages;
  final String nextMemorizationText;
  final double attendancePoints;
  final double memorizationPoints;
  final double duaPoints;
  final double participationPoints;
  final double clothingPoints;
  final double bonusPoints;
  final double deductionPoints;
  final String notes;

  double get totalPoints {
    return attendancePoints +
        memorizationPoints +
        duaPoints +
        participationPoints +
        clothingPoints +
        bonusPoints -
        deductionPoints;
  }

  StudentSessionRecord copyWith({
    AttendanceStatus? attendanceStatus,
    String? memorizationText,
    double? memorizedPages,
    String? nextMemorizationText,
    double? attendancePoints,
    double? memorizationPoints,
    double? duaPoints,
    double? participationPoints,
    double? clothingPoints,
    double? bonusPoints,
    double? deductionPoints,
    String? notes,
  }) {
    return StudentSessionRecord(
      studentId: studentId,
      fullName: fullName,
      username: username,
      attendanceStatus: attendanceStatus ?? this.attendanceStatus,
      memorizationText: memorizationText ?? this.memorizationText,
      memorizedPages: memorizedPages ?? this.memorizedPages,
      nextMemorizationText: nextMemorizationText ?? this.nextMemorizationText,
      attendancePoints: attendancePoints ?? this.attendancePoints,
      memorizationPoints: memorizationPoints ?? this.memorizationPoints,
      duaPoints: duaPoints ?? this.duaPoints,
      participationPoints: participationPoints ?? this.participationPoints,
      clothingPoints: clothingPoints ?? this.clothingPoints,
      bonusPoints: bonusPoints ?? this.bonusPoints,
      deductionPoints: deductionPoints ?? this.deductionPoints,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toDatabaseMap({
    required String sessionId,
    required String? updatedBy,
  }) {
    return {
      'session_id': sessionId,
      'student_id': studentId,
      'attendance_status': attendanceStatus?.dbValue,
      'memorization_text': _nullIfEmpty(memorizationText),
      'memorized_pages': memorizedPages,
      'next_memorization_text': _nullIfEmpty(nextMemorizationText),
      'attendance_points': attendancePoints,
      'memorization_points': memorizationPoints,
      'dua_points': duaPoints,
      'participation_points': participationPoints,
      'clothing_points': clothingPoints,
      'bonus_points': bonusPoints,
      'deduction_points': deductionPoints,
      'notes': _nullIfEmpty(notes),
      'updated_by': updatedBy,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static StudentSessionRecord fromDatabase({
    required String studentId,
    required String fullName,
    required String username,
    Map<String, dynamic>? record,
  }) {
    final data = record ?? const <String, dynamic>{};

    return StudentSessionRecord(
      studentId: studentId,
      fullName: fullName,
      username: username,
      attendanceStatus: AttendanceStatusDb.fromDb(data['attendance_status']),
      memorizationText: data['memorization_text']?.toString() ?? '',
      memorizedPages: _toDouble(data['memorized_pages']),
      nextMemorizationText: data['next_memorization_text']?.toString() ?? '',
      attendancePoints: _toDouble(data['attendance_points']),
      memorizationPoints: _toDouble(data['memorization_points']),
      duaPoints: _toDouble(data['dua_points']),
      participationPoints: _toDouble(data['participation_points']),
      clothingPoints: _toDouble(data['clothing_points']),
      bonusPoints: _toDouble(data['bonus_points']),
      deductionPoints: _toDouble(data['deduction_points']),
      notes: data['notes']?.toString() ?? '',
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String? _nullIfEmpty(String value) {
    final clean = value.trim();
    return clean.isEmpty ? null : clean;
  }
}

class TeacherPointSettings {
  const TeacherPointSettings({
    required this.presentPoints,
    required this.absentPoints,
    required this.latePoints,
    required this.excusedPoints,
    required this.pointsPerMemorizedPage,
  });

  final double presentPoints;
  final double absentPoints;
  final double latePoints;
  final double excusedPoints;
  final double pointsPerMemorizedPage;

  double attendancePointsFor(
    AttendanceStatus status,
  ) {
    switch (status) {
      case AttendanceStatus.present:
        return presentPoints.abs();

      case AttendanceStatus.absent:
        return -absentPoints.abs();

      case AttendanceStatus.late:
        return -latePoints.abs();

      case AttendanceStatus.excused:
        return -excusedPoints.abs();
    }
  }

  double memorizationPointsFor(
    double pages,
  ) {
    return pages * pointsPerMemorizedPage;
  }

  factory TeacherPointSettings.fromMap(
    Map<String, dynamic> map,
  ) {
    return TeacherPointSettings(
      presentPoints: _toDouble(map['present_points']),
      absentPoints: _toDouble(map['absent_points']),
      latePoints: _toDouble(map['late_points']),
      excusedPoints: _toDouble(map['excused_points']),
      pointsPerMemorizedPage: _toDouble(
        map['points_per_memorized_page'],
      ),
    );
  }

  static double _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }
}
