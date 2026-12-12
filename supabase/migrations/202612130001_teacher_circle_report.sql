-- Circle reporting for the currently assigned teacher, including historical terms.
create or replace function public.teacher_circle_report(
  p_circle_id uuid,
  p_term_id uuid,
  p_student_id uuid default null,
  p_offset integer default 0
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  result jsonb;
  authorized_mosque_id uuid;
begin
  select c.mosque_id into authorized_mosque_id
  from public.circles c
  join public.terms t on t.id = c.term_id and t.mosque_id = c.mosque_id
  join public.circle_teachers ct on ct.circle_id = c.id
  join public.teachers teacher on teacher.id = ct.teacher_id
  join public.mosque_memberships m on m.id = teacher.membership_id
    and m.mosque_id = c.mosque_id
  where c.id = p_circle_id and t.id = p_term_id
    and m.profile_id = auth.uid() and m.status = 'active' and m.role = 'teacher';

  if authorized_mosque_id is null then
    raise exception 'Teacher assignment required' using errcode = '42501';
  end if;
  if p_offset is null or p_offset < 0 then
    raise exception 'Invalid history offset' using errcode = '22023';
  end if;

  with circles as (
    select c.id, c.name from public.circles c where c.id = p_circle_id
  ), enrollment as (
    select e.student_id, c.id as circle_id, c.name as circle_name,
      e.joined_at, e.left_at, p.full_name
    from public.student_enrollments e
    join circles c on c.id = e.circle_id
    join public.students st on st.id = e.student_id
    join public.mosque_memberships m on m.id = st.membership_id
      and m.mosque_id = authorized_mosque_id and m.role = 'student'
    join public.profiles p on p.id = m.profile_id
    where e.term_id = p_term_id
      and (p_student_id is null or e.student_id = p_student_id)
  ), enrolled as (
    select distinct student_id, circle_id, circle_name, full_name
    from enrollment
  ), sessions as (
    select s.id, s.circle_id, s.term_id, s.session_date, s.title, s.notes
    from public.sessions s
    where s.term_id = p_term_id and s.circle_id = p_circle_id
  ), records as (
    select r.student_id, s.circle_id, s.id as session_id, s.session_date,
      r.attendance_status, r.memorized_pages, r.memorization_text,
      r.next_memorization_text, r.notes,
      coalesce(r.attendance_points, 0) as attendance_points,
      coalesce(r.memorization_points, 0) as memorization_points,
      coalesce(r.dua_points, 0) as dua_points,
      coalesce(r.participation_points, 0) as participation_points,
      coalesce(r.clothing_points, 0) as clothing_points,
      coalesce(r.bonus_points, 0) as bonus_points,
      coalesce(r.deduction_points, 0) as deduction_points
    from sessions s
    join public.student_session_records r on r.session_id = s.id
    join enrolled e on e.circle_id = s.circle_id and e.student_id = r.student_id
  ), snapshots as (
    select r.*, attendance_points + memorization_points + dua_points +
      participation_points + clothing_points + bonus_points - deduction_points as total
    from records r
  )

  select case when p_student_id is null then (
    with student_totals as (
      select e.student_id, e.full_name, e.circle_name as circle_names,
        coalesce(sum(r.total), 0) as total, count(r.session_id) as recorded,
        sum(r.memorized_pages) as pages,
        count(*) filter (where r.attendance_status in ('present', 'late')) as attended,
        count(r.attendance_status) as attendance_count
      from enrolled e left join snapshots r on r.student_id = e.student_id
      group by e.student_id, e.full_name, e.circle_name
    ), ranked as (
      select t.*, dense_rank() over (order by t.total desc) as rank
      from student_totals t
    ), page_order as (
      select r.student_id, r.memorized_pages,
        row_number() over (partition by r.student_id order by r.session_date desc, r.session_id desc) as position
      from snapshots r where r.memorized_pages is not null
    ), declining as (
      select student_id from page_order where position <= 6
      group by student_id
      having count(*) = 6 and
        avg(memorized_pages) filter (where position <= 3) <
        avg(memorized_pages) filter (where position > 3)
    ), attendance as (
      select r.session_id, sum(r.memorized_pages) as pages,
        count(*) filter (where r.attendance_status = 'present') as present,
        count(*) filter (where r.attendance_status = 'late') as late,
        count(*) filter (where r.attendance_status = 'absent') as absent,
        count(*) filter (where r.attendance_status = 'excused') as excused
      from snapshots r group by r.session_id
    ), roster as (
      select s.id, count(distinct e.student_id) as expected,
        count(distinct r.student_id) filter (where r.attendance_status is not null) as roster_recorded
      from sessions s
      join enrollment e on (e.joined_at is null or s.session_date >= e.joined_at::date)
        and (e.left_at is null or s.session_date <= e.left_at::date)
      left join snapshots r on r.session_id = s.id and r.student_id = e.student_id
      group by s.id
    ), session_totals as (
      select s.*, a.pages, coalesce(a.present, 0) as present, coalesce(a.late, 0) as late,
        coalesce(a.absent, 0) as absent, coalesce(a.excused, 0) as excused,
        coalesce(roster.expected, 0) as expected, coalesce(roster.roster_recorded, 0) as roster_recorded
      from sessions s left join attendance a on a.session_id = s.id
      left join roster on roster.id = s.id
    )
    select jsonb_build_object(
      'students', (select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object(
        'low_attendance', r.attendance_count >= 3 and r.attended * 4 < r.attendance_count * 3,
        'declining', d.student_id is not null
      ) order by r.rank, r.full_name, r.student_id), '[]')
        from ranked r left join declining d on d.student_id = r.student_id),
      'sessions', (select coalesce(jsonb_agg(to_jsonb(s) order by s.session_date desc, s.id desc), '[]')
        from session_totals s)
    )
  ) else (
    with detail as (
      select r.*, c.name as circle_name
      from snapshots r join circles c on c.id = r.circle_id
      where p_circle_id is null or r.circle_id = p_circle_id
    ), summary as (
      select count(*) as recorded, sum(memorized_pages) as pages,
        coalesce(sum(total), 0) as total,
        coalesce(sum(attendance_points), 0) as attendance_points,
        coalesce(sum(memorization_points), 0) as memorization_points,
        coalesce(sum(dua_points), 0) as dua_points,
        coalesce(sum(participation_points), 0) as participation_points,
        coalesce(sum(clothing_points), 0) as clothing_points,
        coalesce(sum(bonus_points), 0) as bonus_points,
        coalesce(sum(deduction_points), 0) as deduction_points,
        count(*) filter (where attendance_status = 'present') as present,
        count(*) filter (where attendance_status = 'late') as late,
        count(*) filter (where attendance_status = 'absent') as absent,
        count(*) filter (where attendance_status = 'excused') as excused
      from detail
    ), missing as (
      select count(*) as unrecorded
      from sessions s left join detail d on d.session_id = s.id
      where d.attendance_status is null and (
        d.session_id is not null or exists (
          select 1 from enrollment e where e.circle_id = s.circle_id
            and (p_circle_id is null or e.circle_id = p_circle_id)
            and (e.joined_at is null or s.session_date >= e.joined_at::date)
            and (e.left_at is null or s.session_date <= e.left_at::date)
            and s.session_date <= current_date
        )
      )
    )
    select to_jsonb(summary) || to_jsonb(missing) || jsonb_build_object(
      'latest', (select to_jsonb(d) from detail d
        where nullif(btrim(d.memorization_text), '') is not null
        order by d.session_date desc, d.session_id desc limit 1),
      'assignment', (select to_jsonb(d) from detail d
        where nullif(btrim(d.next_memorization_text), '') is not null
        order by d.session_date desc, d.session_id desc limit 1),
      'history', (select coalesce(jsonb_agg(to_jsonb(h) order by h.session_date desc, h.session_id desc), '[]')
        from (select * from detail order by session_date desc, session_id desc
          limit 21 offset p_offset) h)
    )
    from summary cross join missing
    where exists (select 1 from enrolled e where p_circle_id is null or e.circle_id = p_circle_id)

  ) end into result;

  if result is null then
    raise exception 'Student outside assigned circle' using errcode = '22023';
  end if;
  return result;
end;
$$;

revoke all on function public.teacher_circle_report(uuid, uuid, uuid, integer)
  from public, anon, authenticated;
grant execute on function public.teacher_circle_report(uuid, uuid, uuid, integer)
  to authenticated;
notify pgrst, 'reload schema';
