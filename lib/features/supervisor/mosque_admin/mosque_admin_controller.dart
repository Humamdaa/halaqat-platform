import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../services/supabase_service.dart';
import 'mosque_admin_models.dart';

class MosqueAdminController extends ChangeNotifier {
  MosqueAdminController({
    required this.mosqueId,
  });

  final String mosqueId;

  final SupabaseService _service = SupabaseService.instance;

  // ============================================================
  // STATE
  // ============================================================

  List<MosqueTerm> _terms = [];

  final Map<String, List<MosqueCircle>> _circlesByTerm = {};

  final Map<String, CircleMembers> _membersByCircle = {};

  final Set<String> _loadingTerms = {};

  final Set<String> _loadingCircles = {};

  final Map<String, String> _termErrors = {};

  final Map<String, String> _circleErrors = {};

  final Set<String> _updatingTermStatus = {};

  bool _loadingTermsList = false;

  String? _screenError;

  String? _actionError;

  // ============================================================
  // GETTERS
  // ============================================================

  List<MosqueTerm> get terms {
    return List.unmodifiable(_terms);
  }

  bool get loadingTermsList {
    return _loadingTermsList;
  }

  String? get screenError {
    return _screenError;
  }

  String? get actionError {
    return _actionError;
  }

  List<MosqueCircle> circlesForTerm(
    String termId,
  ) {
    return List.unmodifiable(
      _circlesByTerm[termId] ?? const [],
    );
  }

  CircleMembers? membersForCircle(
    String circleId,
  ) {
    return _membersByCircle[circleId];
  }

  bool isTermLoading(
    String termId,
  ) {
    return _loadingTerms.contains(termId);
  }

  bool isCircleLoading(
    String circleId,
  ) {
    return _loadingCircles.contains(circleId);
  }

  String? errorForTerm(
    String termId,
  ) {
    return _termErrors[termId];
  }

  String? errorForCircle(
    String circleId,
  ) {
    return _circleErrors[circleId];
  }

  bool isUpdatingTermStatus(
    String termId,
  ) {
    return _updatingTermStatus.contains(
      termId,
    );
  }

  // ============================================================
  // TERMS
  // ============================================================

  Future<void> loadTerms() async {
    if (_loadingTermsList) {
      return;
    }

    _loadingTermsList = true;
    _screenError = null;

    notifyListeners();

    try {
      _terms = await _service.termsForMosque(
        mosqueId,
      );
    } catch (error, stackTrace) {
      _screenError = _userMessage(
        error,
      );

      _logError(
        'loadTerms',
        error,
        stackTrace,
      );
    } finally {
      _loadingTermsList = false;

      notifyListeners();
    }
  }
  // ============================================================
  // CIRCLES
  // ============================================================

  Future<void> loadCircles(
    String termId,
  ) async {
    if (_circlesByTerm.containsKey(termId)) {
      return;
    }

    if (_loadingTerms.contains(termId)) {
      return;
    }

    _loadingTerms.add(termId);
    _termErrors.remove(termId);

    notifyListeners();

    try {
      final rows = await _service.circlesByTerm(
        termId,
      );

      _circlesByTerm[termId] = rows
          .map<MosqueCircle>(
            (row) => MosqueCircle(
              id: row['id'].toString(),
              termId: row['term_id']?.toString() ?? termId,
              name: row['name']?.toString() ?? '',
              isActive: row['is_active'] == true,
              logoUrl: row['logo_url']?.toString(),
            ),
          )
          .toList();
    } catch (error, stackTrace) {
      _termErrors[termId] = _userMessage(error);

      _logError(
        'loadCircles',
        error,
        stackTrace,
      );
    } finally {
      _loadingTerms.remove(termId);

      notifyListeners();
    }
  }

  // ============================================================
  // CIRCLE MEMBERS
  // ============================================================

  Future<void> loadMembers({
    required String termId,
    required String circleId,
  }) async {
    if (_membersByCircle.containsKey(circleId)) {
      return;
    }

    if (_loadingCircles.contains(circleId)) {
      return;
    }

    _loadingCircles.add(circleId);
    _circleErrors.remove(circleId);

    notifyListeners();

    try {
      final results = await Future.wait<List<Map<String, dynamic>>>(
        [
          _service.circleTeachers(
            circleId,
          ),
          _service.studentsForCircle(
            circleId,
            termId,
          ),
        ],
      );

      final teachers = results[0]
          .map<MosqueMember>(
            _memberFromMap,
          )
          .toList();

      final students = results[1]
          .map<MosqueMember>(
            _memberFromMap,
          )
          .toList();

      _membersByCircle[circleId] = CircleMembers(
        teachers: teachers,
        students: students,
      );
    } catch (error, stackTrace) {
      _circleErrors[circleId] = _userMessage(error);

      _logError(
        'loadMembers',
        error,
        stackTrace,
      );
    } finally {
      _loadingCircles.remove(circleId);

      notifyListeners();
    }
  }

  // ============================================================
  // CREATE TERM
  // ============================================================

