-- Run only with psql against a disposable empty local PostgreSQL database.
\set ON_ERROR_STOP on
\set keep_report_fixture yes
\ir supervisor_student_report.sql

reset role;
alter table public.terms add column name text default 'Term',
  add column is_active boolean default true;
alter table public.circles add column is_active boolean default true;
alter table public.sessions add column created_by uuid;
alter table public.student_session_records add column updated_by uuid,
  add column updated_at timestamptz, add check (deduction_points >= 0);
create table public.mosque_settings (
  mosque_id uuid primary key, present_points numeric, absent_points numeric,
  late_points numeric, excused_points numeric, points_per_memorized_page numeric
);
grant usage on schema auth to authenticated;
grant select, insert on public.sessions, public.student_session_records to authenticated;
commit;
\ir ../migrations/202612180001_teacher_offline_sessions.sql

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', fixture_id(6)::text, true);
do $$
declare
  actor uuid := fixture_id(6);
  member uuid := fixture_id(91);
  mosque uuid := fixture_id(2);
  roster jsonb := public.teacher_offline_rosters(actor, member, mosque);
  payload jsonb := jsonb_build_object(
    'id', fixture_id(80), 'circle_id', fixture_id(20), 'term_id', fixture_id(10),
    'session_date', '2026-12-18', 'title', 'Local',
    'records', (select jsonb_agg(jsonb_build_object(
      'student_id', fixture_id(n), 'attendance_status', null,
      'attendance_points', -1.5, 'deduction_points', 2
    )) from generate_series(3, 5) n)
  );
  bad jsonb;
begin
  assert jsonb_array_length(roster) = 1;
  assert jsonb_array_length(roster->0->'students') = 3;
  bad := jsonb_set(payload, '{records,2,deduction_points}', '-1');
  begin
    perform public.sync_teacher_session(actor, member, mosque, bad);
    raise exception 'Invalid record accepted';
  exception when check_violation then null;
  end;
  assert not exists (select 1 from public.sessions where id = fixture_id(80));
  assert not exists (select 1 from public.student_session_records where session_id = fixture_id(80));

  begin
    perform public.sync_teacher_session(actor, member, mosque, payload #- '{records,0}');
    raise exception 'Roster mismatch accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.sync_teacher_session(fixture_id(1), member, mosque, payload);
    raise exception 'Different owner accepted';
  exception when insufficient_privilege then null;
  end;

  perform public.sync_teacher_session(actor, member, mosque, payload);
  assert public.sync_teacher_session(actor, member, mosque, payload) = fixture_id(80);
  assert (select count(*) from public.student_session_records
    where session_id = fixture_id(80) and attendance_points = -1.5
      and deduction_points = 2 and attendance_status is null) = 3;
  begin
    perform public.sync_teacher_session(actor, member, mosque,
      jsonb_set(payload, '{records,0,deduction_points}', '4'));
    raise exception 'Changed retry accepted';
  exception when unique_violation then null;
  end;
end;
$$;
rollback;
