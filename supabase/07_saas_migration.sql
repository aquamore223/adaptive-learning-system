-- =====================================================================
-- 07_saas_migration.sql
-- Upgrade the single-university schema into a multi-tenant SaaS model.
--
-- Run this AFTER 01_schema.sql -> 02_security_rls.sql -> 03_functions.sql.
-- It is written to be safe to run more than once.
--
-- What it adds:
--   * universities (tenant registry, public application + manual approval)
--   * university_memberships (user <-> university role/status)
--   * invitations (hashed one-time / group codes, email binding, expiry)
--   * university_id on every tenant-owned table
--   * tenant-aware helper functions, RLS and security-definer RPCs
--   * the rule that a student can only see/enrol in a course that a
--     lecturer has created or been assigned to (lecturer_id is not null)
--
-- IMPORTANT: this file must be run in the Supabase SQL Editor (or with a
-- privileged connection). It creates the tenant tables and RLS policies,
-- so the browser publishable key cannot apply it.
-- =====================================================================

-- No pgcrypto dependency: invitation codes use core gen_random_uuid() and
-- sha256(), which exist in every modern PostgreSQL / Supabase project even
-- when pgcrypto lives in a schema outside search_path.

-- ---------------------------------------------------------------------
-- New enumerated types
-- ---------------------------------------------------------------------
do $$ begin
  create type public.university_status as enum ('pending', 'active', 'suspended', 'rejected');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.membership_role as enum ('university_admin', 'lecturer', 'student');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.membership_status as enum ('active', 'suspended', 'removed');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- Universities (tenants)
-- ---------------------------------------------------------------------
create table if not exists public.universities (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  slug            text not null unique,
  status          public.university_status not null default 'pending',
  official_email  text,
  contact_name    text,
  contact_email   text not null,
  phone           text,
  country         text,
  website         text,
  rejection_reason text,
  approved_at     timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- University memberships (authorisation lives here, not in profiles.role)
-- ---------------------------------------------------------------------
create table if not exists public.university_memberships (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  university_id uuid not null references public.universities(id) on delete cascade,
  role          public.membership_role not null default 'student',
  status        public.membership_status not null default 'active',
  department_id uuid references public.departments(id) on delete set null,
  matric_no     text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (user_id, university_id)
);

create index if not exists idx_memberships_user on public.university_memberships(user_id);
create index if not exists idx_memberships_university on public.university_memberships(university_id);
create index if not exists idx_memberships_role on public.university_memberships(university_id, role, status);

-- ---------------------------------------------------------------------
-- Add tenant + platform-administrator columns
-- ---------------------------------------------------------------------
alter table public.profiles
  add column if not exists is_platform_admin boolean not null default false;

alter table public.departments
  add column if not exists university_id uuid references public.universities(id) on delete cascade;

alter table public.courses
  add column if not exists university_id uuid references public.universities(id) on delete cascade;
alter table public.courses
  add column if not exists created_by uuid references public.profiles(id) on delete set null;

alter table public.topics
  add column if not exists university_id uuid references public.universities(id) on delete cascade;

alter table public.enrolments
  add column if not exists university_id uuid references public.universities(id) on delete cascade;

alter table public.questions
  add column if not exists university_id uuid references public.universities(id) on delete cascade;

alter table public.attempts
  add column if not exists university_id uuid references public.universities(id) on delete cascade;

-- ---------------------------------------------------------------------
-- Invitations. Only the hash is stored; the plaintext code is returned
-- once by the creating RPC.
-- ---------------------------------------------------------------------
create table if not exists public.invitations (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  email         text,
  role          public.membership_role not null default 'student',
  code_hash     text not null unique,
  code_prefix   text not null default '',
  label         text,
  department_id uuid references public.departments(id) on delete set null,
  course_id     uuid references public.courses(id) on delete set null,
  max_uses      int not null default 1 check (max_uses between 1 and 1000),
  uses          int not null default 0 check (uses >= 0),
  expires_at    timestamptz,
  revoked_at    timestamptz,
  created_by    uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);

create index if not exists idx_invitations_university on public.invitations(university_id, created_at desc);
create index if not exists idx_invitations_expiry on public.invitations(expires_at);

-- ---------------------------------------------------------------------
-- Backfill: one active demo tenant for all existing data
-- ---------------------------------------------------------------------
do $mig$
declare
  v_uni uuid;
begin
  select id into v_uni from public.universities where slug = 'adaptivelearn-demo';
  if v_uni is null then
    insert into public.universities
      (name, slug, status, official_email, contact_name, contact_email, country, approved_at)
    values
      ('AdaptiveLearn Demo University', 'adaptivelearn-demo', 'active',
       'admin@demo.com', 'Demo Administrator', 'admin@demo.com', 'Nigeria', now())
    returning id into v_uni;
  end if;

  update public.departments set university_id = v_uni where university_id is null;
  update public.courses     set university_id = v_uni where university_id is null;

  update public.topics t
     set university_id = c.university_id
    from public.courses c
   where t.course_id = c.id and t.university_id is null;

  update public.questions q
     set university_id = t.university_id
    from public.topics t
   where q.topic_id = t.id and q.university_id is null;

  update public.enrolments e
     set university_id = c.university_id
    from public.courses c
   where e.course_id = c.id and e.university_id is null;

  update public.attempts a
     set university_id = c.university_id
    from public.courses c
   where a.course_id = c.id and a.university_id is null;

  -- Give every existing account a membership matching its legacy role.
  insert into public.university_memberships (user_id, university_id, role, status, department_id, matric_no)
  select p.id,
         v_uni,
         case p.role
           when 'admin' then 'university_admin'::public.membership_role
           when 'lecturer' then 'lecturer'::public.membership_role
           else 'student'::public.membership_role
         end,
         'active',
         p.department_id,
         p.matric_no
    from public.profiles p
   where not exists (select 1 from public.university_memberships m where m.user_id = p.id)
  on conflict (user_id, university_id) do nothing;

  -- Existing "admin" accounts also get platform controls for the demo.
  update public.profiles set is_platform_admin = true where role = 'admin';
end $mig$;

-- ---------------------------------------------------------------------
-- Enforce tenant membership on all tenant-owned rows
-- ---------------------------------------------------------------------
alter table public.departments alter column university_id set not null;
alter table public.courses     alter column university_id set not null;
alter table public.topics      alter column university_id set not null;
alter table public.enrolments  alter column university_id set not null;
alter table public.questions   alter column university_id set not null;

-- Replace the old global unique constraints with tenant-scoped ones.
alter table public.departments drop constraint if exists departments_name_key;
alter table public.courses     drop constraint if exists courses_code_key;

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'departments_university_name_key') then
    alter table public.departments add constraint departments_university_name_key unique (university_id, name);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'courses_university_code_key') then
    alter table public.courses add constraint courses_university_code_key unique (university_id, code);
  end if;
