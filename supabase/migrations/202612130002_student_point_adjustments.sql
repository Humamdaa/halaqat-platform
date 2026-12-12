begin;

create table public.student_point_adjustments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id),
  circle_id uuid not null references public.circles(id),
  term_id uuid not null references public.terms(id),
  teacher_id uuid not null references public.teachers(id),
  teacher_name text not null,
  amount numeric not null check (
    amount between -10000 and 10000 and amount <> 0 and amount = round(amount, 2)
  ),
  reason text not null check (char_length(reason) between 1 and 300 and reason ~ '[^[:space:]]'),
  request_id uuid not null,
  created_at timestamptz not null default now(),
  unique (teacher_id, request_id)
);

create index student_point_adjustments_student_history
  on public.student_point_adjustments (student_id, created_at desc, id desc);
create index student_point_adjustments_term_circle
  on public.student_point_adjustments (term_id, circle_id, student_id) include (amount);

alter table public.student_point_adjustments enable row level security;
revoke all on public.student_point_adjustments from public, anon, authenticated;
grant select on public.student_point_adjustments to authenticated;

-- Evaluate existing memberships without relying on policies for joined tables.
create function public.can_read_student_point_adjustment(p_student_id uuid, p_circle_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.circles c
    join public.mosque_memberships m on m.mosque_id = c.mosque_id
    where c.id = p_circle_id and m.profile_id = auth.uid() and m.status = 'active'
      and (
        m.role = 'supervisor'
        or (m.role = 'student' and exists (
          select 1 from public.students st
          where st.id = p_student_id and st.membership_id = m.id
        ))
        or (m.role = 'teacher' and exists (
          select 1 from public.teachers teacher
          join public.circle_teachers ct on ct.teacher_id = teacher.id
          where teacher.membership_id = m.id and ct.circle_id = c.id
        ))
      )
  );
$$;

revoke all on function public.can_read_student_point_adjustment(uuid, uuid) from public, anon, authenticated;
grant execute on function public.can_read_student_point_adjustment(uuid, uuid) to authenticated;

create policy student_point_adjustments_read on public.student_point_adjustments
  for select to authenticated
  using (public.can_read_student_point_adjustment(student_id, circle_id));

create function public.adjust_student_points(
  p_circle_id uuid, p_term_id uuid, p_student_id uuid,
  p_amount numeric, p_reason text, p_request_id uuid
) returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  actor_id uuid;
  actor_name text;
  saved public.student_point_adjustments%rowtype;
  normalized_reason text := regexp_replace(p_reason, '^[[:space:]]+|[[:space:]]+$', '', 'g');
begin
  if p_request_id is null or p_amount is null or p_amount = 0
    or p_amount not between -10000 and 10000 or p_amount <> round(p_amount, 2)
    or normalized_reason is null or char_length(normalized_reason) not between 1 and 300 then
    raise exception 'Invalid point adjustment' using errcode = '22023';
  end if;

  select teacher.id, coalesce(nullif(btrim(profile.full_name), ''), 'المعلّم')
    into actor_id, actor_name
  from public.circles c
  join public.terms t on t.id = c.term_id and t.mosque_id = c.mosque_id
  join public.circle_teachers ct on ct.circle_id = c.id
  join public.teachers teacher on teacher.id = ct.teacher_id
  join public.mosque_memberships actor on actor.id = teacher.membership_id
    and actor.mosque_id = c.mosque_id
  join public.profiles profile on profile.id = actor.profile_id
  join public.student_enrollments e on e.circle_id = c.id and e.term_id = t.id
  join public.students st on st.id = e.student_id
  join public.mosque_memberships learner on learner.id = st.membership_id
    and learner.mosque_id = c.mosque_id
  where c.id = p_circle_id and t.id = p_term_id and c.is_active and t.is_active
    and actor.profile_id = auth.uid() and actor.role = 'teacher' and actor.status = 'active'
    and st.id = p_student_id and learner.role = 'student' and learner.status = 'active'
    and e.left_at is null and (e.joined_at is null or e.joined_at <= now())
  for share of c, t, ct, teacher, actor, e, st, learner;

  if actor_id is null then
    raise exception 'Active teacher assignment and student enrollment required' using errcode = '42501';
  end if;

  insert into public.student_point_adjustments (
    student_id, circle_id, term_id, teacher_id, teacher_name, amount, reason, request_id
  ) values (p_student_id, p_circle_id, p_term_id, actor_id, actor_name,
    p_amount, normalized_reason, p_request_id)
  on conflict (teacher_id, request_id) do nothing
  returning * into saved;

  if saved.id is null then
    select * into strict saved from public.student_point_adjustments
    where teacher_id = actor_id and request_id = p_request_id;
    if saved.student_id <> p_student_id or saved.circle_id <> p_circle_id
      or saved.term_id <> p_term_id or saved.amount <> p_amount
      or saved.reason <> normalized_reason then
      raise exception 'Request ID already used for a different adjustment' using errcode = '22023';
    end if;
  end if;

  return saved.id;
end;
$$;

revoke all on function public.adjust_student_points(uuid, uuid, uuid, numeric, text, uuid)
  from public, anon, authenticated;
grant execute on function public.adjust_student_points(uuid, uuid, uuid, numeric, text, uuid)
  to authenticated;

