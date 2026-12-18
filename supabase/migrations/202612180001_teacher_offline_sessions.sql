begin;

-- Profiles and enrollments are not generally readable by teachers. Expose
-- only assigned circle references and the rates needed by the session editor.
create function public.teacher_offline_rosters(
  p_owner uuid, p_membership uuid, p_mosque uuid
) returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or auth.uid() is distinct from p_owner or not exists (
    select 1 from public.mosque_memberships m
    where m.id = p_membership and m.profile_id = auth.uid()
      and m.mosque_id = p_mosque and m.role = 'teacher' and m.status = 'active'
  ) then
    raise exception 'Teacher membership required' using errcode = '42501';
  end if;

  return (
    with assigned as (
      select c.id, c.name, c.term_id, t.name term_name,
        c.is_active active, t.is_active term_active
      from public.circles c
      join public.terms t on t.id = c.term_id and t.mosque_id = p_mosque
      where c.mosque_id = p_mosque and exists (
        select 1 from public.circle_teachers ct
        join public.teachers teacher on teacher.id = ct.teacher_id
        where ct.circle_id = c.id and teacher.membership_id = p_membership
      )
    ), learners as (
      select distinct a.id, st.id student_id, coalesce(p.full_name, '') full_name
      from assigned a
      join public.student_enrollments e on e.circle_id = a.id and e.term_id = a.term_id
      join public.students st on st.id = e.student_id
      join public.mosque_memberships m on m.id = st.membership_id
      join public.profiles p on p.id = m.profile_id
      where m.mosque_id = p_mosque and m.role = 'student' and m.status = 'active'
        and e.left_at is null and (e.joined_at is null or e.joined_at <= now())
    ), rates as (
      select present_points, absent_points, late_points, excused_points,
        points_per_memorized_page from public.mosque_settings where mosque_id = p_mosque
    )
    select coalesce(jsonb_agg(to_jsonb(a) || jsonb_build_object(
      'settings', coalesce((select to_jsonb(r) from rates r), '{}'::jsonb),
      'students', coalesce((
        select jsonb_agg(to_jsonb(l) - 'id' order by l.full_name, l.student_id)
        from learners l where l.id = a.id
      ), '[]'::jsonb)
    ) order by a.term_active desc, a.name), '[]'::jsonb)
    from assigned a
  );
end;
$$;

-- Lock authorization rows through the caller's transaction without granting
-- UPDATE privileges on membership or enrollment tables to the teacher.
create function public.check_teacher_session_roster(
  p_owner uuid, p_membership uuid, p_mosque uuid, p_circle uuid,
  p_term uuid, p_students uuid[]
) returns void language plpgsql security definer set search_path = ''
as $$
declare
  current_ids uuid[];
begin
  perform 1 from public.circles c
  join public.terms t on t.id = c.term_id and t.mosque_id = c.mosque_id
  join public.circle_teachers ct on ct.circle_id = c.id
  join public.teachers teacher on teacher.id = ct.teacher_id
  join public.mosque_memberships m on m.id = teacher.membership_id
  where auth.uid() = p_owner and m.profile_id = auth.uid()
    and m.id = p_membership and m.mosque_id = p_mosque
    and m.role = 'teacher' and m.status = 'active'
    and c.mosque_id = p_mosque and c.id = p_circle and t.id = p_term
    and c.is_active and t.is_active
  for share of c, t, ct, teacher, m;
  if not found then
    raise exception 'Inactive assignment' using errcode = '42501';
  end if;

  select coalesce(array_agg(distinct id order by id), '{}'::uuid[])
  into current_ids from (
    select st.id from public.student_enrollments e
    join public.students st on st.id = e.student_id
    join public.mosque_memberships m on m.id = st.membership_id
    where e.circle_id = p_circle and e.term_id = p_term
      and e.left_at is null and (e.joined_at is null or e.joined_at <= now())
      and m.mosque_id = p_mosque and m.role = 'student' and m.status = 'active'
    for share of e, st, m
  ) locked;
  if current_ids is distinct from p_students then
    raise exception 'Enrollment conflict' using errcode = '42501';
  end if;
end;
$$;

-- Keep the existing RLS checks for all writes. Never upsert a retry over an
-- online edit. The existing primary key and (session_id,student_id) identify
-- the entire batch even if the client lost its first response.
create function public.sync_teacher_session(
  p_owner uuid, p_membership uuid, p_mosque uuid, p_session jsonb
) returns uuid language plpgsql security invoker set search_path = ''
as $$
declare
  sid uuid := (p_session->>'id')::uuid;
  cid uuid := (p_session->>'circle_id')::uuid;
  tid uuid := (p_session->>'term_id')::uuid;
  day_value date := (p_session->>'session_date')::date;
  rows_in jsonb := p_session->'records';
  student_ids uuid[];
  inserted_count integer;
begin
  if sid is null or day_value is null or jsonb_typeof(rows_in) is distinct from 'array' then
    raise exception 'Invalid session' using errcode = '22023';
  end if;
  student_ids := array(select (v->>'student_id')::uuid
    from jsonb_array_elements(rows_in) v order by 1);
  perform public.check_teacher_session_roster(
    p_owner, p_membership, p_mosque, cid, tid, student_ids
  );

  perform pg_advisory_xact_lock(hashtextextended(sid::text, 0));
  if exists (select 1 from public.sessions where id = sid) then
    if exists (
      select 1 from public.sessions s where s.id = sid and s.created_by = auth.uid()
        and s.circle_id = cid and s.term_id = tid and s.session_date = day_value
        and s.title is not distinct from (p_session->>'title')
    ) and (select count(*) from public.student_session_records where session_id = sid)
          = cardinality(student_ids)
      and not exists (
        select 1 from jsonb_array_elements(rows_in) v
        left join public.student_session_records r
          on r.session_id = sid and r.student_id = (v->>'student_id')::uuid
        where r.student_id is null or not (to_jsonb(r) @> v)
      ) then
      return sid;
    end if;
    raise exception 'Session conflict' using errcode = '23505';
  end if;

  insert into public.sessions (id, circle_id, term_id, session_date, title, created_by)
  values (sid, cid, tid, day_value, p_session->>'title', auth.uid());
  insert into public.student_session_records (
    session_id, student_id, attendance_status, memorization_text, memorized_pages,
    next_memorization_text, attendance_points, memorization_points, dua_points,
    participation_points, clothing_points, bonus_points, deduction_points,
    notes, updated_by, updated_at
  )
  select sid, r.student_id, r.attendance_status, r.memorization_text, r.memorized_pages,
    r.next_memorization_text, r.attendance_points, r.memorization_points, r.dua_points,
    r.participation_points, r.clothing_points, r.bonus_points, r.deduction_points,
    r.notes, auth.uid(), now()
  from jsonb_populate_recordset(null::public.student_session_records, rows_in) r;
  get diagnostics inserted_count = row_count;
  if inserted_count <> cardinality(student_ids) then
    raise exception 'Incomplete session';
  end if;
  return sid;
end;
$$;

revoke all on function public.teacher_offline_rosters(uuid,uuid,uuid),
  public.check_teacher_session_roster(uuid,uuid,uuid,uuid,uuid,uuid[]),
  public.sync_teacher_session(uuid,uuid,uuid,jsonb) from public, anon, authenticated;
grant execute on function public.teacher_offline_rosters(uuid,uuid,uuid),
  public.check_teacher_session_roster(uuid,uuid,uuid,uuid,uuid,uuid[]),
  public.sync_teacher_session(uuid,uuid,uuid,jsonb) to authenticated;
commit;
