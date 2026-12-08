-- =====================================================================
-- 01_schema.sql
-- Adaptive Learning and Assessment System - database structure
-- Run this file FIRST in Supabase -> SQL Editor.
--
-- Domain model (Chapter 3):
--   departments -> courses -> topics (status) -> questions
--   profiles (student / lecturer / admin) -> enrolments -> attempts
-- =====================================================================

create extension if not exists "pgcrypto";

-- ---------- Enumerated types ----------
do $$ begin
  create type public.user_role as enum ('student', 'lecturer', 'admin');
exception when duplicate_object then null; end $$;

do $$ begin
  -- The three-state teaching status controlled by the lecturer
  create type public.topic_status as enum ('not_taught', 'current', 'taught');
exception when duplicate_object then null; end $$;

-- ---------- Helper: "today" in Nigerian time ----------
create or replace function public.app_today()
returns date language sql stable as
$$ select (now() at time zone 'Africa/Lagos')::date $$;

-- ---------- Departments ----------
create table if not exists public.departments (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique,
  created_at timestamptz not null default now()
);

-- ---------- Profiles (one row per auth user) ----------
create table if not exists public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  email         text,
  full_name     text not null default '',
  matric_no     text,
  role          public.user_role not null default 'student',
  department_id uuid references public.departments(id) on delete set null,
  level         int check (level in (100, 200, 300, 400, 500)),
  created_at    timestamptz not null default now()
);

-- ---------- Courses ----------
create table if not exists public.courses (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  title         text not null,
  department_id uuid not null references public.departments(id) on delete restrict,
  level         int  not null check (level in (100, 200, 300, 400, 500)),
  semester      text not null check (semester in ('First', 'Second')),
  lecturer_id   uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);

-- ---------- Topics (carry the teaching status) ----------
create table if not exists public.topics (
  id         uuid primary key default gen_random_uuid(),
  course_id  uuid not null references public.courses(id) on delete cascade,
  title      text not null,
  position   int  not null default 0,
  status     public.topic_status not null default 'not_taught',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- Student enrolments ----------
create table if not exists public.enrolments (
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_id  uuid not null references public.courses(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (student_id, course_id)
);

-- ---------- Question bank (single-answer MCQ, 4 options) ----------
create table if not exists public.questions (
  id            uuid primary key default gen_random_uuid(),
  topic_id      uuid not null references public.topics(id) on delete cascade,
  text          text not null,
  options       text[] not null check (array_length(options, 1) = 4),
  correct_index int  not null check (correct_index between 0 and 3),
  explanation   text not null default '',
  created_by    uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);

-- ---------- Attempts (APPEND-ONLY performance history) ----------
create table if not exists public.attempts (
  id             uuid primary key default gen_random_uuid(),
  student_id     uuid not null references public.profiles(id) on delete cascade,
  question_id    uuid references public.questions(id) on delete set null,
  topic_id       uuid references public.topics(id)    on delete set null,
  course_id      uuid references public.courses(id)   on delete set null,
  selected_index int  not null check (selected_index between 0 and 3),
  is_correct     boolean not null,
  attempt_date   date not null default public.app_today(),
  created_at     timestamptz not null default now()
);

-- ---------- Indexes ----------
create index if not exists idx_courses_lecturer    on public.courses(lecturer_id);
create index if not exists idx_topics_course       on public.topics(course_id);
create index if not exists idx_questions_topic     on public.questions(topic_id);
create index if not exists idx_enrolments_course   on public.enrolments(course_id);
create index if not exists idx_attempts_student    on public.attempts(student_id, created_at desc);
create index if not exists idx_attempts_topic      on public.attempts(topic_id);
create index if not exists idx_attempts_question   on public.attempts(question_id);

-- ---------- updated_at trigger for topics ----------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as
$$ begin new.updated_at = now(); return new; end $$;

drop trigger if exists trg_topics_touch on public.topics;
create trigger trg_topics_touch before update on public.topics
for each row execute function public.touch_updated_at();

-- ---------- Auto-create a profile when someone signs up ----------
-- Everyone who registers through the app is a STUDENT. Lecturer/admin roles
-- can only be granted by an administrator (security requirement, Table 3.10).
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  insert into public.profiles (id, email, full_name, matric_no, level, department_id)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    nullif(new.raw_user_meta_data ->> 'matric_no', ''),
    nullif(new.raw_user_meta_data ->> 'level', '')::int,
    nullif(new.raw_user_meta_data ->> 'department_id', '')::uuid
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

-- Back-fill profiles for any users that already exist
insert into public.profiles (id, email)
select u.id, u.email from auth.users u
on conflict (id) do nothing;
