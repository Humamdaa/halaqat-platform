-- Run with psql against a disposable, empty local PostgreSQL database.
\set ON_ERROR_STOP on
\set keep_report_fixture yes
\ir supervisor_student_report.sql

reset role;
alter table terms add column is_active boolean not null default true;
alter table circles add column is_active boolean not null default true;
update terms set is_active = false where id = fixture_id(11);
insert into profiles values (fixture_id(6), 'Teacher name', 'teacher');
insert into circle_teachers values (fixture_id(22), fixture_id(60));
-- Close only the newer student's enrollment in the first circle.
update student_enrollments set left_at = now() where student_id = fixture_id(5);

commit;
\ir ../migrations/202612130002_student_point_adjustments.sql

begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', fixture_id(6)::text, true);
do $$
declare
  adjustment_id uuid;
  report jsonb;
begin
  adjustment_id := public.adjust_student_points(
    fixture_id(20), fixture_id(10), fixture_id(4), 125.25, '  Award  ', fixture_id(100));
  assert adjustment_id = public.adjust_student_points(
    fixture_id(20), fixture_id(10), fixture_id(4), 125.25, 'Award', fixture_id(100));
  perform public.adjust_student_points(
    fixture_id(20), fixture_id(10), fixture_id(4), -1.25, 'Correction', fixture_id(101));
  assert (select count(*) from public.student_point_adjustments) = 2;
  assert (select teacher_name from public.student_point_adjustments where id = adjustment_id) = 'Teacher name';

  report := public.teacher_circle_report(fixture_id(20), fixture_id(10));
  assert report->'students'->0->>'student_id' = fixture_id(4)::text;
  assert (report->'students'->0->>'total')::numeric = 124;
  report := public.teacher_circle_report(fixture_id(20), fixture_id(10), fixture_id(4));
  assert (report->>'total')::numeric = 124 and (report->>'adjustment_points')::numeric = 124;
  assert (report->>'can_adjust')::boolean;
  assert (report->'history'->0->>'total')::numeric = 0;
  assert not (public.teacher_circle_report(fixture_id(22), fixture_id(11), fixture_id(3))->>'can_adjust')::boolean;
  assert not (public.teacher_circle_report(fixture_id(20), fixture_id(10), fixture_id(5))->>'can_adjust')::boolean;

  begin
    perform public.adjust_student_points(fixture_id(20), fixture_id(10), fixture_id(4), 3, 'Changed request', fixture_id(100));
    raise exception 'Changed idempotency request was accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.adjust_student_points(fixture_id(22), fixture_id(11), fixture_id(3), 5, 'Old', fixture_id(102));
    raise exception 'Archived term was writable';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.adjust_student_points(fixture_id(21), fixture_id(10), fixture_id(3), 5, 'Unassigned', fixture_id(102));
    raise exception 'Unassigned circle was writable';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.adjust_student_points(fixture_id(20), fixture_id(10), fixture_id(5), 5, 'Departed', fixture_id(102));
    raise exception 'Departed student was writable';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.adjust_student_points(fixture_id(20), fixture_id(10), fixture_id(4), 0.001, 'Invalid amount', fixture_id(102));
    raise exception 'Invalid precision accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.adjust_student_points(fixture_id(20), fixture_id(10), fixture_id(4), 1, E' \n\t ', fixture_id(102));
    raise exception 'Blank reason accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    update public.student_point_adjustments set amount = 999 where id = adjustment_id;
    raise exception 'Audit entry was mutable';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', fixture_id(1)::text, true);
  assert (select count(*) from public.student_point_adjustments) = 2;
  report := public.supervisor_student_report(fixture_id(2), fixture_id(10));
  assert (report->'rows'->0->>'rank')::int = 1;
  assert (report->'rows'->0->>'total')::numeric = 124;
  report := public.supervisor_student_report(fixture_id(2), fixture_id(10), fixture_id(20), fixture_id(4));
  assert (report->>'total')::numeric = 124;
  assert (report->'history'->0->>'total')::numeric = 0;
  report := public.supervisor_student_report(fixture_id(2), fixture_id(11));
  assert (report->'rows'->0->>'total')::numeric = 100;

  perform set_config('request.jwt.claim.sub', fixture_id(4)::text, true);
  assert (select count(*) from public.student_point_adjustments) = 2;
  report := public.my_adjusted_student_score(fixture_id(2));
  assert (report->>'rank')::int = 1 and (report->>'total')::numeric = 124;
  begin
    perform public.adjust_student_points(fixture_id(20), fixture_id(10), fixture_id(4), 1, 'Denied', fixture_id(102));
    raise exception 'Student was allowed to write';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub', fixture_id(3)::text, true);
  assert (select count(*) from public.student_point_adjustments) = 0;
  report := public.my_adjusted_student_score(fixture_id(2));
  assert (report->>'rank')::int = 2 and (report->>'total')::numeric = 101.5;
end;
$$;
rollback;
