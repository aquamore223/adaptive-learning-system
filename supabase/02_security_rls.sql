-- =====================================================================
-- 02_security_rls.sql
-- Role-based access control using Postgres Row Level Security (RLS).
-- Run this SECOND (after 01_schema.sql).
-- =====================================================================

-- ---------- Role / ownership helper functions ----------
create or replace function public.is_admin()
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') $$;

create or replace function public.is_lecturer()
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.profiles where id = auth.uid() and role in ('lecturer', 'admin')) $$;

create or replace function public.owns_course(p_course_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$ select public.is_admin()
      or exists (select 1 from public.courses c where c.id = p_course_id and c.lecturer_id = auth.uid()) $$;

create or replace function public.owns_topic(p_topic_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.topics t where t.id = p_topic_id and public.owns_course(t.course_id)) $$;

create or replace function public.is_enrolled(p_course_id uuid)
returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from public.enrolments e where e.course_id = p_course_id and e.student_id = auth.uid()) $$;

grant execute on function public.is_admin(), public.is_lecturer(), public.owns_course(uuid),
  public.owns_topic(uuid), public.is_enrolled(uuid) to authenticated;

-- ---------- Stop non-admins from changing their own role ----------
create or replace function public.protect_profile_columns()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  -- auth.uid() is NULL when you run SQL in the dashboard, so admins using the
  -- SQL editor can still promote users.
  if auth.uid() is not null and not public.is_admin() then
    new.role  := old.role;
    new.email := old.email;
  end if;
  return new;
end $$;

drop trigger if exists trg_protect_profile on public.profiles;
create trigger trg_protect_profile before update on public.profiles
for each row execute function public.protect_profile_columns();

-- ---------- Enable RLS everywhere ----------
alter table public.departments enable row level security;
alter table public.profiles    enable row level security;
alter table public.courses     enable row level security;
alter table public.topics      enable row level security;
alter table public.enrolments  enable row level security;
alter table public.questions   enable row level security;
alter table public.attempts    enable row level security;

-- ---------- Departments ----------
drop policy if exists dept_read  on public.departments;
drop policy if exists dept_admin on public.departments;
create policy dept_read  on public.departments for select to anon, authenticated using (true);
create policy dept_admin on public.departments for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- Profiles ----------
drop policy if exists profiles_self_read    on public.profiles;
drop policy if exists profiles_staff_read   on public.profiles;
drop policy if exists profiles_admin_read   on public.profiles;
drop policy if exists profiles_self_update  on public.profiles;
drop policy if exists profiles_admin_update on public.profiles;
create policy profiles_self_read   on public.profiles for select to authenticated using (id = auth.uid());
create policy profiles_staff_read  on public.profiles for select to authenticated using (role in ('lecturer', 'admin'));
create policy profiles_admin_read  on public.profiles for select to authenticated using (public.is_admin());
create policy profiles_self_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
create policy profiles_admin_update on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- Courses ----------
drop policy if exists courses_read   on public.courses;
drop policy if exists courses_insert on public.courses;
drop policy if exists courses_update on public.courses;
drop policy if exists courses_delete on public.courses;
create policy courses_read   on public.courses for select to authenticated using (true);
create policy courses_insert on public.courses for insert to authenticated
  with check (public.is_admin() or (public.is_lecturer() and lecturer_id = auth.uid()));
create policy courses_update on public.courses for update to authenticated
  using (public.owns_course(id)) with check (public.is_admin() or lecturer_id = auth.uid());
create policy courses_delete on public.courses for delete to authenticated using (public.owns_course(id));

-- ---------- Topics ----------
-- Students can only SEE topics that are released (Current / Taught) in courses
-- they are enrolled in. "Not Taught" topics are invisible to them.
drop policy if exists topics_manage       on public.topics;
drop policy if exists topics_student_read on public.topics;
create policy topics_manage on public.topics for all to authenticated
  using (public.owns_course(course_id)) with check (public.owns_course(course_id));
create policy topics_student_read on public.topics for select to authenticated
  using (status in ('current', 'taught') and public.is_enrolled(course_id));

-- ---------- Enrolments ----------
drop policy if exists enrol_read   on public.enrolments;
drop policy if exists enrol_insert on public.enrolments;
drop policy if exists enrol_delete on public.enrolments;
create policy enrol_read on public.enrolments for select to authenticated
  using (student_id = auth.uid() or public.is_admin() or public.owns_course(course_id));
create policy enrol_insert on public.enrolments for insert to authenticated
  with check (student_id = auth.uid());
create policy enrol_delete on public.enrolments for delete to authenticated
  using (student_id = auth.uid() or public.is_admin());

-- ---------- Questions ----------
-- Only the owning lecturer / admin can touch the question bank. Students have NO
-- direct access (so they can never read correct answers); they use the
-- get_daily_challenge() and submit_answer() functions instead.
drop policy if exists questions_manage on public.questions;
create policy questions_manage on public.questions for all to authenticated
  using (public.owns_topic(topic_id)) with check (public.owns_topic(topic_id));

-- ---------- Attempts (append-only) ----------
-- Students may only READ their own rows. There is deliberately NO insert,
-- update or delete policy: rows are written only by submit_answer(), and can
-- never be edited or deleted from the app (FR9, "Data integrity").
drop policy if exists attempts_read on public.attempts;
create policy attempts_read on public.attempts for select to authenticated
  using (student_id = auth.uid() or public.is_admin());

revoke all on public.attempts from anon;
revoke insert, update, delete on public.attempts from authenticated;
