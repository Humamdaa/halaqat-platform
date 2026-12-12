import 'dart:io';
import 'package:halaqat_real_app/models/teacher_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_config.dart';
import '../models/domain.dart';
import '../features/supervisor/mosque_admin/mosque_admin_models.dart';

class SupabaseService {
  SupabaseService._();
  static final instance = SupabaseService._();

  SupabaseClient get client => Supabase.instance.client;
  String? get userId => client.auth.currentUser?.id;

  Future<void> signIn(String email, String password) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() => client.auth.signOut();

  Future<void> registerFromToken({
    required String token,
    required String role,
    required String username,
    required String password,
    required String fullName,
    required Map<String, dynamic> applicationData,
  }) async {
    final resolved =
        await client.rpc('resolve_join_link', params: {'p_token': token});
    final links = List<Map<String, dynamic>>.from(resolved as List);
    if (links.isEmpty) throw Exception('رابط الدعوة غير صالح أو متوقف.');
    final link = links.first;
    if (link['role'] != role)
      throw Exception('نوع التسجيل لا يطابق رابط الدعوة.');

    final result = await client.auth.signUp(
      email: AppConfig.internalEmail(username),
      password: password,
      data: {'username': username.trim(), 'full_name': fullName.trim()},
    );
    final uid = result.user?.id;
    if (uid == null) throw Exception('تعذر إنشاء الحساب.');

    await client.from('join_requests').insert({
      'mosque_id': link['mosque_id'],
      'profile_id': uid,
      'join_link_id': link['join_link_id'],
      'requested_role': role,
      'status': 'pending',
      'application_data': applicationData,
    });
  }

  Future<Membership?> currentMembership() async {
    final uid = userId;
    if (uid == null) return null;
    final rows = await client
        .from('mosque_memberships')
        .select('id,mosque_id,profile_id,role,mosques(name)')
        .eq('profile_id', uid)
        .eq('status', 'active')
        .limit(1);
    if (rows.isEmpty) return null;
    return Membership.fromMap(rows.first);
  }

  Future<bool> hasPendingRequest() async {
    final uid = userId;
    if (uid == null) return false;
    final rows = await client
        .from('join_requests')
        .select('id')
        .eq('profile_id', uid)
        .eq('status', 'pending')
        .limit(1);
    return rows.isNotEmpty;
  }

  Future<Map<String, dynamic>?> currentProfile() async {
    final uid = userId;
    if (uid == null) return null;
    return await client.from('profiles').select().eq('id', uid).maybeSingle();
  }

  Future<void> updateProfile(Map<String, dynamic> data) async {
    if (userId == null) return;
    await client.from('profiles').update(data).eq('id', userId!);
  }

  Future<void> renameCircle(String circleId, String name) async {
    await client
        .from('circles')
        .update({'name': name.trim()}).eq('id', circleId);
  }