end $$;

create index if not exists idx_departments_university on public.departments(university_id);
create index if not exists idx_courses_university     on public.courses(university_id);
create index if not exists idx_topics_university      on public.topics(university_id);
create index if not exists idx_enrolments_university  on public.enrolments(university_id);
create index if not exists idx_questions_university   on public.questions(university_id);
create index if not exists idx_attempts_university    on public.attempts(university_id);

-- ---------------------------------------------------------------------
-- Keep denormalised university_id columns correct on every write.
-- ---------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as
$$ begin new.updated_at = now(); return new; end $$;

drop trigger if exists trg_universities_touch on public.universities;
create trigger trg_universities_touch before update on public.universities
for each row execute function public.touch_updated_at();

drop trigger if exists trg_memberships_touch on public.university_memberships;
create trigger trg_memberships_touch before update on public.university_memberships
for each row execute function public.touch_updated_at();

create or replace function public.set_course_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  -- Always derive the tenant from the parent row. This makes it impossible to
  -- attach a course to another university's department by guessing a UUID.
  select university_id into new.university_id from public.departments where id = new.department_id;
  return new;
end $$;

drop trigger if exists trg_course_university on public.courses;
create trigger trg_course_university before insert or update of department_id, university_id on public.courses
for each row execute function public.set_course_university();

create or replace function public.set_topic_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.courses where id = new.course_id;
  return new;
end $$;

drop trigger if exists trg_topic_university on public.topics;
create trigger trg_topic_university before insert or update of course_id, university_id on public.topics
for each row execute function public.set_topic_university();

create or replace function public.set_question_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.topics where id = new.topic_id;
  return new;
end $$;

drop trigger if exists trg_question_university on public.questions;
create trigger trg_question_university before insert or update of topic_id, university_id on public.questions
for each row execute function public.set_question_university();

create or replace function public.set_enrolment_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.courses where id = new.course_id;
  return new;
end $$;

