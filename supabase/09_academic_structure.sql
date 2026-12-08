-- =====================================================================
-- 09_academic_structure.sql
-- Phase 1: academic structure, course lifecycle, registration details,
-- lecturer feedback and university reporting.
--
-- Run this AFTER 07_saas_migration.sql (and 08 if you needed the invite
-- hotfix). It is additive and safe to run more than once.
--
-- What it adds:
--   * faculties -> programmes -> departments hierarchy
--   * academic_sessions (e.g. 2025/2026, with one current session)
--   * programme / level / staff id on memberships and profiles
--   * unique matriculation number per university (and staff id)
--   * course draft/publish state, registration window, programme + session
--   * a per-course "show correct answers" permission
--   * invitation binding to a programme / level
--   * student_feedback (lecturer feedback visible to the student)
--   * RLS so students only see published, eligible courses and can only
--     enrol while registration is open
--   * RPCs: preview_invitation, redemption with registration details,
--     university_members (extended), update_member_details,
--     course_roster, university_stats, update_university_subscription
--
-- IMPORTANT: run this in the Supabase SQL Editor. The browser publishable
-- key cannot create tables or policies.
-- =====================================================================

create table if not exists public.applied_migrations (
  id         text primary key,
  applied_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Academic structure
-- ---------------------------------------------------------------------
create table if not exists public.faculties (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  name          text not null,
  created_at    timestamptz not null default now(),
  unique (university_id, name)
);

create table if not exists public.programmes (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  faculty_id    uuid references public.faculties(id) on delete set null,
  name          text not null,
  created_at    timestamptz not null default now(),
  unique (university_id, name)
);

create table if not exists public.academic_sessions (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  name          text not null,
  starts_on     date,
  ends_on       date,
  is_current    boolean not null default false,
  created_at    timestamptz not null default now(),
  unique (university_id, name),
  constraint academic_sessions_dates_check
    check (starts_on is null or ends_on is null or ends_on >= starts_on)
);

create index if not exists idx_faculties_university on public.faculties(university_id);
create index if not exists idx_programmes_university on public.programmes(university_id);
create index if not exists idx_programmes_faculty    on public.programmes(faculty_id);
create index if not exists idx_sessions_university   on public.academic_sessions(university_id);

-- Only one current session per university.
create unique index if not exists uniq_current_session
  on public.academic_sessions(university_id) where is_current;

-- ---------------------------------------------------------------------
-- Extend existing tables
-- ---------------------------------------------------------------------
alter table public.departments
  add column if not exists faculty_id uuid references public.faculties(id) on delete set null;

alter table public.profiles
  add column if not exists programme_id uuid references public.programmes(id) on delete set null;
alter table public.profiles
  add column if not exists staff_id text;

alter table public.university_memberships
  add column if not exists programme_id uuid references public.programmes(id) on delete set null;
alter table public.university_memberships
  add column if not exists level int;
alter table public.university_memberships
  add column if not exists staff_id text;

alter table public.courses
  add column if not exists programme_id uuid references public.programmes(id) on delete set null;
alter table public.courses
  add column if not exists session_id uuid references public.academic_sessions(id) on delete set null;
alter table public.courses
  add column if not exists is_published boolean not null default false;
alter table public.courses
  add column if not exists registration_open boolean not null default false;
alter table public.courses
  add column if not exists published_at timestamptz;
alter table public.courses
  add column if not exists show_answers boolean not null default true;

alter table public.invitations
  add column if not exists programme_id uuid references public.programmes(id) on delete set null;
alter table public.invitations
  add column if not exists level int;

alter table public.universities
  add column if not exists plan text not null default 'trial';
alter table public.universities
  add column if not exists subscription_status text not null default 'trialing';
alter table public.universities
  add column if not exists seat_limit int;
alter table public.universities
  add column if not exists platform_notes text;

-- Level must stay within the Nigerian 100-500 convention.
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'memberships_level_check') then
    alter table public.university_memberships
      add constraint memberships_level_check
      check (level is null or level in (100, 200, 300, 400, 500));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'invitations_level_check') then
    alter table public.invitations
      add constraint invitations_level_check
      check (level is null or level in (100, 200, 300, 400, 500));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'universities_seat_limit_check') then
    alter table public.universities
      add constraint universities_seat_limit_check
      check (seat_limit is null or seat_limit > 0);
  end if;
end $$;

create index if not exists idx_memberships_programme on public.university_memberships(programme_id);
create index if not exists idx_courses_programme         on public.courses(programme_id);
create index if not exists idx_courses_session           on public.courses(session_id);
create index if not exists idx_courses_published         on public.courses(university_id, is_published);

-- One matriculation number per university (case/space insensitive). A
-- removed member no longer blocks a fresh registration.
create unique index if not exists uniq_membership_matric
  on public.university_memberships (university_id, lower(trim(matric_no)))
  where matric_no is not null and role = 'student' and status <> 'removed';

create unique index if not exists uniq_membership_staff_id
  on public.university_memberships (university_id, lower(trim(staff_id)))
  where staff_id is not null and role <> 'student' and status <> 'removed';

