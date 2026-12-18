import 'package:flutter_test/flutter_test.dart';
import 'package:halaqat_real_app/core/errors/app_error.dart';
import 'package:halaqat_real_app/features/teacher/offline_controller.dart';
import 'package:halaqat_real_app/models/domain.dart';
import 'package:halaqat_real_app/models/offline_session.dart';
import 'package:halaqat_real_app/models/teacher_models.dart';
import 'package:halaqat_real_app/services/offline_session_service.dart';
import 'package:sembast/sembast_memory.dart';

final teacher = Membership(
  id: 'membership',
  mosqueId: 'mosque',
  mosqueName: '',
  profileId: 'teacher',
  role: AppRole.teacher,
);

CircleRoster roster(String circle, String student) => CircleRoster(
      TeacherCircle(
        id: circle,
        name: circle,
        termId: 'term',
        termName: 'دورة',
        circleIsActive: true,
        termIsActive: true,
      ),
      [
        StudentSessionRecord.fromDatabase(
          studentId: student,
          fullName: 'طالب',
          username: '',
        ),
      ],
      TeacherPointSettings.fromMap({'late_points': 2}),
    );

class FakeRemote extends SessionRemote {
  FakeRemote() : super(teacher);

  @override
  bool authorized = true;
  bool connected = true;
  bool loseReply = false;
  bool reject = false;
  List<CircleRoster> rows = [roster('a', 'one')];
  final attempts = <String>[];
  final saved = <String, SessionJson>{};

  @override
  Future<List<CircleRoster>> fetch() async {
    if (!connected) throw AppError.network;
    return rows;
  }

  @override
  Future<void> upload(PendingSession item) async {
    attempts.add(item.id);
    if (reject) throw AppError.permission;
    saved.putIfAbsent(item.id, item.payload);
    if (loseReply) throw AppError.timeout;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SessionStore store;
  late FakeRemote remote;
  late OfflineController controller;
  final date = DateTime(2026, 12, 18);

  setUp(() async {
    final db = await databaseFactoryMemory.openDatabase(
      'sessions-${DateTime.now().microsecondsSinceEpoch}',
    );
    addTearDown(db.close);
    store = SessionStore(teacher, database: db);
    remote = FakeRemote();
    controller = OfflineController(store, remote);
    await controller.refresh();
    remote.connected = false;
    await controller.refresh();
  });

  tearDown(() => controller.dispose());

  Future<PendingSession> create() =>
      controller.create(controller.circles.single, date, 'حلقة');

  test('offline edit and delete survive controller and store recreation', () async {
    final draft = await create();
    expect(controller.begin(draft), isTrue);
    final record = draft.roster.students.single.copyWith(
      attendanceStatus: AttendanceStatus.late,
      attendancePoints: -2,
      memorizationText: 'الفجر',
      nextMemorizationText: 'البلد',
      memorizedPages: 1.5,
      memorizationPoints: 1.5,
      clothingPoints: 0.25,
      bonusPoints: 1,
      deductionPoints: 3,
      notes: 'مراجعة',
    );
    await controller.save(draft.id, [record], title: 'تعديل');
    controller.end(draft.id);
    controller.dispose();
    store = SessionStore(teacher, database: await store.db);
    controller = OfflineController(store, remote);
    await controller.refresh();
    final restored = controller.pending.single;
    expect(restored.id, draft.id);
    expect(restored.session.title, 'تعديل');
    expect(restored.roster.students.single.totalPoints, -2.25);
    expect(restored.roster.students.single.notes, 'مراجعة');
    expect(restored.roster.students.single.attendanceStatus, AttendanceStatus.late);
    expect(restored.roster.settings.latePoints, 2);
    await controller.delete(restored);
    expect(await store.pending(), isEmpty);
    expect(remote.attempts, isEmpty);
  });

  test('transfer replaces references without discarding conflicted records', () async {
    final draft = await create();
    remote
      ..connected = true
      ..reject = true
      ..rows = [roster('b', 'one'), roster('a', 'two')];
    await controller.refresh();
    expect((await store.rosters()).last.students.single.studentId, 'two');
    expect(controller.failure(draft.id), isNotNull);
    remote.rows = [];
    await controller.refresh();
    expect(controller.circles, isEmpty);
    expect((await store.pending()).single.roster.students.single.studentId, 'one');
  });

  test('lost acknowledgement retries the same batch and clears only on success', () async {
    final draft = await create();
    remote
      ..connected = true
      ..loseReply = true;
    await controller.refresh();
    expect((await store.pending()).single.id, draft.id);
    remote.loseReply = false;
    await controller.refresh();
    await controller.refresh();
    expect(remote.attempts, [draft.id, draft.id]);
    expect(remote.saved.length, 1);
    expect(remote.saved[draft.id], draft.payload());
    expect(await store.pending(), isEmpty);
    expect(controller.pending, isEmpty);
  });

  test('editing, changed account and stale confirmations cannot discard data', () async {
    final draft = await create();
    controller.begin(draft);
    remote.connected = true;
    await controller.refresh();
    expect(remote.attempts, isEmpty);
    await controller.save(draft.id, draft.roster.students, title: 'جديد');
    await expectLater(store.change(draft, null), throwsA(AppError.duplicate));
    remote.authorized = false;
    controller.end(draft.id);
    await controller.refresh();
    expect(remote.attempts, isEmpty);
    final other = SessionStore(
      Membership(id: 'other', mosqueId: 'mosque', mosqueName: '',
          profileId: 'other', role: AppRole.teacher),
      database: await store.db,
    );
    expect(await other.pending(), isEmpty);
    expect(await other.rosters(), isEmpty);
    expect((await store.pending()).single.session.title, 'جديد');
  });
}
