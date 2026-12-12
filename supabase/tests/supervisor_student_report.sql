-- Run with psql against a disposable, empty local PostgreSQL database.
\set ON_ERROR_STOP on
begin;
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated;
  end if;
end;
$$;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
create function public.fixture_id(integer) returns uuid language sql immutable as $$
  select lpad($1::text, 32, '0')::uuid
$$;
create table profiles (id uuid primary key, full_name text, username text);
create table mosque_memberships (id uuid primary key, profile_id uuid, mosque_id uuid, role text, status text);
create table students (id uuid primary key, membership_id uuid);
create table terms (id uuid primary key, mosque_id uuid);
create table circles (id uuid primary key, term_id uuid, mosque_id uuid, name text);
create table student_enrollments (student_id uuid, circle_id uuid, term_id uuid, joined_at timestamptz, left_at timestamptz);
create table sessions (id uuid primary key, circle_id uuid, term_id uuid, session_date date);
create table student_session_records (
  student_id uuid, session_id uuid, attendance_status text, memorized_pages numeric,
  memorization_text text, next_memorization_text text, notes text,
  attendance_points numeric, memorization_points numeric, dua_points numeric,
  participation_points numeric, clothing_points numeric, bonus_points numeric,
  deduction_points numeric, primary key (session_id, student_id)
);
insert into profiles select fixture_id(n), 'Student ' || n, 'user' || n from generate_series(3, 5) n;
insert into mosque_memberships values (fixture_id(90), fixture_id(1), fixture_id(2), 'supervisor', 'active');
insert into mosque_memberships select fixture_id(n), fixture_id(n), fixture_id(2), 'student', 'active' from generate_series(3, 5) n;
insert into students select fixture_id(n), fixture_id(n) from generate_series(3, 5) n;
insert into terms values (fixture_id(10), fixture_id(2)), (fixture_id(11), fixture_id(2)), (fixture_id(12), fixture_id(8));
insert into circles values (fixture_id(20), fixture_id(10), fixture_id(2), 'A'),
  (fixture_id(21), fixture_id(10), fixture_id(2), 'B'),
  (fixture_id(22), fixture_id(11), fixture_id(2), 'Old'),
  (fixture_id(23), fixture_id(12), fixture_id(8), 'Other mosque');
insert into student_enrollments select fixture_id(n), fixture_id(20), fixture_id(10), '2024-01-02', null from generate_series(3, 5) n;
insert into student_enrollments values
  (fixture_id(3), fixture_id(20), fixture_id(10), '2024-01-02', '2024-01-06'),
  (fixture_id(3), fixture_id(21), fixture_id(10), '2024-01-07', null),
  (fixture_id(3), fixture_id(22), fixture_id(11), '2024-01-01', null);
insert into sessions select fixture_id(n), fixture_id(20), fixture_id(10), date '2024-01-01' + (n-30)
  from generate_series(30, 36) n;
insert into sessions values
  (fixture_id(37), fixture_id(21), fixture_id(10), '2024-01-10'),
  (fixture_id(38), fixture_id(22), fixture_id(11), '2024-02-01');
insert into student_session_records
  (student_id, session_id, attendance_status, memorized_pages, attendance_points, deduction_points, memorization_text)
values
  (fixture_id(3), fixture_id(31), 'present', 0.5, 1, 0, 'First'),
  (fixture_id(3), fixture_id(32), 'late', 1.5, -0.5, 2, null),
  (fixture_id(3), fixture_id(33), 'absent', null, -1, 0, null),
  (fixture_id(3), fixture_id(34), 'excused', null, 0, 0, null),
  (fixture_id(3), fixture_id(35), null, null, 0, 0, 'Latest'),
  (fixture_id(3), fixture_id(37), 'present', 1, 4, 0, null),
  (fixture_id(3), fixture_id(38), 'present', 1, 100, 0, null);

\ir ../migrations/202612120001_supervisor_student_report.sql

set local role authenticated;
select set_config('request.jwt.claim.sub', fixture_id(1)::text, true);
do $$
declare
  report jsonb;
  rows jsonb;
