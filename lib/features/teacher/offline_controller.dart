import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/errors/app_error.dart';
import '../../models/offline_session.dart';
import '../../models/teacher_models.dart';
import '../../services/offline_session_service.dart';

class OfflineController extends ChangeNotifier with WidgetsBindingObserver {
  OfflineController(this.store, this.remote);
  final SessionStore store;
  final SessionRemote remote;
  Timer? _timer;
  bool _disposed = false;
  bool _running = false;
  bool _again = false;
  bool ready = false;
  bool refreshed = false;
  bool? online;
  String? warning;
  String? sending;
  int confirmed = 0;
  final _busy = <String>{};
  final _errors = <String, String>{};
  final _pending = <String, PendingSession>{};
  List<CircleRoster> _rosters = [];
  Iterable<PendingSession> get pending => _pending.values;
  List<TeacherCircle> get circles => _rosters.map((r) => r.circle).toList();
  bool busy(String id) => _busy.contains(id) || sending == id;
  bool get _active => !_disposed && remote.authorized;
  String? failure(String id) => _errors[id];

  CircleRoster? roster(TeacherCircle circle) => _rosters
      .where((r) => r.circle.id == circle.id && r.circle.termId == circle.termId)
      .firstOrNull;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          !_running) {
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  bool _network(Object e) =>
      {AppError.network, AppError.timeout}.contains(AppError.from(e));

  Future<void> refresh() async {
    if (!_active) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      if (!ready) {
        final items = await store.pending();
        _rosters = await store.rosters();
        if (!_active) return;
        _pending.addEntries(items.map((d) => MapEntry(d.id, d)));
        ready = true;
        _emit();
      }
      warning = null;
      try {
        final rows = await remote.fetch();
        if (!_active) return;
        online = true;
        await store.replace(rows);
        _rosters = rows;
        refreshed = true;
      } catch (e) {
        if (!_active) return;
        if (AppError.from(e) == AppError.permission) {
          _rosters = [];
          refreshed = true;
          await store.replace([]);
        }
        online = !_network(e);
        warning = online!
            ? 'تعذّر تحديث قوائم الحلقات والطلاب. تحقق من الصلاحيات وأعد المحاولة.'
            : 'تُعرض آخر قوائم محفوظة على الجهاز.';
        if (!online!) return;
      }
      _emit();
      for (final item in pending.toList()) {
        if (!_active) return;
        if (busy(item.id) || _pending[item.id] != item) continue;
        sending = item.id;
        _emit();
        try {
          if (!await store.isCurrent(item)) throw AppError.duplicate;
          if (!_active) return;
          await remote.upload(item);
          await store.change(item, null);
          _pending.remove(item.id);
          _errors.remove(item.id);
          confirmed++;
        } catch (e) {
          final error = AppError.from(e);
          _errors[item.id] = switch (error) {
            AppError.permission =>
              'تغيّرت الصلاحيات أو الدورة أو تسجيل الطلاب. راجع المشرف.',
            AppError.duplicate =>
              'تعارض مع نسخة أخرى للجلسة. لم تُستبدل أي بيانات.',
            _ => 'تعذّرت المزامنة. بقيت الجلسة محفوظة على الجهاز.',
          };
          if (_network(e)) {
            online = false;
            break;
          }
        } finally {
          sending = null;
          _emit();
        }
      }
    } catch (e) {
      warning = 'تعذّرت قراءة البيانات المحلية. تحقق من مساحة التخزين.';
    } finally {
      _running = false;
      _emit();
      if (_again && _active) {
        _again = false;
        unawaited(refresh());
      }
    }
  }

  Future<PendingSession> create(TeacherCircle circle, DateTime date,
      String title) async {
    final current = roster(circle);
    if (!_active || current == null || !current.circle.canCreateSession) {
      throw AppError.permission;
    }
    final item = PendingSession.create(current, date, title);
    await store.change(null, item);
    _pending[item.id] = item;
    _emit();
    return item;
  }

  bool begin(PendingSession item) {
    if (!_active || busy(item.id) || _pending[item.id] != item) return false;
    _busy.add(item.id);
    _emit();
    return true;
  }

  Future<void> save(String id, List<StudentSessionRecord> records,
      {String? title, DateTime? date}) async {
    if (!_active || !_busy.contains(id)) throw AppError.permission;
    final old = _pending[id]!;
    final updated = old.edit(records, title: title, date: date);
    await store.change(old, updated);
    _pending[id] = updated;
    _errors.remove(id);
    _emit();
  }

  void end(String id) {
    _busy.remove(id);
    _emit();
    if (online != false) unawaited(refresh());
  }

  Future<void> delete(PendingSession item) async {
    if (!begin(item)) throw AppError.duplicate;
    try {
      await store.change(item, null);
      _pending.remove(item.id);
      _errors.remove(item.id);
    } finally {
      _busy.remove(item.id);
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
