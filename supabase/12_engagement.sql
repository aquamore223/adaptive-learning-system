-- =====================================================================
-- 12_engagement.sql
-- Phase 4: notifications, dashboards and seat-limit enforcement.
--
-- Run after 11_assessments.sql. Safe to run more than once.
--
-- Notifications are written by triggers (never by the browser), read only by
-- their recipient, and marked read through security-definer RPCs. Seat limits
-- are enforced by the database the moment a membership becomes active, so a
-- tenant can never exceed the seats the platform has allocated.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid references public.universities(id) on delete cascade,
  recipient_id  uuid not null references public.profiles(id) on delete cascade,
  kind          text not null default 'general',
  title         text not null,
  body          text not null default '',
  link          text,
  dedupe_key    text,
  read_at       timestamptz,
  created_at    timestamptz not null default now()
);

-- A dedupe key keeps a repeated event from notifying the same person twice.
create unique index if not exists idx_notifications_dedupe
  on public.notifications(recipient_id, dedupe_key)
  where dedupe_key is not null;
create index if not exists idx_notifications_recipient
  on public.notifications(recipient_id, created_at desc);
create index if not exists idx_notifications_unread
  on public.notifications(recipient_id)
  where read_at is null;

-- Internal helper. Trigger functions call this; it is not exposed to clients.
create or replace function public.push_notification(
  p_recipient uuid,
  p_kind text,
  p_title text,
  p_body text default '',
  p_link text default null,
  p_dedupe text default null
)
returns uuid
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid;
  v_id uuid;
begin
  if p_recipient is null or coalesce(trim(p_title), '') = '' then
    return null;
  end if;

  select university_id into v_uni
    from public.university_memberships
   where user_id = p_recipient and status = 'active'
   limit 1;

  insert into public.notifications
    (university_id, recipient_id, kind, title, body, link, dedupe_key)
  values
    (v_uni, p_recipient, coalesce(nullif(trim(p_kind), ''), 'general'),
     p_title, coalesce(p_body, ''), p_link, p_dedupe)
  on conflict do nothing
  returning id into v_id;

  return v_id;
end $$;

revoke all on function public.push_notification(uuid, text, text, text, text, text) from public;
do $$ begin
  execute 'revoke all on function public.push_notification(uuid, text, text, text, text, text) from anon, authenticated';
exception when undefined_object then null;
end $$;

-- ---------------------------------------------------------------------
-- Notification writers
-- ---------------------------------------------------------------------

-- A member joined or was reactivated: tell the university's other admins.
create or replace function public.notify_membership_joined()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_admin uuid;
  v_name text;
begin
  if new.status <> 'active' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'active' then
    return new;
  end if;

  select coalesce(full_name, email, 'A new member') into v_name
    from public.profiles where id = new.user_id;

  for v_admin in
    select user_id from public.university_memberships
     where university_id = new.university_id
       and role = 'university_admin'
       and status = 'active'
       and user_id <> new.user_id
  loop
    perform public.push_notification(
      v_admin,
      'member',
      'New ' || replace(new.role::text, '_', ' ') || ' joined',
      v_name || ' is now active in your university.',
      '/admin?tab=members',
      'member:' || new.id
    );
  end loop;

  return new;
end $$;

drop trigger if exists trg_memberships_notify on public.university_memberships;
create trigger trg_memberships_notify
  after insert or update of status on public.university_memberships
  for each row execute function public.notify_membership_joined();

-- University status changed: tell that tenant's administrators.
create or replace function public.notify_university_status()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_admin uuid;
  v_title text;
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  v_title := case new.status
    when 'active' then 'University approved'
    when 'suspended' then 'University suspended'
    when 'rejected' then 'Application rejected'
    else 'University status updated'
  end;

  for v_admin in
    select user_id from public.university_memberships
     where university_id = new.id and role = 'university_admin' and status = 'active'
  loop
    perform public.push_notification(
      v_admin,
      'university',
      v_title,
      'Your university status is now ' || new.status || '.',
      '/admin?tab=overview',
      'university-status:' || new.id || ':' || new.status
    );
  end loop;

  return new;
end $$;

drop trigger if exists trg_universities_notify on public.universities;
create trigger trg_universities_notify
  after update of status on public.universities
  for each row execute function public.notify_university_status();

-- An assessment was published: tell every enrolled student.
create or replace function public.notify_assessment_published()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_student uuid;
  v_course text;
  v_opens text;
  v_published boolean;
begin
  if tg_op = 'INSERT' then
    v_published := new.is_published;
  else
    v_published := new.is_published and not old.is_published;
  end if;

  if not v_published then
    return new;
  end if;

  select code into v_course from public.courses where id = new.course_id;
  v_opens := to_char(new.opens_at, 'DD Mon YYYY HH24:MI');

  for v_student in
    select student_id from public.enrolments where course_id = new.course_id
  loop
    perform public.push_notification(
      v_student,
      'assessment',
      'New assessment: ' || new.title,
      coalesce(v_course || ' · ', '') || 'Opens ' || v_opens || '.',
      '/student/assessments',
      'assessment:' || new.id
    );
  end loop;

  return new;
end $$;

drop trigger if exists trg_assessments_notify on public.assessments;
create trigger trg_assessments_notify
  after insert or update of is_published on public.assessments
  for each row execute function public.notify_assessment_published();

-- A student submitted an attempt: tell the course lecturer.
create or replace function public.notify_assessment_submitted()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_lecturer uuid;
  v_title text;
  v_course text;
  v_student text;
  v_pct int;