-- ---------------------------------------------------------------------
-- Keep cross-tenant references honest. The app validates too, but these
-- triggers are the server-side guarantee.
-- ---------------------------------------------------------------------
create or replace function public.enforce_tenant_links()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  if tg_table_name = 'departments' then
    if new.faculty_id is not null and not exists (
      select 1 from public.faculties f
       where f.id = new.faculty_id and f.university_id = new.university_id
    ) then
      raise exception 'That faculty does not belong to your university.';
    end if;

  elsif tg_table_name = 'programmes' then
    if new.faculty_id is not null and not exists (
      select 1 from public.faculties f
       where f.id = new.faculty_id and f.university_id = new.university_id
    ) then
      raise exception 'That faculty does not belong to your university.';
    end if;

  elsif tg_table_name = 'university_memberships' then
    if new.programme_id is not null and not exists (
      select 1 from public.programmes p
       where p.id = new.programme_id and p.university_id = new.university_id
    ) then
      raise exception 'That programme does not belong to your university.';
    end if;
    if new.department_id is not null and not exists (
      select 1 from public.departments d
       where d.id = new.department_id and d.university_id = new.university_id
    ) then
      raise exception 'That department does not belong to your university.';
    end if;

  elsif tg_table_name = 'courses' then
    if new.programme_id is not null and not exists (
      select 1 from public.programmes p
       join public.departments d on d.university_id = p.university_id
       where p.id = new.programme_id and d.id = new.department_id
    ) then
      raise exception 'That programme does not belong to this course department.';
    end if;
    if new.session_id is not null and not exists (
      select 1 from public.academic_sessions s
       join public.departments d on d.university_id = s.university_id
       where s.id = new.session_id and d.id = new.department_id
    ) then
      raise exception 'That academic session does not belong to your university.';
    end if;

  elsif tg_table_name = 'invitations' then
    if new.programme_id is not null and not exists (
      select 1 from public.programmes p
       where p.id = new.programme_id and p.university_id = new.university_id
    ) then
      raise exception 'That programme does not belong to your university.';
    end if;
  end if;

  return new;
end $$;

drop trigger if exists trg_departments_tenant_links on public.departments;
create trigger trg_departments_tenant_links
  before insert or update of faculty_id, university_id on public.departments
  for each row execute function public.enforce_tenant_links();

drop trigger if exists trg_programmes_tenant_links on public.programmes;
create trigger trg_programmes_tenant_links
  before insert or update of faculty_id, university_id on public.programmes
  for each row execute function public.enforce_tenant_links();

drop trigger if exists trg_memberships_tenant_links on public.university_memberships;
create trigger trg_memberships_tenant_links
  before insert or update of programme_id, department_id, university_id on public.university_memberships
  for each row execute function public.enforce_tenant_links();

drop trigger if exists trg_courses_tenant_links on public.courses;
create trigger trg_courses_tenant_links
  before insert or update of programme_id, session_id, department_id on public.courses
  for each row execute function public.enforce_tenant_links();

drop trigger if exists trg_invitations_tenant_links on public.invitations;
create trigger trg_invitations_tenant_links
  before insert or update of programme_id, university_id on public.invitations
  for each row execute function public.enforce_tenant_links();

-- ---------------------------------------------------------------------
-- Student feedback
-- ---------------------------------------------------------------------
create table if not exists public.student_feedback (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  course_id     uuid not null references public.courses(id) on delete cascade,
  student_id    uuid not null references public.profiles(id) on delete cascade,
  lecturer_id   uuid references public.profiles(id) on delete set null,
  body          text not null,
  created_at    timestamptz not null default now()
);

create index if not exists idx_feedback_course  on public.student_feedback(course_id, created_at desc);
create index if not exists idx_feedback_student on public.student_feedback(student_id, created_at desc);

create or replace function public.set_feedback_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.courses where id = new.course_id;
  return new;
end $$;

drop trigger if exists trg_feedback_university on public.student_feedback;
create trigger trg_feedback_university before insert or update of course_id on public.student_feedback
for each row execute function public.set_feedback_university();

-- ---------------------------------------------------------------------
-- Backfill (once): the existing courses and demo data predate draft mode.
-- ---------------------------------------------------------------------
do $backfill$
declare
  v_uni uuid;
begin
  if not exists (select 1 from public.applied_migrations where id = '09_publish_existing') then
    update public.courses
       set is_published = true,
           registration_open = true,
           published_at = coalesce(published_at, now());
    insert into public.applied_migrations (id) values ('09_publish_existing');
  end if;

  -- Carry the legacy profile level/matric onto memberships.
  update public.university_memberships m
     set level = p.level,
         department_id = coalesce(m.department_id, p.department_id),
         matric_no = coalesce(nullif(m.matric_no, ''), nullif(p.matric_no, ''))
    from public.profiles p
   where p.id = m.user_id
     and m.role = 'student'
     and m.level is null;

  -- Every tenant gets a current academic session so the course form is usable
  -- immediately. No demo-specific programme is invented here.
  for v_uni in select id from public.universities loop
    if not exists (select 1 from public.academic_sessions where university_id = v_uni) then
      insert into public.academic_sessions (university_id, name, starts_on, is_current)
      values (v_uni, to_char(now(), 'YYYY') || '/' || to_char(now() + interval '1 year', 'YYYY'),
              date_trunc('year', now())::date, true);
    end if;
  end loop;
end $backfill$;