drop trigger if exists trg_enrolment_university on public.enrolments;
create trigger trg_enrolment_university before insert or update of course_id, university_id on public.enrolments
for each row execute function public.set_enrolment_university();

create or replace function public.set_attempt_university()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  if new.course_id is not null then
    select university_id into new.university_id from public.courses where id = new.course_id;
  elsif new.topic_id is not null then
    select university_id into new.university_id from public.topics where id = new.topic_id;
  end if;
  return new;
end $$;

drop trigger if exists trg_attempt_university on public.attempts;
create trigger trg_attempt_university before insert on public.attempts
for each row execute function public.set_attempt_university();

-- ---------------------------------------------------------------------
-- Tenant helper functions (security definer, used by RLS)
-- ---------------------------------------------------------------------
create or replace function public.is_platform_admin()
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.profiles where id = auth.uid() and is_platform_admin) $$;

create or replace function public.current_membership()
returns public.university_memberships
language sql security definer stable set search_path = public as
$$
  select m.*
  from public.university_memberships m
  join public.universities u on u.id = m.university_id
  where m.user_id = auth.uid()
    and m.status = 'active'
    and u.status = 'active'
  order by m.created_at
  limit 1
$$;

create or replace function public.current_university_id()
returns uuid language sql security definer stable set search_path = public as
$$ select (public.current_membership()).university_id $$;

create or replace function public.current_membership_role()
returns public.membership_role language sql security definer stable set search_path = public as
$$ select (public.current_membership()).role $$;

create or replace function public.has_university_access()
returns boolean language sql security definer stable set search_path = public as
$$ select public.current_university_id() is not null $$;

create or replace function public.is_university_admin()
returns boolean language sql security definer stable set search_path = public as
$$ select public.current_membership_role() = 'university_admin'::public.membership_role $$;

create or replace function public.is_admin()
returns boolean language sql security definer stable set search_path = public as
$$ select public.is_platform_admin() or public.is_university_admin() $$;

create or replace function public.is_lecturer()
returns boolean language sql security definer stable set search_path = public as
$$ select public.current_membership_role() in ('lecturer'::public.membership_role, 'university_admin'::public.membership_role) $$;

create or replace function public.shares_university(p_user uuid)
returns boolean language sql security definer stable set search_path = public as
$$
  select exists (
    select 1
    from public.university_memberships me
    join public.university_memberships them on them.university_id = me.university_id
    where me.user_id = auth.uid()
      and me.status = 'active'
      and them.user_id = p_user
      and them.status = 'active'
      and (
        me.role in ('lecturer'::public.membership_role, 'university_admin'::public.membership_role)
        or them.role in ('lecturer'::public.membership_role, 'university_admin'::public.membership_role)
      )
  )
$$;