begin
  if new.submitted_at is null or old.submitted_at is not null then
    return new;
  end if;

  select a.title, c.code, c.lecturer_id
    into v_title, v_course, v_lecturer
    from public.assessments a
    join public.courses c on c.id = a.course_id
   where a.id = new.assessment_id;

  select coalesce(full_name, email, 'A student') into v_student
    from public.profiles where id = new.student_id;

  v_pct := case when coalesce(new.total, 0) = 0 then null
                else round(new.score::numeric * 100 / new.total) end;

  if v_lecturer is not null then
    perform public.push_notification(
      v_lecturer,
      'attempt',
      'Assessment submitted',
      v_student || ' submitted ' || coalesce(v_title, 'an assessment')
        || coalesce(' (' || v_pct || '%).', '.'),
      '/lecturer/assessments',
      'attempt:' || new.id || ':submitted'
    );
  end if;

  return new;
end $$;

drop trigger if exists trg_attempts_notify on public.assessment_attempts;
create trigger trg_attempts_notify
  after update of submitted_at on public.assessment_attempts
  for each row execute function public.notify_assessment_submitted();

-- Feedback was written: tell the student.
create or replace function public.notify_feedback()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_course text;
  v_lecturer text;
begin
  select code into v_course from public.courses where id = new.course_id;
  select coalesce(full_name, 'Your lecturer') into v_lecturer
    from public.profiles where id = new.lecturer_id;

  perform public.push_notification(
    new.student_id,
    'feedback',
    'New feedback from ' || v_lecturer,
    coalesce(v_course || ' · ', '') || left(new.body, 140),
    '/',
    'feedback:' || new.id
  );

  return new;
end $$;

drop trigger if exists trg_feedback_notify on public.student_feedback;
create trigger trg_feedback_notify
  after insert on public.student_feedback
  for each row execute function public.notify_feedback();

-- ---------------------------------------------------------------------
-- Notification RLS and RPCs
-- ---------------------------------------------------------------------
alter table public.notifications enable row level security;
grant select on public.notifications to authenticated;

drop policy if exists notifications_select on public.notifications;
create policy notifications_select on public.notifications for select to authenticated
  using (recipient_id = auth.uid());

create or replace function public.my_notifications(p_limit int default 20)
returns table (
  id uuid, kind text, title text, body text, link text,
  read_at timestamptz, created_at timestamptz
)
language sql security definer stable set search_path = public as
$$
  select id, kind, title, body, link, read_at, created_at
    from public.notifications
   where recipient_id = auth.uid()
   order by created_at desc
   limit least(greatest(coalesce(p_limit, 20), 1), 100);
$$;

create or replace function public.notification_count()
returns int
language sql security definer stable set search_path = public as
$$
  select count(*)::int
    from public.notifications
   where recipient_id = auth.uid() and read_at is null;
$$;

create or replace function public.mark_notification_read(p_id uuid)
returns void
language plpgsql security definer volatile set search_path = public as
$$
begin
  update public.notifications
     set read_at = coalesce(read_at, now())
   where id = p_id and recipient_id = auth.uid();
end $$;

create or replace function public.mark_all_notifications_read()
returns int
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_count int;
begin
  update public.notifications
     set read_at = now()
   where recipient_id = auth.uid() and read_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

grant execute on function public.my_notifications(int) to authenticated;
grant execute on function public.notification_count() to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.mark_all_notifications_read() to authenticated;

-- ---------------------------------------------------------------------
-- Seat-limit enforcement
-- ---------------------------------------------------------------------
create or replace function public.enforce_seat_limit()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_limit int;
  v_active int;
begin
  if new.status <> 'active' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'active' then
    return new;
  end if;

  select seat_limit into v_limit from public.universities where id = new.university_id;
  if v_limit is null then
    return new;
  end if;

  select count(*) into v_active
    from public.university_memberships
   where university_id = new.university_id
     and status = 'active'
     and id <> new.id;

  if v_active >= v_limit then
    raise exception 'This university has reached its %-member seat limit. Ask the platform administrator to raise it.', v_limit;
  end if;

  return new;
end $$;

drop trigger if exists trg_memberships_seat_limit on public.university_memberships;
create trigger trg_memberships_seat_limit
  before insert or update of status on public.university_memberships
  for each row execute function public.enforce_seat_limit();

-- ---------------------------------------------------------------------
-- Dashboard helpers
-- ---------------------------------------------------------------------
-- Extend the university dashboard with assessment activity and seat usage.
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
    'active_members',    (select count(*) from public.university_memberships where university_id = v_uni and status = 'active'),
    'seat_limit',        (select seat_limit from public.universities where id = v_uni),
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
    'assessments',       (select count(*) from public.assessments where university_id = v_uni),
    'published_assessments', (select count(*) from public.assessments where university_id = v_uni and is_published),
    'assessment_submissions', (
      select count(*) from public.assessment_attempts
       where university_id = v_uni and submitted_at is not null
    ),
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

-- Per-tenant active membership counts for the platform subscriptions view.
create or replace function public.platform_university_usage()
returns table (
  university_id uuid,
  active_members int,
  students int,
  lecturers int,
  admins int
)
language plpgsql security definer stable set search_path = public as
$$
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can view platform usage.';
  end if;

  return query
    select u.id,
           count(m.*) filter (where m.status = 'active')::int,
           count(m.*) filter (where m.status = 'active' and m.role = 'student')::int,
           count(m.*) filter (where m.status = 'active' and m.role = 'lecturer')::int,
           count(m.*) filter (where m.status = 'active' and m.role = 'university_admin')::int
      from public.universities u
      left join public.university_memberships m on m.university_id = u.id
     group by u.id;
end $$;

grant execute on function public.university_stats() to authenticated;
grant execute on function public.platform_university_usage() to authenticated;

-- Verification
select 'notifications' as check, count(*) from public.notifications;