-- ---------------------------------------------------------------------
-- handle_new_user: persist the registration details supplied at sign-up
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  insert into public.profiles
    (id, email, full_name, matric_no, level, department_id, programme_id, staff_id)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'matric_no', ''),
    nullif(new.raw_user_meta_data ->> 'level', '')::int,
    nullif(new.raw_user_meta_data ->> 'department_id', '')::uuid,
    nullif(new.raw_user_meta_data ->> 'programme_id', '')::uuid,
    nullif(new.raw_user_meta_data ->> 'staff_id', '')
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- RLS for the new structure tables
-- ---------------------------------------------------------------------
alter table public.faculties        enable row level security;
alter table public.programmes       enable row level security;
alter table public.academic_sessions enable row level security;
alter table public.student_feedback enable row level security;

-- RLS limits which rows are visible; these grants allow the API roles to
-- reach the tables at all. Supabase normally adds them through schema default
-- privileges, but being explicit keeps a fresh project working.
grant select, insert, update, delete
  on public.faculties, public.programmes, public.academic_sessions
  to authenticated;
grant select, insert, delete on public.student_feedback to authenticated;

drop policy if exists faculties_select on public.faculties;
create policy faculties_select on public.faculties for select to authenticated
  using (public.is_platform_admin() or university_id = public.current_university_id());
drop policy if exists faculties_manage on public.faculties;
create policy faculties_manage on public.faculties for all to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  )
  with check (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

drop policy if exists programmes_select on public.programmes;
create policy programmes_select on public.programmes for select to authenticated
  using (public.is_platform_admin() or university_id = public.current_university_id());
drop policy if exists programmes_manage on public.programmes;
create policy programmes_manage on public.programmes for all to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  )
  with check (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

drop policy if exists sessions_select on public.academic_sessions;
create policy sessions_select on public.academic_sessions for select to authenticated
  using (public.is_platform_admin() or university_id = public.current_university_id());
drop policy if exists sessions_manage on public.academic_sessions;
create policy sessions_manage on public.academic_sessions for all to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  )
  with check (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

drop policy if exists feedback_select on public.student_feedback;
create policy feedback_select on public.student_feedback for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        student_id = auth.uid()
        or public.is_university_admin()
        or public.owns_course(course_id)
      )
    )
  );
drop policy if exists feedback_insert on public.student_feedback;
create policy feedback_insert on public.student_feedback for insert to authenticated
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and lecturer_id = auth.uid()
      and public.owns_course(course_id)
      and exists (
        select 1 from public.enrolments e
         where e.course_id = course_id and e.student_id = student_id
      )
    )
  );
drop policy if exists feedback_delete on public.student_feedback;
create policy feedback_delete on public.student_feedback for delete to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or (lecturer_id = auth.uid() and public.owns_course(course_id)))
    )
  );

-- ---------------------------------------------------------------------
-- Courses: students only see published courses that match their programme
-- and level. Staff and tenant administrators still see the whole tenant.
-- ---------------------------------------------------------------------
drop policy if exists courses_read on public.courses;
create policy courses_read on public.courses for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.is_university_admin()
        or lecturer_id = auth.uid()
        or (
          lecturer_id is not null
          and is_published
          and public.current_membership_role() = 'student'
          and (
            (public.current_membership()).level is null
            or level = (public.current_membership()).level
          )
          and (
            programme_id is null
            or (public.current_membership()).programme_id is null
            or programme_id = (public.current_membership()).programme_id
          )
        )
      )
    )
  );

-- Enrolment requires a published course with registration open, matching the
-- student's programme and level.
drop policy if exists enrolments_insert on public.enrolments;
create policy enrolments_insert on public.enrolments for insert to authenticated
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and student_id = auth.uid()
      and public.current_membership_role() = 'student'
      and exists (
        select 1
          from public.courses c
         where c.id = course_id
           and c.university_id = public.current_university_id()
           and c.lecturer_id is not null
           and c.is_published
           and c.registration_open
           and (
             (public.current_membership()).level is null
             or c.level = (public.current_membership()).level
           )
           and (
             c.programme_id is null
             or (public.current_membership()).programme_id is null
             or c.programme_id = (public.current_membership()).programme_id
           )
      )
    )
  );

-- ---------------------------------------------------------------------
-- Adaptive engine: never select or score questions from an unpublished
-- course, and honour the lecturer's answer-review setting.
-- ---------------------------------------------------------------------
create or replace function public.get_daily_challenge(p_course_id uuid default null, p_count int default 10)
returns table (
  question_id uuid, topic_id uuid, topic_title text, course_id uuid, course_code text,
  question_text text, options text[], topic_accuracy numeric, weight numeric
)
language sql security definer volatile set search_path = public as
$$
  with stats as (
    select * from public.recent_topic_stats(auth.uid())
  ),
  eligible as (
    select q.id as qid, q.text as qtext, q.options as qopts,
           t.id as tid, t.title as ttitle, c.id as cid, c.code as ccode,
           exists (
             select 1 from public.attempts a
             where a.student_id = auth.uid() and a.question_id = q.id
               and a.attempt_date = public.app_today()
           ) as done_today
    from public.questions q
    join public.topics t      on t.id = q.topic_id
    join public.courses c     on c.id = t.course_id
    join public.enrolments e  on e.course_id = c.id and e.student_id = auth.uid()
    where t.status in ('current', 'taught')
      and c.university_id = public.current_university_id()
      and c.lecturer_id is not null
      and c.is_published
      and (p_course_id is null or c.id = p_course_id)
  ),
  weighted as (
    select el.*,
           (coalesce(s.k, 0) + 1)::numeric / (coalesce(s.n, 0) + 2) as acc
    from eligible el
    left join stats s on s.topic_id = el.tid
  )
  select w.qid, w.tid, w.ttitle, w.cid, w.ccode, w.qtext, w.qopts,
         round(w.acc, 4),
         round((1 + 4 * (1 - w.acc)) * case when w.done_today then 0.25 else 1 end, 4)
  from weighted w
  order by (-ln(greatest(random(), 1e-9))) /
           ((1 + 4 * (1 - w.acc)) * case when w.done_today then 0.25 else 1 end)
  limit greatest(1, least(coalesce(p_count, 10), 30))