create or replace function public.owns_course(p_course_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$
  select public.is_platform_admin()
      or exists (
        select 1
        from public.courses c
        join public.university_memberships m
          on m.user_id = auth.uid() and m.status = 'active' and m.university_id = c.university_id
        where c.id = p_course_id
          and (
            m.role = 'university_admin'::public.membership_role
            or (m.role = 'lecturer'::public.membership_role and c.lecturer_id = auth.uid())
          )
      )
$$;

create or replace function public.owns_topic(p_topic_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.topics t where t.id = p_topic_id and public.owns_course(t.course_id)) $$;

create or replace function public.is_enrolled(p_course_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$
  select exists (
    select 1
    from public.enrolments e
    join public.courses c on c.id = e.course_id
    where e.course_id = p_course_id
      and e.student_id = auth.uid()
      and c.university_id = public.current_university_id()
  )
$$;

grant execute on function
  public.is_platform_admin(), public.current_membership(), public.current_university_id(),
  public.current_membership_role(), public.has_university_access(), public.is_university_admin(),
  public.is_admin(), public.is_lecturer(), public.shares_university(uuid),
  public.owns_course(uuid), public.owns_topic(uuid), public.is_enrolled(uuid)
to authenticated;

-- ---------------------------------------------------------------------
-- Protect identity columns. Tenant roles live in university_memberships;
-- a normal user may never grant themselves platform administration.
-- ---------------------------------------------------------------------
create or replace function public.protect_profile_columns()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  if auth.uid() is not null and not public.is_platform_admin() then
    new.role              := old.role;
    new.email             := old.email;
    new.is_platform_admin := old.is_platform_admin;
  end if;
  return new;
end $$;

drop trigger if exists trg_protect_profile on public.profiles;
create trigger trg_protect_profile before update on public.profiles
for each row execute function public.protect_profile_columns();

-- ---------------------------------------------------------------------
-- Replace all RLS policies with tenant-aware versions
-- ---------------------------------------------------------------------
alter table public.universities             enable row level security;
alter table public.university_memberships   enable row level security;
alter table public.invitations              enable row level security;
alter table public.departments              enable row level security;
alter table public.profiles                 enable row level security;
alter table public.courses                  enable row level security;
alter table public.topics                   enable row level security;
alter table public.enrolments               enable row level security;
alter table public.questions                enable row level security;
alter table public.attempts                 enable row level security;

-- Universities: platform admins see all; members see their own tenant.
drop policy if exists universities_select on public.universities;
create policy universities_select on public.universities for select to authenticated
  using (public.is_platform_admin() or id = public.current_university_id());

-- Memberships: self, university admin of the same tenant, platform admin.
drop policy if exists memberships_select on public.university_memberships;
create policy memberships_select on public.university_memberships for select to authenticated
  using (
    user_id = auth.uid()
    or public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

-- Invitations: university admins manage their own; platform admins all.
drop policy if exists invitations_select on public.invitations;
create policy invitations_select on public.invitations for select to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

-- Departments.
drop policy if exists dept_read  on public.departments;
drop policy if exists dept_admin on public.departments;
drop policy if exists departments_select on public.departments;
drop policy if exists departments_manage on public.departments;
create policy departments_select on public.departments for select to authenticated
  using (public.is_platform_admin() or university_id = public.current_university_id());
create policy departments_manage on public.departments for all to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  )
  with check (
    public.is_platform_admin()
    or (public.is_university_admin() and university_id = public.current_university_id())
  );

-- Profiles.
drop policy if exists profiles_self_read    on public.profiles;
drop policy if exists profiles_staff_read   on public.profiles;
drop policy if exists profiles_admin_read   on public.profiles;
drop policy if exists profiles_self_update  on public.profiles;
drop policy if exists profiles_admin_update on public.profiles;
drop policy if exists profiles_select       on public.profiles;
drop policy if exists profiles_self_update  on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_platform_admin() or public.shares_university(id));
create policy profiles_self_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (
    public.is_platform_admin()
    or (public.is_university_admin() and public.shares_university(id))
  )
  with check (
    public.is_platform_admin()
    or (public.is_university_admin() and public.shares_university(id))
  );

-- Courses. Students may only see courses owned by a lecturer in their
-- university; tenant administrators see every course in their tenant.
drop policy if exists courses_read   on public.courses;
drop policy if exists courses_insert on public.courses;
drop policy if exists courses_update on public.courses;
drop policy if exists courses_delete on public.courses;
create policy courses_read on public.courses for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.is_university_admin()
        or lecturer_id = auth.uid()
        or (lecturer_id is not null and public.current_membership_role() = 'student')
      )
    )
  );
create policy courses_insert on public.courses for insert to authenticated
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.is_university_admin()
        or (public.current_membership_role() = 'lecturer' and lecturer_id = auth.uid())
      )
    )
  );
create policy courses_update on public.courses for update to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or (lecturer_id = auth.uid() and public.current_membership_role() = 'lecturer'))
    )
  )
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or (lecturer_id = auth.uid() and public.current_membership_role() = 'lecturer'))
    )
  );
create policy courses_delete on public.courses for delete to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or (lecturer_id = auth.uid() and public.current_membership_role() = 'lecturer'))
    )
  );

-- Topics. "Not taught" is invisible to students.
drop policy if exists topics_manage       on public.topics;
drop policy if exists topics_student_read on public.topics;
drop policy if exists topics_select       on public.topics;
create policy topics_select on public.topics for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.is_university_admin()
        or public.owns_course(course_id)
        or (status in ('current', 'taught') and public.is_enrolled(course_id))
      )
    )
  );
create policy topics_manage on public.topics for all to authenticated
  using (
    public.is_platform_admin()
    or (university_id = public.current_university_id() and (public.is_university_admin() or public.owns_course(course_id)))
  )
  with check (
    public.is_platform_admin()
    or (university_id = public.current_university_id() and (public.is_university_admin() or public.owns_course(course_id)))
  );

