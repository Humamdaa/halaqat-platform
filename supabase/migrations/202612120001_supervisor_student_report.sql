-- Read-only supervisor reporting. The existing ranking and write APIs are untouched.
create or replace function public.supervisor_student_report(
  p_mosque_id uuid,
  p_term_id uuid,
  p_circle_id uuid default null,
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
begin
  if not exists (
    select 1 from public.mosque_memberships m
    where m.profile_id = auth.uid() and m.mosque_id = p_mosque_id
      and m.role = 'supervisor' and m.status = 'active'
  ) then
    raise exception 'Supervisor membership required' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.terms t where t.id = p_term_id and t.mosque_id = p_mosque_id
  ) or (p_circle_id is not null and not exists (
    select 1 from public.circles c
    where c.id = p_circle_id and c.term_id = p_term_id and c.mosque_id = p_mosque_id
  )) then
    raise exception 'Invalid reporting scope' using errcode = '22023';
  end if;

  if p_offset is null or p_offset < 0 then
    raise exception 'Invalid history offset' using errcode = '22023';
  end if;

  with circles as (
    select c.id, c.name from public.circles c
    where c.mosque_id = p_mosque_id and c.term_id = p_term_id
  ), enrollment as (
    select e.student_id, c.id as circle_id, c.name as circle_name,
      e.joined_at, e.left_at, p.full_name, p.username
    from public.student_enrollments e
    join circles c on c.id = e.circle_id
    join public.students st on st.id = e.student_id
    join public.mosque_memberships m on m.id = st.membership_id
      and m.mosque_id = p_mosque_id and m.role = 'student'
    join public.profiles p on p.id = m.profile_id
    where e.term_id = p_term_id
      and (p_student_id is null or e.student_id = p_student_id)
  ), enrolled as (
    select distinct student_id, circle_id, circle_name, full_name, username
    from enrollment
  ), sessions as (
    select s.id, s.circle_id, s.session_date
    from public.sessions s join circles c on c.id = s.circle_id
    where s.term_id = p_term_id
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
    with totals as (
      select e.student_id,
        case when grouping(e.circle_id) = 0 then e.circle_id end as circle_id,
        e.full_name, e.username,
        string_agg(distinct e.circle_name, '، ' order by e.circle_name) as circle_names,
        coalesce(sum(r.total), 0) as total, count(r.session_id) as recorded,
        count(*) filter (where r.attendance_status in ('present', 'late')) as attended,
        count(r.attendance_status) as attendance_count
      from enrolled e left join snapshots r
        on r.student_id = e.student_id and r.circle_id = e.circle_id
      group by grouping sets (
        (e.student_id, e.full_name, e.username, e.circle_id),
        (e.student_id, e.full_name, e.username)
      )
    ), ranked as (
      select t.*, dense_rank() over (partition by t.circle_id order by t.total desc) as rank
      from totals t
    ), circle_ranks as (
      select r.student_id, jsonb_object_agg(r.circle_id, jsonb_build_object(
        'name', c.name, 'rank', r.rank
      )) as ranks
      from ranked r join circles c on c.id = r.circle_id
      where p_circle_id is null or r.circle_id = p_circle_id
      group by r.student_id
    )
    select jsonb_build_object(
      'circles', (select coalesce(jsonb_agg(to_jsonb(c) order by c.name, c.id), '[]') from circles c),
      'rows', coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object(
        'mosque_rank', m.rank, 'circle_ranks', cr.ranks
      ) order by r.rank, r.full_name, r.student_id), '[]')
    )
    from ranked r join ranked m on m.student_id = r.student_id and m.circle_id is null
    left join circle_ranks cr on cr.student_id = r.student_id
    where r.circle_id is not distinct from p_circle_id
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
    raise exception 'Student outside reporting scope' using errcode = '22023';
  end if;
  return result;
end;
$$;

revoke all on function public.supervisor_student_report(uuid, uuid, uuid, uuid, integer)
  from public, anon, authenticated;
grant execute on function public.supervisor_student_report(uuid, uuid, uuid, uuid, integer)
  to authenticated;

notify pgrst, 'reload schema';