$$;

create or replace function public.submit_answer(p_question_id uuid, p_selected int)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  rec record;
  v_correct boolean;
begin
  if auth.uid() is null then
    raise exception 'You must be signed in.';
  end if;
  if p_selected is null or p_selected < 0 or p_selected > 3 then
    raise exception 'Invalid option selected.';
  end if;

  select q.id as qid, q.correct_index, q.explanation, t.id as tid, t.status,
         c.id as cid, c.university_id, c.is_published, c.show_answers
    into rec
  from public.questions q
  join public.topics t  on t.id = q.topic_id
  join public.courses c on c.id = t.course_id
  where q.id = p_question_id;

  if not found then
    raise exception 'Question not found.';
  end if;
  if rec.university_id is distinct from public.current_university_id() then
    raise exception 'This question does not belong to your university.';
  end if;
  if not rec.is_published then
    raise exception 'This course is not published yet.';
  end if;
  if rec.status = 'not_taught' then
    raise exception 'This topic has not been released by the lecturer.';
  end if;
  if not exists (select 1 from public.enrolments e where e.course_id = rec.cid and e.student_id = auth.uid()) then
    raise exception 'You are not enrolled in this course.';
  end if;

  v_correct := (p_selected = rec.correct_index);

  insert into public.attempts (student_id, question_id, topic_id, course_id, university_id, selected_index, is_correct)
  values (auth.uid(), rec.qid, rec.tid, rec.cid, rec.university_id, p_selected, v_correct);

  return jsonb_build_object(
    'is_correct',      v_correct,
    'score_delta',     case when v_correct then 1 else 0 end,
    'answers_visible', rec.show_answers,
    'correct_index',   case when rec.show_answers then rec.correct_index else null end,
    'explanation',     case when rec.show_answers then rec.explanation else null end
  );
end $$;

create or replace function public.my_topic_performance(p_course_id uuid default null)
returns table (
  topic_id uuid, topic_title text, topic_position int, course_id uuid, course_code text,
  course_title text, status public.topic_status, attempts int, correct int,
  accuracy numeric, mastery text
)
language sql security definer stable set search_path = public as
$$
  select t.id, t.title, t.position, c.id, c.code, c.title, t.status,
         coalesce(s.n, 0)::int,
         coalesce(s.k, 0)::int,
         case when coalesce(s.n, 0) = 0 then null else round(s.k::numeric / s.n, 4) end,
         case
           when coalesce(s.n, 0) = 0       then 'not_started'
           when s.k::numeric / s.n < 0.6   then 'weak'
           when s.k::numeric / s.n < 0.8   then 'developing'
           else 'mastered'
         end
  from public.topics t
  join public.courses c    on c.id = t.course_id
  join public.enrolments e on e.course_id = c.id and e.student_id = auth.uid()
  left join public.recent_topic_stats(auth.uid()) s on s.topic_id = t.id
  where t.status in ('current', 'taught')
    and c.university_id = public.current_university_id()
    and c.lecturer_id is not null
    and c.is_published
    and (p_course_id is null or c.id = p_course_id)
  order by c.code, t.position, t.title
$$;

revoke execute on function public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int)
  from public, anon;
grant execute on function public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int)
  to authenticated;

-- ---------------------------------------------------------------------
-- Invitation preview (anonymous, does not consume the code)
-- ---------------------------------------------------------------------
create or replace function public.preview_invitation(p_code text, p_email text default null)
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare
  v_hash text;
  v_inv  public.invitations;
  v_uni  public.universities;
  v_course public.courses;
  v_depts jsonb;
  v_progs jsonb;
