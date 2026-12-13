import 'package:flutter/foundation.dart';
import '../../core/errors/app_error.dart';

import '../../models/student_performance.dart';
import '../../services/supervisor_students_service.dart';
import 'mosque_admin/mosque_admin_models.dart';

enum RankingSort {
  points('مجموع النقاط'),
  attendance('نسبة الحضور'),
  name('اسم الطالب');

  const RankingSort(this.label);
  final String label;
}

class SupervisorStudentsController extends ChangeNotifier {
  SupervisorStudentsController(this.mosqueId, this.service);

  final String mosqueId;
  final SupervisorStudentsService service;
  List<MosqueTerm> terms = [];
  MosqueTerm? term;
  Map<String, String> circles = {};
  String? circleId;
  bool byCircle = false;
  bool loading = false;
  String? errorMessage;
  bool get failed => errorMessage != null;
  RankingReport? report;
  RankingSort sort = RankingSort.points;
  String _query = '';
  int _request = 0;

  Future<void> refresh() => _load(reloadTerms: true);

  Future<void> selectTerm(MosqueTerm value) {
    term = value;
    circleId = null;
    circles = {};
    return _load();
  }

  Future<void> selectMode(bool value) {
    byCircle = value;
    return _load();
  }

  Future<void> selectCircle(String value) {
    circleId = value;
    return _load();
  }

  void search(String value) {
    _query = _normalize(value);
    notifyListeners();
  }

  void selectSort(RankingSort value) {
    sort = value;
    notifyListeners();
  }

  List<StudentRanking> get visibleRows {
    final rows = (report?.rows ?? const <StudentRanking>[])
        .where(
          (row) =>
              _normalize(row.name).contains(_query) ||
              _normalize(row.username).contains(_query),
        )
        .toList();
    rows.sort((a, b) {
      final order = switch (sort) {
        RankingSort.points => a.rank.compareTo(b.rank),
        RankingSort.attendance =>
          (b.attendance.fraction ?? -1).compareTo(a.attendance.fraction ?? -1),
        RankingSort.name => _normalize(a.name).compareTo(_normalize(b.name)),
      };
      if (order != 0) return order;
      final nameOrder = a.name.compareTo(b.name);
      return nameOrder == 0 ? a.id.compareTo(b.id) : nameOrder;
    });
    return rows;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[\u0640\u064b-\u065f\u0670]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _load({bool reloadTerms = false}) async {
    final request = ++_request;
    final previousTerm = term?.id;
    loading = true;
    errorMessage = null;
    if (!reloadTerms) report = null;
    notifyListeners();
    try {
      if (reloadTerms) {
        final loadedTerms = await service.terms(mosqueId);
        if (request != _request) return;
        terms = loadedTerms;
        term = terms.where((item) => item.id == previousTerm).firstOrNull ??
            terms.where((item) => item.isActive).firstOrNull ??
            terms.firstOrNull;
        if (previousTerm != term?.id) {
          circleId = null;
          circles = {};
          report = null;
        }
      }
      final termId = term?.id;
      if (termId == null) return;
      var selectedCircle = byCircle ? circleId : null;
      var data = await service.ranking(
          mosqueId, termId, reloadTerms ? null : selectedCircle);
      if (request != _request) return;
      if (byCircle && (reloadTerms || selectedCircle == null)) {
        if (!data.circles.containsKey(selectedCircle)) {
          selectedCircle = data.circles.keys.firstOrNull;
        }
        if (selectedCircle != null) {
          data = await service.ranking(mosqueId, termId, selectedCircle);
          if (request != _request) return;
        }
      }
      circles = data.circles;
      if (byCircle) circleId = selectedCircle;
      report = data;
    } catch (error) {
      if (request == _request) errorMessage = AppError.from(error).message;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _request++;
    super.dispose();
  }
}

class StudentPerformanceController extends ChangeNotifier {
  StudentPerformanceController(this.loadPage);

  static const pageSize = 20;
  final Future<StudentPerformance> Function(int offset) loadPage;
  StudentPerformance? summary;
  List<PerformanceSession> sessions = [];
  bool hasMore = false;
  bool loading = false;
  String? errorMessage;
  bool get failed => errorMessage != null;
  bool _disposed = false;
  bool _append = false;

  Future<void> retry() => load(append: _append);

  Future<void> load({bool append = false}) async {
    if (loading) return;
    _append = append;
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final data = await loadPage(append ? sessions.length : 0);
      if (_disposed) return;
      if (!append) summary = data;
      hasMore = data.history.length > pageSize;
      sessions = [
        ...(append ? sessions : <PerformanceSession>[]),
        ...data.history.take(pageSize)
      ];
    } catch (error) {
      if (!_disposed) errorMessage = AppError.from(error).message;
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