-- Return only the signed-in student's all-term balance and mosque rank.
create function public.my_adjusted_student_score(p_mosque_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  own_student_id uuid;
  result jsonb;
begin
  select st.id into own_student_id
  from public.students st join public.mosque_memberships m on m.id = st.membership_id
  where m.profile_id = auth.uid() and m.mosque_id = p_mosque_id
    and m.role = 'student' and m.status = 'active';
  if own_student_id is null then
    raise exception 'Student membership required' using errcode = '42501';
  end if;

  with students as (
    select st.id from public.students st
    join public.mosque_memberships m on m.id = st.membership_id
    where m.mosque_id = p_mosque_id and m.role = 'student' and m.status = 'active'
  ), session_totals as (
    select r.student_id, sum(
      coalesce(r.attendance_points, 0) + coalesce(r.memorization_points, 0) +
      coalesce(r.dua_points, 0) + coalesce(r.participation_points, 0) +
      coalesce(r.clothing_points, 0) + coalesce(r.bonus_points, 0) -
      coalesce(r.deduction_points, 0)
    ) as total
    from public.student_session_records r join students st on st.id = r.student_id
    join public.sessions s on s.id = r.session_id
    join public.circles c on c.id = s.circle_id and c.term_id = s.term_id
    where c.mosque_id = p_mosque_id
    group by r.student_id
  ), adjustments as (
    select a.student_id, sum(a.amount) as total
    from public.student_point_adjustments a join students st on st.id = a.student_id
    join public.circles c on c.id = a.circle_id where c.mosque_id = p_mosque_id
    group by a.student_id
  ), totals as (
    select st.id, coalesce(s.total, 0) + coalesce(a.total, 0) as total
    from students st left join session_totals s on s.student_id = st.id
    left join adjustments a on a.student_id = st.id
  ), ranks as (
    select id, total, dense_rank() over (order by total desc) as rank from totals
  )
  select jsonb_build_object('student_id', id, 'total', total, 'rank', rank) into result
  from ranks where id = own_student_id;
  return result;
end;
$$;

revoke all on function public.my_adjusted_student_score(uuid) from public, anon, authenticated;
grant execute on function public.my_adjusted_student_score(uuid) to authenticated;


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
  ), adjustments as (
    select a.student_id, a.circle_id, sum(a.amount) as amount
    from public.student_point_adjustments a
    join enrolled e on e.student_id = a.student_id and e.circle_id = a.circle_id
    where a.term_id = p_term_id
    group by a.student_id, a.circle_id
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
        coalesce(sum(r.total), 0) as session_total, count(r.session_id) as recorded,
        count(*) filter (where r.attendance_status in ('present', 'late')) as attended,
        count(r.attendance_status) as attendance_count
      from enrolled e left join snapshots r
        on r.student_id = e.student_id and r.circle_id = e.circle_id
      group by grouping sets (
        (e.student_id, e.full_name, e.username, e.circle_id),
        (e.student_id, e.full_name, e.username)
      )
    ), grouped_adjustments as (
      select student_id, circle_id, sum(amount) as amount
      from adjustments
      group by grouping sets ((student_id, circle_id), (student_id))
    ), adjusted as (
      select t.*, t.session_total + coalesce(a.amount, 0) as total
      from totals t left join grouped_adjustments a on a.student_id = t.student_id
        and a.circle_id is not distinct from t.circle_id
    ), ranked as (
      select t.*, dense_rank() over (partition by t.circle_id order by t.total desc) as rank
      from adjusted t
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
      'total', summary.total + adjustment_total.amount,
      'adjustment_points', adjustment_total.amount,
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
    from summary cross join missing cross join lateral (
      select coalesce(sum(amount), 0) as amount
      from adjustments where p_circle_id is null or circle_id = p_circle_id
    ) adjustment_total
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
  ), adjustments as (
    select a.student_id, a.circle_id, sum(a.amount) as amount
    from public.student_point_adjustments a
    join enrolled e on e.student_id = a.student_id and e.circle_id = a.circle_id
    where a.term_id = p_term_id
    group by a.student_id, a.circle_id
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
        coalesce(sum(r.total), 0) + coalesce(max(a.amount), 0) as total, count(r.session_id) as recorded,
        sum(r.memorized_pages) as pages,
        count(*) filter (where r.attendance_status in ('present', 'late')) as attended,
        count(r.attendance_status) as attendance_count
      from enrolled e left join snapshots r on r.student_id = e.student_id
      left join adjustments a on a.student_id = e.student_id and a.circle_id = e.circle_id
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
      'total', summary.total + adjustment_total.amount,
      'adjustment_points', adjustment_total.amount,
      'can_adjust', exists (
        select 1 from enrollment e
        join public.circles c on c.id = e.circle_id and c.is_active
        join public.terms t on t.id = c.term_id and t.is_active
        join public.students st on st.id = e.student_id
        join public.mosque_memberships m on m.id = st.membership_id and m.status = 'active'
        where e.left_at is null and (e.joined_at is null or e.joined_at <= now())
      ),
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
    from summary cross join missing cross join lateral (
      select coalesce(sum(amount), 0) as amount
      from adjustments where p_circle_id is null or circle_id = p_circle_id
    ) adjustment_total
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
commit;