-- Enrolments. A student may only join a lecturer-owned course in their
-- own university; orphan courses (no lecturer) cannot be joined.
drop policy if exists enrol_read   on public.enrolments;
drop policy if exists enrol_insert on public.enrolments;
drop policy if exists enrol_delete on public.enrolments;
drop policy if exists enrolments_select on public.enrolments;
drop policy if exists enrolments_insert on public.enrolments;
drop policy if exists enrolments_delete on public.enrolments;
create policy enrolments_select on public.enrolments for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (student_id = auth.uid() or public.is_university_admin() or public.owns_course(course_id))
    )
  );
create policy enrolments_insert on public.enrolments for insert to authenticated
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and student_id = auth.uid()
      and public.current_membership_role() = 'student'
      and exists (
        select 1 from public.courses c
        where c.id = course_id
          and c.university_id = public.current_university_id()
          and c.lecturer_id is not null
      )
    )
  );
create policy enrolments_delete on public.enrolments for delete to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (student_id = auth.uid() or public.is_university_admin())
    )
  );

-- Questions: staff only (students use the RPC engine).
drop policy if exists questions_manage on public.questions;
drop policy if exists questions_select on public.questions;
create policy questions_select on public.questions for select to authenticated
  using (
    public.is_platform_admin()
    or (university_id = public.current_university_id() and (public.is_university_admin() or public.owns_topic(topic_id)))
  );
create policy questions_manage on public.questions for all to authenticated
  using (
    public.is_platform_admin()
    or (university_id = public.current_university_id() and (public.is_university_admin() or public.owns_topic(topic_id)))
  )
  with check (
    public.is_platform_admin()
    or (university_id = public.current_university_id() and (public.is_university_admin() or public.owns_topic(topic_id)))
  );

-- Attempts: append-only; written only by submit_answer().
drop policy if exists attempts_read on public.attempts;
drop policy if exists attempts_select on public.attempts;
create policy attempts_select on public.attempts for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (student_id = auth.uid() or public.is_university_admin() or public.owns_course(course_id))
    )
  );

revoke all on public.attempts from anon;
revoke insert, update, delete on public.attempts from authenticated;
revoke insert, update, delete on public.universities, public.university_memberships, public.invitations from anon, authenticated;
grant select on public.universities, public.university_memberships, public.invitations to authenticated;

-- ---------------------------------------------------------------------
-- Universal tenant boundary inside the adaptive engine
-- ---------------------------------------------------------------------
-- Re-scope the recent-window statistics to the signed-in user's tenant so a
-- future membership change can never mix two universities' attempt history.
create or replace function public.recent_topic_stats(p_student uuid)
returns table (topic_id uuid, n int, k int)
language sql security definer stable set search_path = public as
$$
  select r.tid, count(*)::int, (count(*) filter (where r.ok))::int
  from (
    select a.topic_id as tid, a.is_correct as ok,
           row_number() over (partition by a.topic_id order by a.created_at desc) as rn
    from public.attempts a
    where a.student_id = p_student
      and a.topic_id is not null
      and a.university_id = public.current_university_id()
  ) r
  where r.rn <= 20
  group by r.tid
$$;
revoke execute on function public.recent_topic_stats(uuid) from public, anon, authenticated;

-- Tenant-scoped dashboard headline numbers.
create or replace function public.my_stats()
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_total int; v_correct int; v_today int; v_streak int := 0;
  v_day date; v_last date;
begin
  if v_uni is null then
    return jsonb_build_object(
      'total_attempts', 0, 'correct', 0, 'accuracy', null,
      'today_attempts', 0, 'streak_days', 0
    );
  end if;

  select count(*), count(*) filter (where is_correct) into v_total, v_correct
  from public.attempts
  where student_id = auth.uid() and university_id = v_uni;

  select count(*) into v_today from public.attempts
  where student_id = auth.uid() and university_id = v_uni
    and attempt_date = public.app_today();

  select max(attempt_date) into v_last from public.attempts
  where student_id = auth.uid() and university_id = v_uni;

  if v_last is not null and v_last >= public.app_today() - 1 then
    v_day := v_last;
    while exists (
      select 1 from public.attempts
      where student_id = auth.uid() and university_id = v_uni and attempt_date = v_day
    ) loop
      v_streak := v_streak + 1;
      v_day := v_day - 1;
    end loop;
  end if;

  return jsonb_build_object(
    'total_attempts', v_total,
    'correct', v_correct,
    'accuracy', case when v_total = 0 then null else round(v_correct::numeric / v_total, 4) end,
    'today_attempts', v_today,
    'streak_days', v_streak
  );
