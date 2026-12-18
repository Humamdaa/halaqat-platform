import 'dart:convert';

import 'package:sembast/sembast.dart';

import '../core/errors/app_error.dart';
import '../models/domain.dart';
import '../models/offline_session.dart';
import 'session_db_io.dart' if (dart.library.js_interop) 'session_db_web.dart';
import 'supabase_service.dart';

class SessionStore {
  SessionStore(this.owner, {Database? database})
      : db = database == null ? _shared : Future.value(database);

  static final _shared = openSessionDb();
  final Future<Database> db;
  final Membership owner;
  String get _scope => '${owner.profileId}/${owner.mosqueId}/${owner.id}';
  StoreRef<String, String> get _queue => StoreRef('pending/$_scope');
  static final _refs = StoreRef<String, String>('rosters');

  // Only a retained Supabase session can select its last known roster.
  static Future<Membership?> restore(String uid) async {
    final scope = await _refs.record(uid).get(await _shared);
    if (scope == null || !scope.startsWith('$uid/')) return null;
    final parts = scope.split('/');
    return Membership(
      id: parts[2],
      mosqueId: parts[1],
      mosqueName: '',
      profileId: uid,
      role: AppRole.teacher,
    );
  }

  static Future<void> forget(String uid) async {
    await _refs.record(uid).delete(await _shared);
  }

  Future<List<CircleRoster>> rosters() async {
    final raw = await _refs.record(_scope).get(await db);
    return raw == null ? [] : decodeRosters(jsonDecode(raw));
  }

  Future<void> replace(List<CircleRoster> rows) async {
    final encoded = jsonEncode(rows);
    await (await db).transaction((txn) async {
      final roster = _refs.record(_scope);
      final active = _refs.record(owner.profileId);
      if (await roster.get(txn) != encoded) await roster.put(txn, encoded);
      if (await active.get(txn) != _scope) await active.put(txn, _scope);
    });
  }

  Future<List<PendingSession>> pending() async => [
        for (final item in await _queue.find(await db))
          PendingSession.fromJson(jsonDecode(item.value)),
      ];

  Future<bool> isCurrent(PendingSession item) async {
    final raw = await _queue.record(item.id).get(await db);
    return raw != null && jsonDecode(raw)['revision'] == item.revision;
  }

  // Compare revisions inside the transaction, including when acknowledging
  // a request from an older screen or another browser tab.
  Future<void> change(PendingSession? before, PendingSession? after) async {
    final ref = _queue.record((before ?? after!).id);
    await (await db).transaction((txn) async {
      final raw = await ref.get(txn);
      if ((raw == null ? null : jsonDecode(raw)['revision']) != before?.revision) {
        throw AppError.duplicate;
      }
      if (after == null) {
        await ref.delete(txn);
      } else {
        await ref.put(txn, jsonEncode(after));
      }
    });
  }
}

List<CircleRoster> decodeRosters(List<dynamic> rows) =>
    rows.cast<SessionJson>().map(CircleRoster.fromJson).toList();

class SessionRemote {
  SessionRemote(this.owner);
  final Membership owner;
  SupabaseService get _service => SupabaseService.instance;
  bool get authorized => _service.userId == owner.profileId;

  SessionJson get _params => {
        'p_owner': owner.profileId,
        'p_membership': owner.id,
        'p_mosque': owner.mosqueId,
      };

  Future<List<CircleRoster>> fetch() async {
    if (!authorized) throw AppError.permission;
    final rows = await _service.client
        .rpc('teacher_offline_rosters', params: _params)
        .timeout(const Duration(seconds: 12));
    return decodeRosters(rows);
  }

  Future<void> upload(PendingSession item) async {
    if (!authorized) throw AppError.permission;
    final result = await _service.client.rpc('sync_teacher_session', params: {
      ..._params,
      'p_session': item.payload(),
    }).timeout(const Duration(seconds: 20));
    if (result != item.id) throw AppError.unexpected;
  }
}