  Future<bool> createTerm(
    String name,
  ) async {
    _actionError = null;

    final cleanName = name.trim();

    if (cleanName.isEmpty) {
      _actionError = 'أدخل اسم الدورة.';

      return false;
    }

    try {
      await _service.createTerm(
        mosqueId,
        cleanName,
      );

      await refresh();

      return true;
    } catch (error, stackTrace) {
      _actionError = _userMessage(error);

      _logError(
        'createTerm',
        error,
        stackTrace,
      );

      notifyListeners();

      return false;
    }
  }

  // ============================================================
  // CREATE CIRCLE
  // ============================================================

  Future<bool> createCircle({
    required String termId,
    required String name,
  }) async {
    _actionError = null;

    final cleanName = name.trim();

    if (cleanName.isEmpty) {
      _actionError = 'أدخل اسم الحلقة.';

      return false;
    }

    try {
      await _service.createCircle(
        mosqueId,
        cleanName,
        termId: termId,
      );

      await refreshTerm(
        termId,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = _userMessage(error);

      _logError(
        'createCircle',
        error,
        stackTrace,
      );

      notifyListeners();

      return false;
    }
  }

  // ============================================================
  // RENAME CIRCLE
  // ============================================================

  Future<bool> renameCircle({
    required String termId,
    required String circleId,
    required String name,
  }) async {
    _actionError = null;

    final cleanName = name.trim();

    if (cleanName.isEmpty) {
      _actionError = 'اسم الحلقة لا يمكن أن يكون فارغاً.';

      return false;
    }

    try {
      await _service.renameCircle(
        circleId,
        cleanName,
      );

      await refreshTerm(
        termId,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = _userMessage(error);

      _logError(
        'renameCircle',
        error,
        stackTrace,
      );

      notifyListeners();

      return false;
    }
  }

  // ============================================================
  // CIRCLE LOGO
  // ============================================================

  Future<bool> uploadCircleLogo({
    required String termId,
    required String circleId,
    required File file,
  }) async {
    _actionError = null;

    try {
      await _service.uploadCircleLogo(
        mosqueId,
        circleId,
        file,
      );

      await refreshTerm(
        termId,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = _userMessage(error);

      _logError(
        'uploadCircleLogo',
        error,
        stackTrace,
      );

      notifyListeners();

      return false;
    }
  }

  // ============================================================
  // REFRESH
  // ============================================================

  Future<void> refresh() async {
    _circlesByTerm.clear();
    _membersByCircle.clear();

    _termErrors.clear();
    _circleErrors.clear();

    _loadingTerms.clear();
    _loadingCircles.clear();
    _updatingTermStatus.clear();
    
    await loadTerms();
  }

  Future<void> refreshTerm(
    String termId,
  ) async {
    _circlesByTerm.remove(termId);

    _termErrors.remove(termId);

    await loadCircles(termId);
  }

  // active unactive term
  Future<bool> setTermActive({
    required String termId,
    required bool isActive,
  }) async {
    if (_updatingTermStatus.contains(termId)) {
      return false;
    }

    _updatingTermStatus.add(termId);
    _actionError = null;

    notifyListeners();

    try {
      await _service.setTermActive(
        mosqueId: mosqueId,
        termId: termId,
        isActive: isActive,
      );

      // نعيد تحميل الـTerms لأن تغيير واحدة إلى true
      // قد يجعل دورة أخرى false.
      _terms = await _service.termsForMosque(
        mosqueId,
      );

      return true;
    } catch (error, stackTrace) {
      _actionError = _userMessage(
        error,
      );

      _logError(
        'setTermActive',
        error,
        stackTrace,
      );

      return false;
    } finally {
      _updatingTermStatus.remove(termId);

      notifyListeners();
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  MosqueMember _memberFromMap(
    Map<String, dynamic> row,
  ) {
    return MosqueMember(
      id: row['id']?.toString() ?? '',
      fullName: row['full_name']?.toString() ?? '',
      username: row['username']?.toString() ?? '',
    );
  }

  DateTime? _parseDate(
    dynamic value,
  ) {
    if (value == null) {
      return null;
    }

    return DateTime.tryParse(
      value.toString(),
    );
  }

  String _userMessage(
    Object error,
  ) {
    final raw = error.toString().toLowerCase();

    if (raw.contains('socketexception') ||
        raw.contains('failed host lookup') ||
        raw.contains('network') ||
        raw.contains('clientexception')) {
      return 'تعذر الاتصال بالخادم. تحقق من اتصال الإنترنت ثم حاول مرة أخرى.';
    }

    if (raw.contains('23505') || raw.contains('duplicate')) {
      return 'هذه البيانات موجودة مسبقاً.';
    }

    if (raw.contains('42501') ||
        raw.contains('permission') ||
        raw.contains('not authorized')) {
      return 'ليس لديك صلاحية لتنفيذ هذه العملية.';
    }

    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }

  void _logError(
    String operation,
    Object error,
    StackTrace stackTrace,
  ) {
    debugPrint(
      'MosqueAdminController.$operation: $error',
    );

    debugPrintStack(
      stackTrace: stackTrace,
    );
  }
}