  Future<String> uploadCircleLogo(
      String mosqueId, String circleId, File file) async {
    final path =
        '$mosqueId/$circleId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await client.storage.from('circle-logos').upload(
          path,
          file,
          fileOptions: const FileOptions(upsert: true),
        );
    final url = client.storage.from('circle-logos').getPublicUrl(path);
    await client.from('circles').update({'logo_url': url}).eq('id', circleId);
    return url;
  }

  Future<Map<String, dynamic>?> mosqueSettings(String mosqueId) async {
    return await client
        .from('mosque_settings')
        .select()
        .eq('mosque_id', mosqueId)
        .maybeSingle();
  }

  Future<void> saveSettings(
      String mosqueId, Map<String, dynamic> values) async {
    await client.from('mosque_settings').upsert({
      'mosque_id': mosqueId,
      ...values,
      'updated_by': userId,
    }, onConflict: 'mosque_id');
  }

  Future<String> createJoinLink(String mosqueId, String role) async {
    final result = await client.rpc(
      'create_join_link',
      params: {
        'p_mosque_id': mosqueId,
        'p_role': role,
      },
    );

    final rows = List<Map<String, dynamic>>.from(result as List);

    if (rows.isEmpty) {
      throw Exception('تعذر إنشاء رابط الانضمام.');
    }

    final token = rows.first['token']?.toString();

    if (token == null || token.isEmpty) {
      throw Exception('تعذر الحصول على رمز رابط الانضمام.');
    }

    return token;
  }

  Future<List<JoinRequestItem>> pendingRequests(String mosqueId) async {
    final rows = await client
        .from('join_requests')
        .select(
          'id,requested_role,application_data,'
          'profiles!join_requests_profile_id_fkey(full_name,username)',
        )
        .eq('mosque_id', mosqueId)
        .eq('status', 'pending')
        .order('created_at');

    print('================ RAW JOIN REQUESTS ================');
    print("id modque : $mosqueId");
    print(rows);

    for (final row in rows) {
      print('ROW: $row');
      print('PROFILE: ${row['profiles']}');
    }

    final result =
        rows.map<JoinRequestItem>((e) => JoinRequestItem.fromMap(e)).toList();

    print('================ MAPPED JOIN REQUESTS ================');

    for (final req in result) {
      print(
        'id=${req.id} | '
        'fullName="${req.fullName}" | '
        'username="${req.username}" | '
        'role="${req.role}" | '
        'applicationData=${req.applicationData}',
      );
    }

    return result;
  }

  Future<void> rejectRequest(String requestId) async {
    await client.from('join_requests').update({
      'status': 'rejected',
      'reviewed_by': userId,
      'reviewed_at': DateTime.now().toIso8601String(),
    }).eq('id', requestId);
  }

  Future<void> approveRequest({
    required String requestId,
    required String circleId,
    String? termId,
  }) async {
    await client.rpc('approve_join_request', params: {
      'p_request_id': requestId,
      'p_circle_id': circleId,
      'p_term_id': termId,
    });
  }

  Future<List<Map<String, dynamic>>> activeTerms(String mosqueId) async {
    final rows = await client
        .from('terms')
        .select('id,name,start_date,end_date')
        .eq('mosque_id', mosqueId)
        .eq('is_active', true)
        .order('start_date', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<String> createTerm(String mosqueId, String name) async {
    await client
        .from('terms')
        .update({'is_active': false}).eq('mosque_id', mosqueId);
    final row = await client
        .from('terms')
        .insert({
          'mosque_id': mosqueId,
          'name': name,
          'start_date': DateTime.now().toIso8601String().substring(0, 10),
          'is_active': true,
          'created_by': userId,
        })
        .select('id')
        .single();
    return row['id'].toString();
  }

  Future<List<Map<String, dynamic>>> ranking(String mosqueId) async {
    final rows = await client
        .rpc('mosque_student_ranking', params: {'p_mosque_id': mosqueId});
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<String> activeMembershipId() async {
    final row = await client
        .from('mosque_memberships')
        .select('id')
        .eq('profile_id', userId!)
        .eq('status', 'active')
        .single();
    return row['id'].toString();
  }

  Future<List<Map<String, dynamic>>> teacherCircles() async {
    final mid = await activeMembershipId();
    final t = await client
        .from('teachers')
        .select('id')
        .eq('membership_id', mid)
        .maybeSingle();
    if (t == null) return [];
    final rows = await client
        .from('circle_teachers')
        .select('circles(id,name,logo_url)')
        .eq('teacher_id', t['id']);
    return rows
        .map<Map<String, dynamic>>(
            (e) => Map<String, dynamic>.from(e['circles']))
        .toList();
  }

  Future<List<Map<String, dynamic>>> sessionsForCircle(String circleId) async {
    final rows = await client
        .from('sessions')
        .select('id,session_date,title,notes,term_id')
        .eq('circle_id', circleId)
        .order('session_date', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> createSession(
      String circleId, String termId) async {
    final row = await client
        .from('sessions')
        .insert({
          'circle_id': circleId,
          'term_id': termId,
          'session_date': DateTime.now().toIso8601String().substring(0, 10),
          'created_by': userId,
        })
        .select()
        .single();
    return Map<String, dynamic>.from(row);
  }

  Future<void> updateSessionDate(String id, DateTime date) async {
    await client.from('sessions').update({
      'session_date': date.toIso8601String().substring(0, 10),
    }).eq('id', id);
  }

  Future<void> deleteSession(String id) async {
    await client.from('sessions').delete().eq('id', id);
  }

  Future<Map<String, dynamic>?> previousRecord(
      String studentId, String circleId, DateTime beforeDate) async {
    final ss = await client
        .from('sessions')
        .select('id,session_date')
        .eq('circle_id', circleId)
        .lt('session_date', beforeDate.toIso8601String().substring(0, 10))
        .order('session_date', ascending: false)
        .limit(1);
    if (ss.isEmpty) return null;
    return await client
        .from('student_session_records')
        .select()
        .eq('session_id', ss.first['id'])
        .eq('student_id', studentId)
        .maybeSingle();
  }

  Future<Map<String, dynamic>?> sessionRecord(
      String sessionId, String studentId) async {
    return await client
        .from('student_session_records')
        .select()
        .eq('session_id', sessionId)
        .eq('student_id', studentId)
        .maybeSingle();
  }

  Future<void> upsertRecord(Map<String, dynamic> data) async {
    await client
        .from('student_session_records')
        .upsert(data, onConflict: 'session_id,student_id');
  }

  Future<Map<String, dynamic>?> teacherMe() async {
    final mid = await activeMembershipId();
    return await client
        .from('teachers')
        .select()
        .eq('membership_id', mid)
        .maybeSingle();
  }

  Future<void> updateTeacherMe(Map<String, dynamic> data) async {
    final mid = await activeMembershipId();
    await client.from('teachers').update(data).eq('membership_id', mid);
  }

  Future<void> updateStudentMe(Map<String, dynamic> data) async {
    final mid = await activeMembershipId();
    await client.from('students').update(data).eq('membership_id', mid);
  }

  Future<void> updateSupervisorWhatsapp(String whatsapp) async {
    final mid = await activeMembershipId();
    await client
        .from('mosque_memberships')
        .update({'contact_whatsapp': whatsapp}).eq('id', mid);
  }

  Future<Map<String, dynamic>?> activeMembershipRaw() async {
    final uid = userId;
    if (uid == null) return null;
    return await client
        .from('mosque_memberships')
        .select()
        .eq('profile_id', uid)
        .eq('status', 'active')
        .maybeSingle();
  }

  Future<int?> myStudentRank(String mosqueId) async {
    final value =
        await client.rpc('my_student_rank', params: {'p_mosque_id': mosqueId});
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  Future<Map<String, dynamic>?> studentMe() async {
    final mid = await activeMembershipId();
    return await client
        .from('students')
        .select()
        .eq('membership_id', mid)
        .maybeSingle();
  }

  Future<List<Map<String, dynamic>>> studentHistory(String studentId) async {
    final rows = await client
        .from('student_session_records')
        .select('*,sessions(session_date,circle_id)')
        .eq('student_id', studentId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  // ============================================================
// MOSQUE MANAGEMENT
// Mosque -> Terms -> Circles -> Teachers / Students
// ============================================================

  Future<Map<String, dynamic>?> mosqueInfo(String mosqueId) async {
    return await client
        .from('mosques')
        .select('id,name,area,address')
        .eq('id', mosqueId)
        .maybeSingle();
  }

  /// الدورة الحالية للمسجد.
  Future<Map<String, dynamic>?> activeTerm(
    String mosqueId,
  ) async {
    final rows = await client
        .from('terms')
        .select(
          'id,mosque_id,name,term_type,start_date,end_date,is_active',
        )
        .eq('mosque_id', mosqueId)
        .eq('is_active', true)
        .order('start_date', ascending: false)
        .limit(1);

    if (rows.isEmpty) {
      return null;
    }

    return Map<String, dynamic>.from(rows.first);
  }

  /// حلقات دورة معينة.
  ///
  /// لا نحذف الحلقات غير الفعالة من النتائج حتى يستطيع
  /// المشرف مشاهدة حلقات الدورات السابقة أيضاً.
  Future<List<Map<String, dynamic>>> circlesByTerm(
    String termId,
  ) async {
    final rows = await client
        .from('circles')
        .select(
          'id,mosque_id,term_id,name,logo_url,is_active,created_at',
        )
        .eq('term_id', termId)
        .order('name');

    return List<Map<String, dynamic>>.from(rows);
  }

  /// سيأخذ فقط حلقات الدورة الحالية.
  /// هذا مهم خصوصاً في صفحة قبول طلبات الانضمام.
  Future<List<Map<String, dynamic>>> circles(
    String mosqueId,
  ) async {
    final term = await activeTerm(mosqueId);

    if (term == null) {
      return [];
    }

    final rows = await circlesByTerm(
      term['id'].toString(),
    );

    return rows.where((circle) => circle['is_active'] == true).toList();
  }

  /// إنشاء حلقة.

  Future<String> createCircle(
    String mosqueId,
    String name, {
    String? termId,
  }) async {
    String? resolvedTermId = termId;

    if (resolvedTermId == null) {
      final term = await activeTerm(mosqueId);

      if (term == null) {
        throw Exception(
          'لا توجد دورة حالية. أنشئ أو فعّل دورة أولاً.',
        );
      }

      resolvedTermId = term['id'].toString();
    }

    final row = await client
        .from('circles')
        .insert({
          'mosque_id': mosqueId,
          'term_id': resolvedTermId,
          'name': name.trim(),
          'created_by': userId,
        })
        .select('id')
        .single();

    return row['id'].toString();
  }

  /// الأساتذة المسندون إلى حلقة معينة.
  Future<List<Map<String, dynamic>>> circleTeachers(
    String circleId,
  ) async {
    final rows = await client.from('circle_teachers').select(
      '''
        teacher_id,
        teachers!inner(
          id,
          membership_id,
          mosque_memberships!inner(
            profile_id,
            profiles!inner(
              full_name,
              username
            )
          )
        )
        ''',
    ).eq('circle_id', circleId);

    final output = <Map<String, dynamic>>[];

    for (final row in rows) {
      final teacher = Map<String, dynamic>.from(
        row['teachers'],
      );

      final membership = Map<String, dynamic>.from(
        teacher['mosque_memberships'],
      );

      final profile = Map<String, dynamic>.from(
        membership['profiles'],
      );

      output.add({
        'teacher_id': teacher['id'],
        'full_name': profile['full_name'] ?? '',
        'username': profile['username'] ?? '',
      });
    }

    output.sort(
      (a, b) => a['full_name'].toString().compareTo(b['full_name'].toString()),
    );

    return output;
  }

  /// طلاب حلقة معينة في دورة معينة.
  Future<List<Map<String, dynamic>>> studentsForCircle(
    String circleId,
    String termId,
  ) async {
    final rows = await client
        .from('student_enrollments')
        .select(
          '''
        id,
        student_id,
        joined_at,
        left_at,
        students!inner(
          id,
          membership_id,
          mosque_memberships!inner(
            profile_id,
            profiles!inner(
              full_name,
              username
            )
          )
        )
        ''',
        )
        .eq('circle_id', circleId)
        .eq('term_id', termId)
        .isFilter('left_at', null);

    final output = <Map<String, dynamic>>[];

    for (final row in rows) {
      final student = Map<String, dynamic>.from(
        row['students'],
      );

      final membership = Map<String, dynamic>.from(
        student['mosque_memberships'],
      );

      final profile = Map<String, dynamic>.from(
        membership['profiles'],
      );

      output.add({
        'enrollment_id': row['id'],
        'student_id': student['id'],
        'full_name': profile['full_name'] ?? '',
        'username': profile['username'] ?? '',
        'joined_at': row['joined_at'],
      });
    }

    output.sort(
      (a, b) => a['full_name'].toString().compareTo(b['full_name'].toString()),
    );

    return output;
  }

  Future<List<Map<String, dynamic>>> terms(
    String mosqueId,
  ) async {
    final rows = await client
        .from('terms')
        .select(
          'id,name,term_type,start_date,end_date,is_active',
        )
        .eq('mosque_id', mosqueId)
        .order('is_active', ascending: false)
        .order('start_date', ascending: false);

    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> teachersByCircle(
    String circleId,
  ) async {
    final rows = await client.from('circle_teachers').select(
      '''
        teacher:teachers!circle_teachers_teacher_id_fkey(
          id,
          membership:mosque_memberships!teachers_membership_id_fkey(
            profile:profiles!mosque_memberships_profile_id_fkey(
              full_name,
              username
            )
          )
        )
        ''',
    ).eq('circle_id', circleId);

    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> studentsByCircle(
    String termId,
    String circleId,
  ) async {
    final rows = await client
        .from('student_enrollments')
        .select(
          '''
        id,
        student:students!student_enrollments_student_id_fkey(
          id,
          membership:mosque_memberships!students_membership_id_fkey(
            profile:profiles!mosque_memberships_profile_id_fkey(
              full_name,
              username
            )
          )
        )
        ''',
        )
        .eq('term_id', termId)
        .eq('circle_id', circleId)
        .isFilter('left_at', null);

    return List<Map<String, dynamic>>.from(rows);
  }

  /// جميع دورات المسجد.
  /// الدورة الحالية تظهر أولاً ثم الدورات السابقة.
  Future<List<MosqueTerm>> termsForMosque(
    String mosqueId,
  ) async {
    final rows = await client
        .from('terms')
        .select(
          'id,name,is_active,start_date,end_date',
        )
        .eq('mosque_id', mosqueId)
        .order('is_active', ascending: false)
        .order('start_date', ascending: false);

    return rows.map((row) {
      return MosqueTerm(
        id: row['id'].toString(),
        name: row['name'].toString(),
        isActive: row['is_active'] == true,
      );
    }).toList();
  }

  Future<void> setTermActive({
    required String mosqueId,
    required String termId,
    required bool isActive,
  }) async {
    if (isActive) {
      // يوجد Term فعال واحد فقط في المسجد.
      await client.from('terms').update({
        'is_active': false,
      }).eq('mosque_id', mosqueId);

      await client
          .from('terms')
          .update({
            'is_active': true,
          })
          .eq('id', termId)
          .eq('mosque_id', mosqueId);

      return;
    }

    // السماح بإلغاء تفعيل الدورة الحالية.
    await client
        .from('terms')
        .update({
          'is_active': false,
        })
        .eq('id', termId)
        .eq('mosque_id', mosqueId);
  }

  Future<TeacherPointSettings> getTeacherPointSettings() async {
    final membership = await activeMembershipRaw();

    if (membership == null) {
      throw Exception(
        'Active membership not found.',
      );
    }

    final mosqueId = membership['mosque_id'].toString();

    final settings = await mosqueSettings(
          mosqueId,
        ) ??
        {};

    return TeacherPointSettings.fromMap(
      settings,
    );
  }
}