end $$;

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

  select q.id as qid, q.correct_index, q.explanation, t.id as tid, t.status, c.id as cid, c.university_id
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
    'is_correct',    v_correct,
    'score_delta',   case when v_correct then 1 else 0 end,
    'correct_index', rec.correct_index,
    'explanation',   rec.explanation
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
    and (p_course_id is null or c.id = p_course_id)
  order by c.code, t.position, t.title
$$;

revoke execute on function public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int)
  from public, anon;
grant execute on function public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int)
  to authenticated;

-- ---------------------------------------------------------------------
-- Public university application (called by anon from /register-university)
-- ---------------------------------------------------------------------
create or replace function public.register_university(
  p_name text,
  p_official_email text default null,
  p_contact_name text default null,
  p_contact_email text default null,
  p_phone text default null,
  p_country text default null,
  p_website text default null
)
returns text
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_slug text;
  v_id uuid;
begin
  if coalesce(trim(p_name), '') = '' then
    raise exception 'University name is required.';
  end if;
  if coalesce(trim(p_contact_email), '') = '' and coalesce(trim(p_official_email), '') = '' then
    raise exception 'A contact e-mail address is required.';
  end if;

  v_slug := lower(regexp_replace(trim(p_name), '[^a-zA-Z0-9]+', '-', 'g'));
  v_slug := trim(both '-' from v_slug);
  if v_slug = '' then v_slug := 'university'; end if;
  v_slug := v_slug || '-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 6);

  insert into public.universities
    (name, slug, status, official_email, contact_name, contact_email, phone, country, website)
  values
    (trim(p_name), v_slug, 'pending', nullif(trim(p_official_email), ''), nullif(trim(p_contact_name), ''),
     coalesce(nullif(trim(p_contact_email), ''), nullif(trim(p_official_email), '')),
     nullif(trim(p_phone), ''), nullif(trim(p_country), ''), nullif(trim(p_website), ''))
  returning id into v_id;

  return v_id::text;
end $$;

-- ---------------------------------------------------------------------
-- Platform administration RPCs
-- ---------------------------------------------------------------------
create or replace function public.generate_invite_code(p_role public.membership_role)
returns text language plpgsql volatile set search_path = public as
$$
declare
  v_prefix text;
  v_body text;
begin
  v_prefix := case p_role
    when 'university_admin' then 'ADM'
    when 'lecturer' then 'LEC'
    else 'STU'
  end;
  v_body := upper(substr(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 1, 12));
  return v_prefix || '-' || substr(v_body, 1, 4) || '-' || substr(v_body, 5, 4) || '-' || substr(v_body, 9, 4);
end $$;

create or replace function public.approve_university(p_university_id uuid, p_admin_email text default null)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni public.universities;
  v_email text;
  v_code text;
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can approve universities.';
  end if;

  select * into v_uni from public.universities where id = p_university_id for update;
  if not found then
    raise exception 'University not found.';
  end if;

  update public.universities
     set status = 'active', approved_at = coalesce(approved_at, now()), rejection_reason = null
   where id = p_university_id;

  v_email := lower(trim(coalesce(nullif(trim(p_admin_email), ''), v_uni.contact_email, v_uni.official_email)));
  if v_email is null or v_email = '' then
    raise exception 'An administrator e-mail address is required.';
  end if;

  v_code := public.generate_invite_code('university_admin');

  insert into public.invitations
    (university_id, email, role, code_hash, code_prefix, label, max_uses, expires_at, created_by)
  values
    (v_uni.id, v_email, 'university_admin',
     encode(sha256(convert_to(lower(v_code), 'UTF8')), 'hex'), substr(v_code, 1, 7),
     'University administrator invitation', 1, now() + interval '14 days', auth.uid());

  return jsonb_build_object(
    'university_id', v_uni.id,
    'name', v_uni.name,
    'email', v_email,
    'role', 'university_admin',
    'code', v_code,
    'expires_at', now() + interval '14 days'
  );
end $$;

create or replace function public.reject_university(p_university_id uuid, p_reason text default null)
returns void language plpgsql security definer volatile set search_path = public as
$$
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can reject universities.';
  end if;
  update public.universities
     set status = 'rejected', rejection_reason = nullif(trim(p_reason), '')
   where id = p_university_id;
end $$;

create or replace function public.suspend_university(p_university_id uuid)
returns void language plpgsql security definer volatile set search_path = public as
$$
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can suspend universities.';
  end if;
  update public.universities set status = 'suspended' where id = p_university_id;
end $$;