begin
  if coalesce(trim(p_code), '') = '' then
    return jsonb_build_object('valid', false, 'reason', 'Enter your invitation code.');
  end if;

  v_hash := encode(sha256(convert_to(lower(trim(p_code)), 'UTF8')), 'hex');
  select * into v_inv from public.invitations where code_hash = v_hash;
  if not found then
    return jsonb_build_object('valid', false, 'reason', 'That invitation code is not valid.');
  end if;
  if v_inv.revoked_at is not null then
    return jsonb_build_object('valid', false, 'reason', 'That invitation has been revoked.');
  end if;
  if v_inv.expires_at is not null and v_inv.expires_at < now() then
    return jsonb_build_object('valid', false, 'reason', 'That invitation has expired.');
  end if;
  if v_inv.uses >= v_inv.max_uses then
    return jsonb_build_object('valid', false, 'reason', 'That invitation has already been used.');
  end if;

  select * into v_uni from public.universities where id = v_inv.university_id;
  if v_uni.status is distinct from 'active' then
    return jsonb_build_object('valid', false, 'reason', 'That university is not active on the platform yet.');
  end if;

  if p_email is not null and trim(p_email) <> '' and v_inv.email is not null
     and lower(v_inv.email) <> lower(trim(p_email)) then
    return jsonb_build_object(
      'valid', false,
      'reason', 'This invitation was issued to a different e-mail address.',
      'email', v_inv.email
    );
  end if;

  if v_inv.course_id is not null then
    select * into v_course from public.courses where id = v_inv.course_id;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', d.id, 'name', d.name, 'faculty_id', d.faculty_id) order by d.name), '[]'::jsonb)
    into v_depts
  from public.departments d
  where d.university_id = v_inv.university_id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'name', p.name, 'faculty_id', p.faculty_id) order by p.name), '[]'::jsonb)
    into v_progs
  from public.programmes p
  where p.university_id = v_inv.university_id;

  return jsonb_build_object(
    'valid', true,
    'university_id', v_uni.id,
    'university_name', v_uni.name,
    'role', v_inv.role,
    'email', v_inv.email,
    'department_id', v_inv.department_id,
    'programme_id', v_inv.programme_id,
    'level', v_inv.level,
    'course_id', v_inv.course_id,
    'course_code', v_course.code,
    'departments', v_depts,
    'programmes', v_progs
  );
end $$;

-- ---------------------------------------------------------------------
-- Redemption now accepts the registration details collected in the form.
-- ---------------------------------------------------------------------
drop function if exists public.redeem_invitation(text);

