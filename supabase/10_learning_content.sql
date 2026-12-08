-- =====================================================================
-- 10_learning_content.sql
-- Phase 2: lessons and course materials.
--
-- Run after 09_academic_structure.sql. Safe to run more than once.
--
-- A lesson belongs to a course and may optionally point at a topic. It holds
-- rich text notes and/or an external resource link. Students only see
-- published lessons in published courses they are enrolled in; staff manage
-- lessons for courses they own (tenant administrators for any course in their
-- university).
-- =====================================================================

create table if not exists public.lessons (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  course_id     uuid not null references public.courses(id) on delete cascade,
  topic_id      uuid references public.topics(id) on delete set null,
  title         text not null,
  notes         text not null default '',
  resource_url  text,
  position      int not null default 0,
  is_published  boolean not null default false,
  created_by    uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index if not exists idx_lessons_course     on public.lessons(course_id, position);
create index if not exists idx_lessons_university on public.lessons(university_id);
create index if not exists idx_lessons_topic      on public.lessons(topic_id);

create or replace function public.set_lesson_scope()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.courses where id = new.course_id;
  if new.university_id is null then
    raise exception 'That course does not exist.';
  end if;
  if new.topic_id is not null and not exists (
    select 1 from public.topics where id = new.topic_id and course_id = new.course_id
  ) then
    raise exception 'That topic does not belong to the selected course.';
  end if;
  return new;
end $$;

drop trigger if exists trg_lessons_scope on public.lessons;
create trigger trg_lessons_scope
  before insert or update of course_id, topic_id on public.lessons
  for each row execute function public.set_lesson_scope();

drop trigger if exists trg_lessons_touch on public.lessons;
create trigger trg_lessons_touch before update on public.lessons
for each row execute function public.touch_updated_at();

alter table public.lessons enable row level security;
grant select, insert, update, delete on public.lessons to authenticated;

drop policy if exists lessons_select on public.lessons;
create policy lessons_select on public.lessons for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.is_university_admin()
        or public.owns_course(course_id)
        or (
          is_published
          and public.current_membership_role() = 'student'
          and public.is_enrolled(course_id)
          and exists (
            select 1 from public.courses c
             where c.id = course_id and c.is_published
          )
        )
      )
    )
  );

drop policy if exists lessons_manage on public.lessons;
create policy lessons_manage on public.lessons for all to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or public.owns_course(course_id))
    )
  )
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (public.is_university_admin() or public.owns_course(course_id))
    )
  );

grant select, insert, update, delete on public.lessons to authenticated;

-- Verification
select 'lessons' as check, count(*) from public.lessons;