create or replace function public.reactivate_university(p_university_id uuid)
returns void language plpgsql security definer volatile set search_path = public as
$$
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can reactivate universities.';
  end if;
  update public.universities
     set status = 'active', approved_at = coalesce(approved_at, now()), rejection_reason = null
   where id = p_university_id;
end $$;

create or replace function public.platform_stats()
returns jsonb language plpgsql security definer stable set search_path = public as
$$
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can view platform statistics.';
  end if;
  return (
    select jsonb_build_object(
      'universities', (select count(*) from public.universities),
      'pending',      (select count(*) from public.universities where status = 'pending'),
      'active',       (select count(*) from public.universities where status = 'active'),
      'suspended',    (select count(*) from public.universities where status = 'suspended'),
      'rejected',     (select count(*) from public.universities where status = 'rejected'),
      'members',      (select count(*) from public.university_memberships where status = 'active'),
      'students',     (select count(*) from public.university_memberships where status = 'active' and role = 'student'),
      'lecturers',    (select count(*) from public.university_memberships where status = 'active' and role = 'lecturer'),
      'admins',       (select count(*) from public.university_memberships where status = 'active' and role = 'university_admin')
    )
  );
end $$;

-- ---------------------------------------------------------------------
-- University administration RPCs
-- ---------------------------------------------------------------------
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
  v_course uuid := nullif(p_payload->>'course_id', '')::uuid;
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

  if v_department is not null and not exists (
    select 1 from public.departments where id = v_department and university_id = v_uni
  ) then
    raise exception 'That department does not belong to your university.';
  end if;
  if v_course is not null and not exists (
    select 1 from public.courses where id = v_course and university_id = v_uni
  ) then
    raise exception 'That course does not belong to your university.';
  end if;

  v_code := public.generate_invite_code(v_role);

  insert into public.invitations
    (university_id, email, role, code_hash, code_prefix, label, department_id, course_id,
     max_uses, expires_at, created_by)
  values
    (v_uni, v_email, v_role, encode(sha256(convert_to(lower(v_code), 'UTF8')), 'hex'), substr(v_code, 1, 7),
     v_label, v_department, v_course, v_max, now() + make_interval(days => v_days), auth.uid())
  returning id into v_id;

  return jsonb_build_object(
    'id', v_id,
    'code', v_code,
    'email', v_email,
    'role', v_role,
    'label', v_label,
    'max_uses', v_max,
    'expires_at', now() + make_interval(days => v_days)
  );
end $$;

create or replace function public.revoke_invitation(p_invitation_id uuid)
returns void language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid;
begin
  select university_id into v_uni from public.invitations where id = p_invitation_id;
  if v_uni is null then
    raise exception 'Invitation not found.';
  end if;
  if not (public.is_platform_admin() or (public.is_university_admin() and v_uni = public.current_university_id())) then
    raise exception 'Not authorised to revoke this invitation.';
  end if;
  update public.invitations set revoked_at = now() where id = p_invitation_id and revoked_at is null;
end $$;

create or replace function public.redeem_invitation(p_code text)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_hash text;
  v_inv public.invitations;
  v_uni public.universities;
  v_uid uuid := auth.uid();
  v_email text;
  v_existing public.university_memberships;
  v_membership public.university_memberships;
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

  select lower(email) into v_email from public.profiles where id = v_uid;
  v_email := coalesce(v_email, lower(auth.jwt() ->> 'email'));
  if v_inv.email is not null and lower(v_inv.email) <> v_email then
    raise exception 'This invitation was issued to a different e-mail address.';
  end if;

  -- v1 allows one active membership per user, but a removed membership row
  -- still exists. Find any active membership in another tenant (must be
  -- blocked) and any membership in this tenant (can be revived).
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
    -- Reviving a removed/suspended member takes the invited role. An active
    -- member is never demoted by a lower-privilege code.
    update public.university_memberships
       set role = case
             when v_existing.status <> 'active' then v_inv.role
             when v_existing.role = 'university_admin' then 'university_admin'::public.membership_role
             when v_inv.role = 'university_admin' then 'university_admin'::public.membership_role
             when v_existing.role = 'lecturer' then 'lecturer'::public.membership_role
             else v_inv.role
           end,
           status = 'active',
           department_id = coalesce(v_inv.department_id, department_id)
     where id = v_existing.id
     returning * into v_membership;
  else
    insert into public.university_memberships
      (user_id, university_id, role, status, department_id, matric_no)
    values
      (v_uid, v_inv.university_id, v_inv.role, 'active', v_inv.department_id,
       (select nullif(matric_no, '') from public.profiles where id = v_uid))
    returning * into v_membership;
  end if;

  -- A course-restricted invitation also links the member to that course:
  -- students are enrolled, and a lecturer is assigned as the course owner.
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

  if v_inv.department_id is not null then
    update public.profiles set department_id = v_inv.department_id where id = v_uid;
  end if;

  update public.invitations set uses = uses + 1 where id = v_inv.id;

  return jsonb_build_object(
    'university_id', v_uni.id,
    'university_name', v_uni.name,
    'role', v_membership.role,
    'membership_id', v_membership.id
  );