create or replace function public.redeem_invitation(p_code text, p_details jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_hash text;
  v_inv public.invitations;
  v_uni public.universities;
  v_uid uuid := auth.uid();
  v_email text;
  v_profile public.profiles;
  v_existing public.university_memberships;
  v_membership public.university_memberships;
  v_new_role public.membership_role;
  v_details jsonb := coalesce(p_details, '{}'::jsonb);
  v_expected text := nullif(trim(v_details ->> 'expected_role'), '');
  v_full_name text := nullif(trim(v_details ->> 'full_name'), '');
  v_matric text := nullif(trim(v_details ->> 'matric_no'), '');
  v_staff text := nullif(trim(v_details ->> 'staff_id'), '');
  v_dept uuid := nullif(v_details ->> 'department_id', '')::uuid;
  v_prog uuid := nullif(v_details ->> 'programme_id', '')::uuid;
  v_level int := nullif(v_details ->> 'level', '')::int;
begin
  if v_uid is null then
    raise exception 'Sign in before redeeming an invitation.';
  end if;
  if coalesce(trim(p_code), '') = '' then
    raise exception 'Enter your invitation code.';
  end if;

  v_hash := encode(sha256(convert_to(lower(trim(p_code)), 'UTF8')), 'hex');

  select * into v_inv from public.invitations where code_hash = v_hash for update;
  if not found then
    raise exception 'That invitation code is not valid.';
  end if;
  if v_expected is not null and v_expected <> v_inv.role::text then
    raise exception 'This is a % code. Use the matching registration page.', upper(replace(v_inv.role::text, '_', ' '));
  end if;
  if v_inv.revoked_at is not null then
    raise exception 'That invitation has been revoked.';
  end if;
  if v_inv.expires_at is not null and v_inv.expires_at < now() then
    raise exception 'That invitation has expired.';
  end if;
  if v_inv.uses >= v_inv.max_uses then
    raise exception 'That invitation has already been used.';
  end if;

  select * into v_uni from public.universities where id = v_inv.university_id;
  if v_uni.status <> 'active' then
    raise exception 'That university is not active on the platform yet.';
  end if;

  select * into v_profile from public.profiles where id = v_uid;

  select lower(email) into v_email from public.profiles where id = v_uid;
  v_email := coalesce(v_email, lower(auth.jwt() ->> 'email'));
  if v_inv.email is not null and lower(v_inv.email) <> v_email then
    raise exception 'This invitation was issued to a different e-mail address.';
  end if;

  -- Profile values are the fallback when the form did not include details
  -- (for example when e-mail confirmation was switched on).
  v_full_name := coalesce(v_full_name, nullif(v_profile.full_name, ''));
  v_matric    := coalesce(v_matric, nullif(v_profile.matric_no, ''));
  v_staff     := coalesce(v_staff, nullif(v_profile.staff_id, ''));
  v_dept      := coalesce(v_dept, v_profile.department_id);
  v_prog      := coalesce(v_prog, v_profile.programme_id);
  v_level     := coalesce(v_level, v_profile.level);

  -- Invitation restrictions win, and must not be silently overridden.
  if v_inv.department_id is not null then
    if v_dept is not null and v_dept <> v_inv.department_id then
      raise exception 'This invitation is restricted to another department.';
    end if;
    v_dept := v_inv.department_id;
  end if;
  if v_inv.programme_id is not null then
    if v_prog is not null and v_prog <> v_inv.programme_id then
      raise exception 'This invitation is restricted to another programme.';
    end if;
    v_prog := v_inv.programme_id;
  end if;
  if v_inv.level is not null then
    if v_level is not null and v_level <> v_inv.level then
      raise exception 'This invitation is restricted to level %.', v_inv.level;
    end if;
    v_level := v_inv.level;
  end if;

  if v_dept is not null and not exists (
    select 1 from public.departments where id = v_dept and university_id = v_inv.university_id
  ) then
    raise exception 'That department does not belong to this university.';
  end if;
  if v_prog is not null and not exists (
    select 1 from public.programmes where id = v_prog and university_id = v_inv.university_id
  ) then
    raise exception 'That programme does not belong to this university.';
  end if;
  if v_level is not null and v_level not in (100, 200, 300, 400, 500) then
    raise exception 'Choose a valid level.';
  end if;

  if v_inv.role = 'student' and v_matric is null then
    raise exception 'Enter your matriculation number.';
  end if;
  if v_inv.role <> 'student' and v_staff is null then
    raise exception 'Enter your staff identification number.';
  end if;

  -- A matriculation number is unique inside one university.
  if v_inv.role = 'student' and exists (
    select 1 from public.university_memberships m
     where m.university_id = v_inv.university_id
       and m.user_id <> v_uid
       and m.status <> 'removed'
       and m.role = 'student'
       and lower(trim(m.matric_no)) = lower(v_matric)
  ) then
    raise exception 'That matriculation number is already registered at this university.';
  end if;
  if v_inv.role <> 'student' and exists (
    select 1 from public.university_memberships m
     where m.university_id = v_inv.university_id
       and m.user_id <> v_uid
       and m.status <> 'removed'
       and m.role <> 'student'
       and lower(trim(m.staff_id)) = lower(v_staff)
  ) then
    raise exception 'That staff identification number is already registered at this university.';
  end if;

  if exists (
    select 1 from public.university_memberships
     where user_id = v_uid and status = 'active'
       and university_id <> v_inv.university_id
  ) then
    raise exception 'Your account is already linked to another university.';
  end if;

  select * into v_existing
    from public.university_memberships
   where user_id = v_uid and university_id = v_inv.university_id
   limit 1;

  if v_existing.id is not null then
    v_new_role := case
      when v_existing.status <> 'active' then v_inv.role
      when v_existing.role = 'university_admin' then 'university_admin'::public.membership_role
      when v_inv.role = 'university_admin' then 'university_admin'::public.membership_role
      when v_existing.role = 'lecturer' then 'lecturer'::public.membership_role
      else v_inv.role
    end;

    update public.university_memberships
       set role = v_new_role,
           status = 'active',
           department_id = coalesce(v_dept, department_id),
           programme_id = coalesce(v_prog, programme_id),
           level = coalesce(v_level, level),
           staff_id = coalesce(v_staff, staff_id),
           matric_no = case when v_new_role = 'student' then coalesce(v_matric, matric_no) else matric_no end
     where id = v_existing.id
     returning * into v_membership;
  else
    v_new_role := v_inv.role;

    insert into public.university_memberships
      (user_id, university_id, role, status, department_id, programme_id, level, staff_id, matric_no)
    values
      (v_uid, v_inv.university_id, v_new_role, 'active', v_dept, v_prog, v_level, v_staff,
       case when v_new_role = 'student' then v_matric else null end)
    returning * into v_membership;
  end if;

  if v_inv.course_id is not null then
    if v_membership.role = 'student' then
      insert into public.enrolments (student_id, course_id, university_id)
      values (v_uid, v_inv.course_id, v_inv.university_id)
      on conflict (student_id, course_id) do nothing;
    elsif v_membership.role = 'lecturer' then
      update public.courses
         set lecturer_id = v_uid
       where id = v_inv.course_id
         and university_id = v_inv.university_id
         and (lecturer_id is null or lecturer_id = v_uid);
    end if;
  end if;

  update public.profiles
     set full_name = coalesce(v_full_name, full_name),
         department_id = coalesce(v_dept, department_id),
         programme_id = coalesce(v_prog, programme_id),
         level = coalesce(v_level, level),
         staff_id = coalesce(v_staff, staff_id),
         matric_no = case when v_new_role = 'student' then coalesce(v_matric, matric_no) else matric_no end
   where id = v_uid;

  update public.invitations set uses = uses + 1 where id = v_inv.id;

  return jsonb_build_object(
    'university_id', v_uni.id,
    'university_name', v_uni.name,
    'role', v_membership.role,
    'membership_id', v_membership.id
  );
end $$;

-- ---------------------------------------------------------------------
-- University administration RPCs
-- ---------------------------------------------------------------------
drop function if exists public.university_members();

create or replace function public.university_members()
returns table (
  user_id uuid, email text, full_name text, matric_no text, staff_id text,
  role public.membership_role, status public.membership_status,
  department_id uuid, programme_id uuid, level int, joined_at timestamptz
)
language sql security definer stable set search_path = public as
$$
  select m.user_id, p.email, p.full_name,
         coalesce(nullif(m.matric_no, ''), p.matric_no),
         coalesce(nullif(m.staff_id, ''), p.staff_id),
         m.role, m.status, m.department_id, m.programme_id, m.level, m.created_at
  from public.university_memberships m
  join public.profiles p on p.id = m.user_id
  where m.university_id = public.current_university_id()
    and (public.is_university_admin() or public.is_platform_admin())
  order by m.role, p.full_name
$$;

create or replace function public.update_member_details(
  p_user_id uuid,
  p_full_name text default null,
  p_department_id uuid default null,
  p_programme_id uuid default null,
  p_level int default null,
  p_matric_no text default null,
  p_staff_id text default null
)
returns void
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_member public.university_memberships;
begin
  if not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can update member details.';
  end if;
  if p_level is not null and p_level not in (100, 200, 300, 400, 500) then
    raise exception 'Choose a valid level.';
  end if;

  select * into v_member
    from public.university_memberships
   where user_id = p_user_id and university_id = v_uni
   limit 1;
  if not found then
    raise exception 'Member not found in your university.';
  end if;

  if p_department_id is not null and not exists (
    select 1 from public.departments where id = p_department_id and university_id = v_uni
  ) then
    raise exception 'That department does not belong to your university.';
  end if;
  if p_programme_id is not null and not exists (
    select 1 from public.programmes where id = p_programme_id and university_id = v_uni
  ) then
    raise exception 'That programme does not belong to your university.';
  end if;

  if v_member.role = 'student'
     and nullif(trim(p_matric_no), '') is not null
     and exists (
       select 1 from public.university_memberships m
        where m.university_id = v_uni and m.user_id <> p_user_id
          and m.role = 'student' and m.status <> 'removed'
          and lower(trim(m.matric_no)) = lower(trim(p_matric_no))
     ) then
    raise exception 'That matriculation number is already registered at this university.';
  end if;

  update public.university_memberships
     set department_id = coalesce(p_department_id, department_id),
         programme_id = coalesce(p_programme_id, programme_id),
         level = coalesce(p_level, level),
         matric_no = case when role = 'student' then coalesce(nullif(trim(p_matric_no), ''), matric_no) else matric_no end,
         staff_id = case when role <> 'student' then coalesce(nullif(trim(p_staff_id), ''), staff_id) else staff_id end
   where id = v_member.id;

  update public.profiles
     set full_name = coalesce(nullif(trim(p_full_name), ''), full_name),
         department_id = coalesce(p_department_id, department_id),
         programme_id = coalesce(p_programme_id, programme_id),
         level = coalesce(p_level, level),
         matric_no = case when v_member.role = 'student' then coalesce(nullif(trim(p_matric_no), ''), matric_no) else matric_no end,
         staff_id = case when v_member.role <> 'student' then coalesce(nullif(trim(p_staff_id), ''), staff_id) else staff_id end
   where id = p_user_id;
end $$;

create or replace function public.course_roster(p_course_id uuid)
returns table (
  student_id uuid, full_name text, email text, matric_no text, level int,
  programme_id uuid, programme_name text, attempts int, correct int,
  accuracy numeric, last_active timestamptz
)
language plpgsql security definer stable set search_path = public as
$$
begin
  if not public.owns_course(p_course_id) then
    raise exception 'Not authorised for this course.';
  end if;

  return query
  select e.student_id,
         p.full_name,
         p.email,
         coalesce(nullif(m.matric_no, ''), p.matric_no),
         m.level,
         m.programme_id,
         pr.name,
         (select count(*) from public.attempts a
           where a.student_id = e.student_id and a.course_id = p_course_id)::int,
         (select count(*) from public.attempts a
           where a.student_id = e.student_id and a.course_id = p_course_id and a.is_correct)::int,
         (select case when count(*) = 0 then null
                      else round((count(*) filter (where a.is_correct))::numeric / count(*), 4) end
            from public.attempts a
           where a.student_id = e.student_id and a.course_id = p_course_id),
         (select max(a.created_at) from public.attempts a
           where a.student_id = e.student_id and a.course_id = p_course_id)
  from public.enrolments e
  join public.profiles p on p.id = e.student_id
  left join public.university_memberships m
    on m.user_id = e.student_id and m.university_id = e.university_id
  left join public.programmes pr on pr.id = m.programme_id
  where e.course_id = p_course_id
  order by p.full_name, p.email;
end $$;

create or replace function public.university_stats()
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
begin
  if v_uni is null or not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can view university reports.';
  end if;

  return jsonb_build_object(
    'students',          (select count(*) from public.university_memberships where university_id = v_uni and role = 'student' and status = 'active'),
    'lecturers',         (select count(*) from public.university_memberships where university_id = v_uni and role = 'lecturer' and status = 'active'),
    'admins',            (select count(*) from public.university_memberships where university_id = v_uni and role = 'university_admin' and status = 'active'),
    'departments',       (select count(*) from public.departments where university_id = v_uni),
    'faculties',         (select count(*) from public.faculties where university_id = v_uni),
    'programmes',        (select count(*) from public.programmes where university_id = v_uni),
    'sessions',          (select count(*) from public.academic_sessions where university_id = v_uni),
    'current_session',   (select name from public.academic_sessions where university_id = v_uni and is_current limit 1),
    'courses',           (select count(*) from public.courses where university_id = v_uni),
    'published_courses', (select count(*) from public.courses where university_id = v_uni and is_published),
    'open_registration', (select count(*) from public.courses where university_id = v_uni and is_published and registration_open),
    'enrolments',        (select count(*) from public.enrolments where university_id = v_uni),
    'attempts',          (select count(*) from public.attempts where university_id = v_uni),
    'questions',         (select count(*) from public.questions where university_id = v_uni),
    'invitations_active',(
      select count(*) from public.invitations
       where university_id = v_uni and revoked_at is null and uses < max_uses
         and (expires_at is null or expires_at > now())
    ),
    'accuracy',          (
      select case when count(*) = 0 then null
                  else round((count(*) filter (where is_correct))::numeric / count(*), 4) end
      from public.attempts where university_id = v_uni
    )
  );
end $$;

-- ---------------------------------------------------------------------
-- Platform subscription controls (display-only billing metadata)
-- ---------------------------------------------------------------------
create or replace function public.update_university_subscription(
  p_university_id uuid,
  p_plan text,
  p_subscription_status text default 'active',
  p_seat_limit int default null
)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni public.universities;
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can change subscriptions.';
  end if;
  if p_plan not in ('trial', 'starter', 'institution', 'enterprise') then
    raise exception 'Choose a valid plan.';
  end if;
  if p_subscription_status not in ('trialing', 'active', 'past_due', 'cancelled') then
    raise exception 'Choose a valid subscription status.';
  end if;
  if p_seat_limit is not null and p_seat_limit < 1 then
    raise exception 'Seat limit must be at least 1.';
  end if;

  update public.universities
     set plan = p_plan,
         subscription_status = p_subscription_status,
         seat_limit = p_seat_limit
   where id = p_university_id
   returning * into v_uni;

  if v_uni.id is null then
    raise exception 'University not found.';
  end if;

  return jsonb_build_object(
    'id', v_uni.id,
    'plan', v_uni.plan,
    'subscription_status', v_uni.subscription_status,
    'seat_limit', v_uni.seat_limit
  );
end $$;

-- Keep create_invitation aware of programmes and levels.
create or replace function public.create_invitation(p_payload jsonb)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_role_text text := coalesce(p_payload->>'role', 'student');
  v_role public.membership_role;
  v_email text := nullif(lower(trim(p_payload->>'email')), '');
  v_department uuid := nullif(p_payload->>'department_id', '')::uuid;
  v_programme uuid := nullif(p_payload->>'programme_id', '')::uuid;
  v_course uuid := nullif(p_payload->>'course_id', '')::uuid;
  v_level int := nullif(p_payload->>'level', '')::int;
  v_max int := coalesce((p_payload->>'max_uses')::int, 1);
  v_days int := coalesce((p_payload->>'expires_in_days')::int, 7);
  v_label text := nullif(trim(p_payload->>'label'), '');
  v_code text;
  v_id uuid;
begin
  if not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can create invitations.';
  end if;

  if v_role_text not in ('student', 'lecturer', 'university_admin') then
    raise exception 'Invalid invitation role.';
  end if;
  v_role := v_role_text::public.membership_role;

  if v_uni is null then
    raise exception 'Your account is not linked to an active university.';
  end if;
  if v_max < 1 or v_max > 1000 then
    raise exception 'Usage limit must be between 1 and 1000.';
  end if;
  if v_days < 1 or v_days > 365 then
    raise exception 'Expiry must be between 1 and 365 days.';
  end if;
  if v_level is not null and v_level not in (100, 200, 300, 400, 500) then
    raise exception 'Choose a valid level.';
  end if;

  if v_department is not null and not exists (
    select 1 from public.departments where id = v_department and university_id = v_uni
  ) then
    raise exception 'That department does not belong to your university.';
  end if;
  if v_programme is not null and not exists (
    select 1 from public.programmes where id = v_programme and university_id = v_uni
  ) then
    raise exception 'That programme does not belong to your university.';
  end if;
  if v_course is not null and not exists (
    select 1 from public.courses where id = v_course and university_id = v_uni
  ) then
    raise exception 'That course does not belong to your university.';
  end if;

  v_code := public.generate_invite_code(v_role);

  insert into public.invitations
    (university_id, email, role, code_hash, code_prefix, label, department_id,
     programme_id, level, course_id, max_uses, expires_at, created_by)
  values
    (v_uni, v_email, v_role, encode(sha256(convert_to(lower(v_code), 'UTF8')), 'hex'), substr(v_code, 1, 7),
     v_label, v_department, v_programme, v_level, v_course, v_max,
     now() + make_interval(days => v_days), auth.uid())
  returning id into v_id;

  return jsonb_build_object(
    'id', v_id,
    'code', v_code,
    'email', v_email,
    'role', v_role,
    'label', v_label,
    'programme_id', v_programme,
    'level', v_level,
    'max_uses', v_max,
    'expires_at', now() + make_interval(days => v_days)
  );
end $$;

-- ---------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------
revoke execute on function
  public.preview_invitation(text, text),
  public.redeem_invitation(text, jsonb),
  public.university_members(),
  public.update_member_details(uuid, text, uuid, uuid, int, text, text),
  public.course_roster(uuid),
  public.university_stats(),
  public.update_university_subscription(uuid, text, text, int)
from public, anon;

grant execute on function
  public.preview_invitation(text, text)
to anon, authenticated;

grant execute on function
  public.redeem_invitation(text, jsonb),
  public.university_members(),
  public.update_member_details(uuid, text, uuid, uuid, int, text, text),
  public.course_roster(uuid),
  public.university_stats(),
  public.update_university_subscription(uuid, text, text, int)
to authenticated;

-- Verification (inspect the result)
select 'faculties' as check, count(*) from public.faculties
union all select 'programmes', count(*) from public.programmes
union all select 'sessions', count(*) from public.academic_sessions
union all select 'published courses', count(*) from public.courses where is_published
union all select 'draft courses', count(*) from public.courses where not is_published;