begin
  report := public.supervisor_student_report(fixture_id(2), fixture_id(10));
  rows := report->'rows';
  assert jsonb_array_length(rows) = 3;
  assert (rows->0->>'total')::numeric = 1.5;
  assert (rows->0->>'recorded')::int = 6;
  assert (rows->0->>'attendance_count')::int = 5;
  assert (rows->1->>'rank')::int = 2 and (rows->2->>'rank')::int = 2;
  assert (rows->1->>'recorded')::int = 0;
  rows := public.supervisor_student_report(fixture_id(2), fixture_id(10), fixture_id(20))->'rows';
  assert (rows->2->>'rank')::int = 2 and (rows->2->>'mosque_rank')::int = 1;
  assert (rows->2->>'total')::numeric = -2.5;
  report := public.supervisor_student_report(fixture_id(2), fixture_id(10), fixture_id(20), fixture_id(3));
  assert (report->>'pages')::numeric = 2;
  assert (report->'history'->3->>'memorized_pages')::numeric = 1.5;
  assert (report->>'present')::int = 1 and (report->>'late')::int = 1;
  assert (report->>'excused')::int = 1 and (report->>'absent')::int = 1;
  assert (report->>'unrecorded')::int = 2;
  assert report->'latest'->>'memorization_text' = 'Latest';
  assert (report->'history'->0->>'session_date') = '2024-01-06';
  rows := public.supervisor_student_report(fixture_id(2), fixture_id(11))->'rows';
  assert jsonb_array_length(rows) = 1 and (rows->0->>'total')::numeric = 100;
  begin
    perform public.supervisor_student_report(fixture_id(8), fixture_id(12));
    raise exception 'Cross-tenant report was allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.supervisor_student_report(fixture_id(2), fixture_id(10), fixture_id(23));
    raise exception 'Cross-tenant circle was allowed';
  exception when invalid_parameter_value then null;
  end;
  perform set_config('request.jwt.claim.sub', fixture_id(3)::text, true);
  begin
    perform public.supervisor_student_report(fixture_id(2), fixture_id(10));
    raise exception 'Student was allowed to run supervisor report';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;
alter table sessions add column title text, add column notes text;
create table teachers (id uuid primary key, membership_id uuid);
create table circle_teachers (circle_id uuid, teacher_id uuid);
insert into mosque_memberships values (fixture_id(91), fixture_id(6), fixture_id(2), 'teacher', 'active');
insert into teachers values (fixture_id(60), fixture_id(91));
insert into circle_teachers values (fixture_id(20), fixture_id(60));
insert into student_session_records (student_id, session_id, memorized_pages)
select fixture_id(4), fixture_id(n), case when n <= 33 then 2 else 0.5 end
from generate_series(31, 36) n;
\ir ../migrations/202612130001_teacher_circle_report.sql

set local role authenticated;
select set_config('request.jwt.claim.sub', fixture_id(6)::text, true);
do $$
declare
  report jsonb;
  session jsonb;
begin
  report := public.teacher_circle_report(fixture_id(20), fixture_id(10));
  assert jsonb_array_length(report->'students') = 3;
  assert (report->'students'->0->>'rank')::int = 1;
  assert (report->'students'->1->>'rank')::int = 1;
  assert (report->'students'->2->>'total')::numeric = -2.5;
  assert (report->'students'->2->>'low_attendance')::bool;
  assert not (report->'students'->2->>'declining')::bool;
  assert exists (
    select 1 from jsonb_array_elements(report->'students') item
    where item->>'student_id' = fixture_id(4)::text and (item->>'declining')::bool
  );
  select item into session from jsonb_array_elements(report->'sessions') item
    where item->>'id' = fixture_id(31)::text;
  assert session->>'term_id' = fixture_id(10)::text;
  assert (session->>'expected')::int = 3;
  assert (session->>'roster_recorded')::int = 1;
  assert (session->>'present')::int = 1;
  assert (session->>'pages')::numeric = 2.5;
  report := public.teacher_circle_report(fixture_id(20), fixture_id(10), fixture_id(3));
  assert (report->>'pages')::numeric = 2;
  assert (report->>'unrecorded')::int = 2;
  assert (report->'history'->3->>'memorized_pages')::numeric = 1.5;
  begin
    perform public.teacher_circle_report(fixture_id(21), fixture_id(10));
    raise exception 'Unassigned circle report was allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.teacher_circle_report(fixture_id(20), fixture_id(11));
    raise exception 'Mismatched term report was allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.teacher_circle_report(fixture_id(20), fixture_id(10), fixture_id(6));
    raise exception 'Student outside the circle was allowed';
  exception when invalid_parameter_value then null;
  end;
  perform set_config('request.jwt.claim.sub', fixture_id(3)::text, true);
  begin
    perform public.teacher_circle_report(fixture_id(20), fixture_id(10));
    raise exception 'Student was allowed to run teacher report';
  exception when insufficient_privilege then null;
  end;
end;
$$;

\if :{?keep_report_fixture}
\else
rollback;
\endif