end $$;

create or replace function public.university_members()
returns table (
  user_id uuid, email text, full_name text, matric_no text,
  role public.membership_role, status public.membership_status,
  department_id uuid, joined_at timestamptz
)
language sql security definer stable set search_path = public as
$$
  select m.user_id, p.email, p.full_name, coalesce(m.matric_no, p.matric_no),
         m.role, m.status, m.department_id, m.created_at
  from public.university_memberships m
  join public.profiles p on p.id = m.user_id
  where m.university_id = public.current_university_id()
    and (public.is_university_admin() or public.is_platform_admin())
  order by m.role, p.full_name
$$;

create or replace function public.set_member_role(p_user_id uuid, p_role public.membership_role)
returns void language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_member public.university_memberships;
  v_admins int;
begin
  if not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can change member roles.';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'You cannot change your own role.';
  end if;

  select * into v_member
    from public.university_memberships
   where user_id = p_user_id and university_id = v_uni
   limit 1;
  if not found then
    raise exception 'Member not found in your university.';
  end if;

  if v_member.role = 'university_admin' and p_role <> 'university_admin' then
    select count(*) into v_admins
      from public.university_memberships
     where university_id = v_uni and role = 'university_admin' and status = 'active';
    if v_admins <= 1 then
      raise exception 'Your university must keep at least one active administrator.';
    end if;
  end if;

  update public.university_memberships set role = p_role where id = v_member.id;
end $$;

create or replace function public.remove_member(p_user_id uuid)
returns void language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_member public.university_memberships;
  v_admins int;
begin
  if not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can remove members.';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'You cannot remove your own membership.';
  end if;

  select * into v_member
    from public.university_memberships
   where user_id = p_user_id and university_id = v_uni
   limit 1;
  if not found then
    raise exception 'Member not found in your university.';
  end if;

  if v_member.role = 'university_admin' then
    select count(*) into v_admins
      from public.university_memberships
     where university_id = v_uni and role = 'university_admin' and status = 'active';
    if v_admins <= 1 then
      raise exception 'Your university must keep at least one active administrator.';
    end if;
  end if;

  update public.university_memberships set status = 'removed' where id = v_member.id;
end $$;

-- ---------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------
revoke execute on function public.register_university(text, text, text, text, text, text, text) from public;
grant execute on function public.register_university(text, text, text, text, text, text, text) to anon, authenticated;

revoke execute on function
  public.approve_university(uuid, text), public.reject_university(uuid, text),
  public.suspend_university(uuid), public.reactivate_university(uuid),
  public.platform_stats(), public.create_invitation(jsonb), public.revoke_invitation(uuid),
  public.redeem_invitation(text), public.university_members(), public.set_member_role(uuid, public.membership_role),
  public.remove_member(uuid), public.generate_invite_code(public.membership_role)
from public, anon;

grant execute on function
  public.approve_university(uuid, text), public.reject_university(uuid, text),
  public.suspend_university(uuid), public.reactivate_university(uuid),
  public.platform_stats(), public.create_invitation(jsonb), public.revoke_invitation(uuid),
  public.redeem_invitation(text), public.university_members(), public.set_member_role(uuid, public.membership_role),
  public.remove_member(uuid)
to authenticated;

-- ---------------------------------------------------------------------
-- Verification (inspect the result)
-- ---------------------------------------------------------------------
select 'universities' as check, count(*) from public.universities
union all select 'memberships', count(*) from public.university_memberships
union all select 'invitations', count(*) from public.invitations
union all select 'departments', count(*) from public.departments
union all select 'courses', count(*) from public.courses
union all select 'topics', count(*) from public.topics
union all select 'questions', count(*) from public.questions
union all select 'enrolments', count(*) from public.enrolments
union all select 'attempts', count(*) from public.attempts;
