import 'package:flutter/foundation.dart';

import '../../core/errors/app_error.dart';
import '../../models/offline_session.dart';
import '../../models/teacher_circle_report.dart';
import '../../models/teacher_models.dart';
import '../../services/supabase_service.dart';
import '../../services/teacher_supabase_service.dart';
import 'offline_controller.dart';

class TeacherHomeController extends ChangeNotifier {
  final SupabaseService _service = SupabaseService.instance;
  final _reports = <String, TeacherCircleReport>{};
  final _failedReports = <String>{};
  List<TeacherCircle> _circles = [];
  bool _isLoading = false;
  bool _disposed = false;
  String? _errorMessage;

  List<TeacherCircle> get circles => List.unmodifiable(_circles);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  TeacherCircleReport? reportFor(String circleId) => _reports[circleId];
  bool reportFailed(String circleId) => _failedReports.contains(circleId);

  void updateReport(String circleId, TeacherCircleReport report) {
    if (_disposed) return;
    _reports[circleId] = report;
    _failedReports.remove(circleId);
    notifyListeners();
  }

  Future<void> load() async {
    if (_isLoading || _disposed) return;
    _isLoading = true;
    _errorMessage = null;
    _failedReports.clear();
    notifyListeners();
    try {
      final circles = await _service.getTeacherCircles();
      if (_disposed) return;
      _circles = circles;
      final ids = circles.map((circle) => circle.id).toSet();
      _reports.removeWhere((id, _) => !ids.contains(id));
      notifyListeners();
      const batchSize = 4;
      for (var start = 0;
          start < circles.length && !_disposed;
          start += batchSize) {
        await Future.wait(circles.skip(start).take(batchSize).map(_loadReport));
      }
    } catch (error, stackTrace) {
      _errorMessage = AppError.from(error).message;
      _logError('TeacherHomeController.load', error, stackTrace);
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _loadReport(TeacherCircle circle) async {
    try {
      final report = await _service.getTeacherCircleReport(circle);
      updateReport(circle.id, report);
    } catch (error, stackTrace) {
      if (_disposed) return;
      _failedReports.add(circle.id);
      _logError('TeacherHomeController.loadReport', error, stackTrace);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class TeacherCircleController extends ChangeNotifier {
  TeacherCircleController({
    required this.circle,
    TeacherCircleReport? initialReport,
  })  : report = initialReport,
        _sessions =
            initialReport?.sessions.map((item) => item.session).toList() ?? [];

  final TeacherCircle circle;
  final SupabaseService _service = SupabaseService.instance;

  List<TeacherSession> _sessions;
  TeacherCircleReport? report;
  bool _disposed = false;
  bool _isLoading = false;
  bool _isCreating = false;
  final Set<String> _deletingSessions = {};
  String? _errorMessage;
  String? _actionError;

  List<TeacherSession> get sessions => List.unmodifiable(_sessions);

  bool get isLoading => _isLoading;

  bool get isCreating => _isCreating;

  String? get errorMessage => _errorMessage;

  String? get actionError => _actionError;

  bool isDeleting(String sessionId) {
    return _deletingSessions.contains(sessionId);
  }

  Future<void> load() async {
    if (_isLoading) {
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    if (!_disposed) notifyListeners();

    try {
      report = await _service.getTeacherCircleReport(circle);
      _sessions = report!.sessions.map((item) => item.session).toList();
    } catch (error, stackTrace) {
      _errorMessage = AppError.from(error).message;
      _logError(
        'TeacherCircleController.load',
        error,
        stackTrace,
      );
      try {
        _sessions = await _service.getTeacherCircleSessions(
          circleId: circle.id,
          termId: circle.termId,
        );
        report = null;
      } catch (fallbackError, fallbackStack) {
        _logError('TeacherCircleController.loadSessions', fallbackError,
            fallbackStack);
      }
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<TeacherSession?> createSession({
    required DateTime date,
    String? title,
  }) async {
    if (!circle.canCreateSession || _isCreating) {
      return null;
    }

    _isCreating = true;
    _actionError = null;
    if (!_disposed) notifyListeners();

    try {
      final session = await _service.createTeacherSession(
        circleId: circle.id,
        termId: circle.termId,
        sessionDate: date,
        title: title,
      );

      _sessions = [
        session,
        ..._sessions,
      ];

      _sessions.sort(
        (a, b) => b.sessionDate.compareTo(a.sessionDate),
      );

      return session;
    } catch (error, stackTrace) {
      _actionError = AppError.from(error).message;
      _logError(
        'TeacherCircleController.createSession',
        error,
        stackTrace,
      );

      return null;
    } finally {
      _isCreating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> deleteSession(
    String sessionId,
  ) async {
    if (!circle.canCreateSession || _deletingSessions.contains(sessionId)) {
      return false;
    }

    _deletingSessions.add(sessionId);
    _actionError = null;
    if (!_disposed) notifyListeners();

    try {
      await _service.deleteTeacherSession(
        sessionId,
      );

      _sessions.removeWhere(
        (session) => session.id == sessionId,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = AppError.from(error).message;
      _logError(
        'TeacherCircleController.deleteSession',
        error,
        stackTrace,
      );

      return false;
    } finally {
      _deletingSessions.remove(sessionId);
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class TeacherSessionController extends ChangeNotifier {
  TeacherSessionController({
    required this.session,
    this.local,
    this.offline,
    this.readOnly = false,
  });

  final TeacherSession session;
  final PendingSession? local;
  final OfflineController? offline;
  final bool readOnly;
  bool _disposed = false;
  final SupabaseService _service = SupabaseService.instance;

  List<StudentSessionRecord> _records = [];
  bool _isLoading = false;
  bool _isSavingAll = false;
  final Set<String> _savingStudents = {};
  String? _errorMessage;
  String? _actionError;
  TeacherPointSettings? _pointSettings;

  List<StudentSessionRecord> get records => List.unmodifiable(_records);

  bool get isLoading => _isLoading;

  bool get isSavingAll => _isSavingAll;

  String? get errorMessage => _errorMessage;

  String? get actionError => _actionError;

  TeacherPointSettings? get pointSettings => _pointSettings;

  bool isStudentSaving(String studentId) {
    return _savingStudents.contains(studentId);
  }

  Future<void> load() async {
    if (_isLoading) {
      return;
    }

    _isLoading = true;
    _errorMessage = null;

    if (!_disposed) notifyListeners();

    try {
      if (local case final draft?) {
        _pointSettings = draft.roster.settings;
        _records = draft.roster.students.toList();
        return;
      }
      if (!readOnly) _pointSettings = await _service.getTeacherPointSettings();

      _records = await _service.getTeacherSessionStudents(
        session: session,
      );
    } catch (error, stackTrace) {
      _errorMessage = AppError.from(error).message;

      _logError(
        'TeacherSessionController.load',
        error,
        stackTrace,
      );
    } finally {
      _isLoading = false;

      if (!_disposed) notifyListeners();
    }
  }

  void updateDraft(
    StudentSessionRecord record,
  ) {
    final index = _records.indexWhere(
      (item) => item.studentId == record.studentId,
    );

    if (index == -1) {
      return;
    }

    _records[index] = record;
  }

  Future<bool> saveStudent(
    String studentId,
  ) async {
    if (local != null) return saveAll();
    if (readOnly || _savingStudents.contains(studentId)) {
      return false;
    }

    final index = _records.indexWhere(
      (item) => item.studentId == studentId,
    );

    if (index == -1) {
      return false;
    }

    _savingStudents.add(studentId);
    _actionError = null;
    if (!_disposed) notifyListeners();

    try {
      await _service.saveTeacherSessionRecord(
        sessionId: session.id,
        record: _records[index],
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = AppError.from(error).message;
      _logError(
        'TeacherSessionController.saveStudent',
        error,
        stackTrace,
      );

      return false;
    } finally {
      _savingStudents.remove(studentId);
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> saveAll({String? title, DateTime? date}) async {
    if (readOnly || _isSavingAll) {
      return false;
    }

    _isSavingAll = true;
    _actionError = null;
    if (!_disposed) notifyListeners();

    try {
      if (local != null) {
        await offline!.save(session.id, _records, title: title, date: date);
        return true;
      }
      await _service.saveTeacherSessionRecords(
        sessionId: session.id,
        records: _records,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = AppError.from(error).message;
      _logError(
        'TeacherSessionController.saveAll',
        error,
        stackTrace,
      );

      return false;
    } finally {
      _isSavingAll = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

void _logError(
  String operation,
  Object error,
  StackTrace stackTrace,
) {
  debugPrint('$operation: ${error.runtimeType}');
  debugPrintStack(stackTrace: stackTrace);
}
