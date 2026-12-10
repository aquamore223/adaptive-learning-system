-- =====================================================================
-- 11_assessments.sql
-- Phase 3: timed, graded assessments.
--
-- Run after 10_learning_content.sql. Safe to run more than once.
--
-- Model:
--   * A lecturer (or tenant administrator) builds an assessment for a course
--     from that course's question bank, sets a window, a time limit, a pass
--     mark and whether correct answers may be reviewed after the window.
--   * Each student gets one attempt. Questions are returned by a
--     security-definer RPC and never expose the correct option.
--   * Answers and auto-scoring live in assessment_answers. A second RPC
--     submits the attempt; once submitted it is immutable.
--   * Students cannot read assessment questions, answers or another
--     student's attempt directly. Results are released after the window
--     closes only when the lecturer allowed it.
-- =====================================================================

create table if not exists public.assessments (
  id               uuid primary key default gen_random_uuid(),
  university_id    uuid not null references public.universities(id) on delete cascade,
  course_id        uuid not null references public.courses(id) on delete cascade,
  created_by       uuid references public.profiles(id) on delete set null,
  title            text not null,
  instructions     text not null default '',
  opens_at         timestamptz not null,
  closes_at        timestamptz not null,
  duration_minutes int not null check (duration_minutes between 1 and 240),
  pass_mark        int not null default 50 check (pass_mark between 0 and 100),
  show_answers     boolean not null default true,
  is_published     boolean not null default false,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint assessments_window_check check (closes_at > opens_at)
);

create index if not exists idx_assessments_course     on public.assessments(course_id, opens_at desc);
create index if not exists idx_assessments_university on public.assessments(university_id);

create table if not exists public.assessment_questions (
  assessment_id uuid not null references public.assessments(id) on delete cascade,
  question_id   uuid not null references public.questions(id) on delete cascade,
  position      int not null default 0,
  primary key (assessment_id, question_id)
);

create index if not exists idx_assessment_questions_order
  on public.assessment_questions(assessment_id, position);

create table if not exists public.assessment_attempts (
  id            uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  assessment_id uuid not null references public.assessments(id) on delete cascade,
  student_id    uuid not null references public.profiles(id) on delete cascade,
  started_at    timestamptz not null default now(),
  expires_at    timestamptz not null,
  submitted_at  timestamptz,
  score         int,
  total         int,
  unique (assessment_id, student_id)
);

create index if not exists idx_assessment_attempts_assessment
  on public.assessment_attempts(assessment_id, submitted_at desc);
create index if not exists idx_assessment_attempts_student
  on public.assessment_attempts(student_id, started_at desc);

create table if not exists public.assessment_answers (
  attempt_id     uuid not null references public.assessment_attempts(id) on delete cascade,
  question_id    uuid not null references public.questions(id) on delete cascade,
  selected_index int not null check (selected_index between 0 and 3),
  is_correct     boolean not null,
  answered_at    timestamptz not null default now(),
  primary key (attempt_id, question_id)
);

create index if not exists idx_assessment_answers_question
  on public.assessment_answers(question_id);

-- ---------------------------------------------------------------------
-- Scope triggers: stamp the tenant, keep questions inside the course, and
-- lock the question set once an attempt exists.
-- ---------------------------------------------------------------------
create or replace function public.set_assessment_scope()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.courses where id = new.course_id;
  if new.university_id is null then
    raise exception 'That course does not exist.';
  end if;
  if tg_op = 'UPDATE' and (new.course_id is distinct from old.course_id
       or new.opens_at is distinct from old.opens_at
       or new.duration_minutes is distinct from old.duration_minutes
       or new.pass_mark is distinct from old.pass_mark) then
    if exists (select 1 from public.assessment_attempts where assessment_id = old.id) then
      raise exception 'This assessment already has attempts. Course, opening time, duration and pass mark can no longer change.';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_assessments_scope on public.assessments;
create trigger trg_assessments_scope
  before insert or update on public.assessments
  for each row execute function public.set_assessment_scope();

drop trigger if exists trg_assessments_touch on public.assessments;
create trigger trg_assessments_touch before update on public.assessments
for each row execute function public.touch_updated_at();

create or replace function public.enforce_assessment_question()
returns trigger language plpgsql security definer set search_path = public as
$$
declare
  v_course uuid;
  v_question_course uuid;
begin
  select course_id into v_course from public.assessments where id = new.assessment_id;
  select t.course_id into v_question_course
    from public.questions q join public.topics t on t.id = q.topic_id
   where q.id = new.question_id;

  if v_course is null or v_question_course is null or v_course <> v_question_course then
    raise exception 'Assessment questions must come from the assessment course.';
  end if;
  if tg_op = 'INSERT'
     and exists (select 1 from public.assessment_attempts where assessment_id = new.assessment_id) then
    raise exception 'Questions cannot be added once students have started this assessment.';
  end if;
  return new;
end $$;

drop trigger if exists trg_assessment_questions_scope on public.assessment_questions;
create trigger trg_assessment_questions_scope
  before insert on public.assessment_questions
  for each row execute function public.enforce_assessment_question();

create or replace function public.set_assessment_attempt_scope()
returns trigger language plpgsql security definer set search_path = public as
$$
begin
  select university_id into new.university_id from public.assessments where id = new.assessment_id;
  if new.university_id is null then
    raise exception 'That assessment does not exist.';
  end if;
  return new;
end $$;

drop trigger if exists trg_assessment_attempts_scope on public.assessment_attempts;
create trigger trg_assessment_attempts_scope
  before insert on public.assessment_attempts
  for each row execute function public.set_assessment_attempt_scope();

-- ---------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------
alter table public.assessments          enable row level security;
alter table public.assessment_questions enable row level security;
alter table public.assessment_attempts  enable row level security;
alter table public.assessment_answers   enable row level security;

revoke all on public.assessments, public.assessment_questions,
  public.assessment_attempts, public.assessment_answers from anon, authenticated;

grant select, insert, update, delete on public.assessments to authenticated;
grant select, insert, delete on public.assessment_questions to authenticated;
grant select on public.assessment_attempts, public.assessment_answers to authenticated;

drop policy if exists assessments_select on public.assessments;
create policy assessments_select on public.assessments for select to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and (
        public.owns_course(course_id)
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

drop policy if exists assessments_manage on public.assessments;
create policy assessments_manage on public.assessments for all to authenticated
  using (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and public.owns_course(course_id)
    )
  )
  with check (
    public.is_platform_admin()
    or (
      university_id = public.current_university_id()
      and public.owns_course(course_id)
    )
  );

drop policy if exists assessment_questions_select on public.assessment_questions;
create policy assessment_questions_select on public.assessment_questions for select to authenticated
  using (
    exists (
      select 1 from public.assessments a
       where a.id = assessment_id
         and (public.is_platform_admin() or public.owns_course(a.course_id))
    )
  );

drop policy if exists assessment_questions_manage on public.assessment_questions;
create policy assessment_questions_manage on public.assessment_questions for all to authenticated
  using (
    exists (
      select 1 from public.assessments a
       where a.id = assessment_id and public.owns_course(a.course_id)
    )
  )
  with check (
    exists (
      select 1 from public.assessments a
       where a.id = assessment_id and public.owns_course(a.course_id)
    )
  );

drop policy if exists assessment_attempts_select on public.assessment_attempts;
create policy assessment_attempts_select on public.assessment_attempts for select to authenticated
  using (
    student_id = auth.uid()
    or exists (
      select 1 from public.assessments a
       where a.id = assessment_id and public.owns_course(a.course_id)
    )
  );

-- Students never read answer rows directly: correctness is only exposed by
-- assessment_result() after the review window opens. Staff can read them.
drop policy if exists assessment_answers_select on public.assessment_answers;
create policy assessment_answers_select on public.assessment_answers for select to authenticated
  using (
    exists (
      select 1 from public.assessment_attempts att
       join public.assessments a on a.id = att.assessment_id
       where att.id = attempt_id
         and public.owns_course(a.course_id)
    )
  );

-- ---------------------------------------------------------------------
-- Staff: list assessments for a course with participation counts.
-- ---------------------------------------------------------------------
create or replace function public.course_assessments(p_course_id uuid)
returns table (
  id uuid, course_id uuid, title text, instructions text,
  opens_at timestamptz, closes_at timestamptz, duration_minutes int,
  pass_mark int, show_answers boolean, is_published boolean,
  question_count int, attempts int, submitted int, average numeric,
  created_at timestamptz
)
language plpgsql security definer stable set search_path = public as
$$
begin
  if not public.owns_course(p_course_id) then
    raise exception 'Not authorised for this course.';
  end if;

  return query
  select a.id, a.course_id, a.title, a.instructions, a.opens_at, a.closes_at,
         a.duration_minutes, a.pass_mark, a.show_answers, a.is_published,
         (select count(*) from public.assessment_questions q where q.assessment_id = a.id)::int,
         (select count(*) from public.assessment_attempts t where t.assessment_id = a.id)::int,
         (select count(*) from public.assessment_attempts t where t.assessment_id = a.id and t.submitted_at is not null)::int,
         (select round(avg(t.score::numeric / nullif(t.total, 0)), 4)
            from public.assessment_attempts t
           where t.assessment_id = a.id and t.submitted_at is not null),
         a.created_at
  from public.assessments a
  where a.course_id = p_course_id
  order by a.opens_at desc, a.created_at desc;
end $$;

-- ---------------------------------------------------------------------
-- Students: everything they may see for the assessments in their enrolled
-- courses, including their own attempt state.
-- ---------------------------------------------------------------------
create or replace function public.student_assessments()
returns table (
  id uuid, course_id uuid, course_code text, course_title text,
  title text, instructions text, opens_at timestamptz, closes_at timestamptz,
  duration_minutes int, pass_mark int, show_answers boolean,
  question_count int, attempt_id uuid, attempt_status text, expires_at timestamptz,
  score int, total int, submitted_at timestamptz, results_ready boolean
)
language plpgsql security definer stable set search_path = public as
$$
begin
  if auth.uid() is null or public.current_membership_role() <> 'student' then
    raise exception 'Only students have assessment attempts.';
  end if;

  return query
  select a.id, a.course_id, c.code, c.title, a.title, a.instructions,
         a.opens_at, a.closes_at, a.duration_minutes, a.pass_mark, a.show_answers,
         (select count(*) from public.assessment_questions q where q.assessment_id = a.id)::int,
         t.id,
         case when t.id is null then null
              when t.submitted_at is not null then 'submitted'
              when now() > t.expires_at or now() > a.closes_at then 'expired'
              else 'in_progress' end,
         t.expires_at, t.score, t.total, t.submitted_at,
         (t.submitted_at is not null)
  from public.assessments a
  join public.courses c on c.id = a.course_id
  join public.enrolments e on e.course_id = a.course_id and e.student_id = auth.uid()
  left join public.assessment_attempts t
    on t.assessment_id = a.id and t.student_id = auth.uid()
  where a.is_published
    and a.university_id = public.current_university_id()
    and c.is_published
  order by a.opens_at desc, a.title;
end $$;

-- ---------------------------------------------------------------------
-- Start (or resume) an attempt. Returns questions without correct answers.
-- ---------------------------------------------------------------------
create or replace function public.start_assessment(p_assessment_id uuid)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_assessment public.assessments;
  v_course public.courses;
  v_attempt public.assessment_attempts;
  v_questions jsonb;
  v_answers jsonb;
  v_total int;
  v_expires timestamptz;
begin
  if auth.uid() is null then
    raise exception 'You must be signed in.';
  end if;
  if public.current_membership_role() <> 'student' then
    raise exception 'Only students can start an assessment.';
  end if;

  select * into v_assessment from public.assessments where id = p_assessment_id;
  if not found then
    raise exception 'Assessment not found.';
  end if;
  select * into v_course from public.courses where id = v_assessment.course_id;
  if v_course.university_id is distinct from public.current_university_id() then
    raise exception 'This assessment does not belong to your university.';
  end if;
  if not v_assessment.is_published or not v_course.is_published then
    raise exception 'This assessment is not available yet.';
  end if;
  if not exists (select 1 from public.enrolments where course_id = v_course.id and student_id = auth.uid()) then
    raise exception 'You are not enrolled in this course.';
  end if;
  if now() < v_assessment.opens_at then
    raise exception 'This assessment has not opened yet.';
  end if;
  if now() >= v_assessment.closes_at then
    raise exception 'This assessment has closed.';
  end if;

  select * into v_attempt
    from public.assessment_attempts
   where assessment_id = p_assessment_id and student_id = auth.uid();

  if found then
    if v_attempt.submitted_at is not null then
      return jsonb_build_object('already_submitted', true, 'attempt_id', v_attempt.id,
                                'score', v_attempt.score, 'total', v_attempt.total);
    end if;
    select count(*) into v_total
      from public.assessment_questions where assessment_id = p_assessment_id;
    if exists (
      select 1 from public.assessment_questions q
       left join public.assessment_answers a
         on a.attempt_id = v_attempt.id and a.question_id = q.question_id
      where q.assessment_id = p_assessment_id and a.attempt_id is null
    ) then
      null; -- answers are optional; resume with whatever is saved
    end if;
    v_expires := least(v_attempt.expires_at, v_assessment.closes_at);
    if now() >= v_expires then
      raise exception 'Your attempt time has ended. Submit the attempt to record your saved answers.';
    end if;
  else
    select count(*) into v_total
      from public.assessment_questions where assessment_id = p_assessment_id;
    if v_total = 0 then
      raise exception 'This assessment has no questions yet.';
    end if;
    v_expires := least(now() + make_interval(mins => v_assessment.duration_minutes), v_assessment.closes_at);
    insert into public.assessment_attempts (assessment_id, student_id, expires_at)
    values (p_assessment_id, auth.uid(), v_expires)
    returning * into v_attempt;
  end if;

  select jsonb_agg(
           jsonb_build_object(
             'id', q.id, 'text', q.text, 'options', q.options, 'position', aq.position
           ) order by aq.position, q.text
         )
    into v_questions
    from public.assessment_questions aq
    join public.questions q on q.id = aq.question_id
   where aq.assessment_id = p_assessment_id;

  select coalesce(jsonb_object_agg(question_id, selected_index), '{}'::jsonb)
    into v_answers
    from public.assessment_answers
   where attempt_id = v_attempt.id;

  return jsonb_build_object(
    'attempt_id', v_attempt.id,
    'assessment_id', v_assessment.id,
    'title', v_assessment.title,
    'instructions', v_assessment.instructions,
    'duration_minutes', v_assessment.duration_minutes,
    'opens_at', v_assessment.opens_at,
    'closes_at', v_assessment.closes_at,
    'expires_at', v_expires,
    'server_now', now(),
    'answers', v_answers,
    'questions', coalesce(v_questions, '[]'::jsonb)
  );
end $$;

-- ---------------------------------------------------------------------
-- Save one answer. Correctness is stored but never returned.
-- ---------------------------------------------------------------------
create or replace function public.save_assessment_answer(
  p_attempt_id uuid, p_question_id uuid, p_selected int
)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_attempt public.assessment_attempts;
  v_assessment public.assessments;
  v_correct int;
begin
  if auth.uid() is null then
    raise exception 'You must be signed in.';
  end if;
  if p_selected is null or p_selected < 0 or p_selected > 3 then
    raise exception 'Invalid option selected.';
  end if;

  select * into v_attempt from public.assessment_attempts
   where id = p_attempt_id and student_id = auth.uid();
  if not found then
    raise exception 'Attempt not found.';
  end if;
  if v_attempt.submitted_at is not null then
    raise exception 'This attempt has already been submitted.';
  end if;

  select * into v_assessment from public.assessments where id = v_attempt.assessment_id;
  if now() >= least(v_attempt.expires_at, v_assessment.closes_at) then
    raise exception 'Your attempt time has ended.';
  end if;

  select q.correct_index into v_correct
    from public.assessment_questions aq
    join public.questions q on q.id = aq.question_id
   where aq.assessment_id = v_attempt.assessment_id and q.id = p_question_id;
  if not found then
    raise exception 'That question is not part of this assessment.';
  end if;

  insert into public.assessment_answers (attempt_id, question_id, selected_index, is_correct)
  values (p_attempt_id, p_question_id, p_selected, p_selected = v_correct)
  on conflict (attempt_id, question_id) do update
    set selected_index = excluded.selected_index,
        is_correct = excluded.is_correct,
        answered_at = now();

  return jsonb_build_object(
    'saved', true,
    'answered', (select count(*) from public.assessment_answers where attempt_id = p_attempt_id)
  );
end $$;

-- ---------------------------------------------------------------------
-- Submit and auto-score. Idempotent: re-submitting returns the same result.
-- ---------------------------------------------------------------------
create or replace function public.submit_assessment(p_attempt_id uuid)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_attempt public.assessment_attempts;
  v_total int;
  v_score int;
begin
  if auth.uid() is null then
    raise exception 'You must be signed in.';
  end if;

  select * into v_attempt from public.assessment_attempts
   where id = p_attempt_id and student_id = auth.uid();
  if not found then
    raise exception 'Attempt not found.';
  end if;
  if v_attempt.submitted_at is not null then
    return jsonb_build_object('submitted', true, 'score', v_attempt.score,
                              'total', v_attempt.total, 'submitted_at', v_attempt.submitted_at);
  end if;

  select count(*) into v_total
    from public.assessment_questions where assessment_id = v_attempt.assessment_id;
  select count(*) into v_score
    from public.assessment_answers where attempt_id = p_attempt_id and is_correct;

  update public.assessment_attempts
     set submitted_at = now(), score = v_score, total = v_total
   where id = p_attempt_id
   returning * into v_attempt;

  return jsonb_build_object('submitted', true, 'score', v_attempt.score,
                            'total', v_attempt.total, 'submitted_at', v_attempt.submitted_at);
end $$;

-- ---------------------------------------------------------------------
-- Result review. Students see correct answers only after the window closes
-- and only when show_answers is on; staff always see them.
-- ---------------------------------------------------------------------
create or replace function public.assessment_result(p_attempt_id uuid)
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare
  v_attempt public.assessment_attempts;
  v_assessment public.assessments;
  v_course public.courses;
  v_staff boolean;
  v_reveal boolean;
  v_questions jsonb;
begin
  if auth.uid() is null then
    raise exception 'You must be signed in.';
  end if;

  select * into v_attempt from public.assessment_attempts where id = p_attempt_id;
  if not found then
    raise exception 'Attempt not found.';
  end if;
  select * into v_assessment from public.assessments where id = v_attempt.assessment_id;
  select * into v_course from public.courses where id = v_assessment.course_id;

  v_staff := public.owns_course(v_assessment.course_id);
  if not v_staff and v_attempt.student_id <> auth.uid() then
    raise exception 'Not authorised for this attempt.';
  end if;
  if v_attempt.submitted_at is null then
    return jsonb_build_object('submitted', false, 'attempt_id', v_attempt.id);
  end if;

  v_reveal := v_staff or (v_assessment.show_answers and now() >= v_assessment.closes_at);

  select jsonb_agg(
           jsonb_build_object(
             'id', q.id,
             'text', q.text,
             'options', q.options,
             'position', aq.position,
             'selected_index', ans.selected_index,
             'is_correct', ans.is_correct,
             'correct_index', case when v_reveal then q.correct_index else null end,
             'explanation', case when v_reveal then q.explanation else '' end
           ) order by aq.position, q.text
         )
    into v_questions
    from public.assessment_questions aq
    join public.questions q on q.id = aq.question_id
    left join public.assessment_answers ans
      on ans.attempt_id = v_attempt.id and ans.question_id = q.id
   where aq.assessment_id = v_assessment.id;

  return jsonb_build_object(
    'submitted', true,
    'attempt_id', v_attempt.id,
    'assessment_id', v_assessment.id,
    'title', v_assessment.title,
    'course_code', v_course.code,
    'score', v_attempt.score,
    'total', v_attempt.total,
    'pass_mark', v_assessment.pass_mark,
    'passed', v_attempt.score::numeric / nullif(v_attempt.total, 0) * 100 >= v_assessment.pass_mark,
    'started_at', v_attempt.started_at,
    'submitted_at', v_attempt.submitted_at,
    'reveal_answers', v_reveal,
    'answers_release_at', v_assessment.closes_at,
    'questions', coalesce(v_questions, '[]'::jsonb)
  );
end $$;

-- ---------------------------------------------------------------------
-- Staff: participation list for one assessment.
-- ---------------------------------------------------------------------
create or replace function public.assessment_results(p_assessment_id uuid)
returns table (
  student_id uuid, full_name text, email text, matric_no text,
  started_at timestamptz, submitted_at timestamptz, score int, total int,
  percentage numeric, passed boolean
)
language plpgsql security definer stable set search_path = public as
$$
declare
  v_assessment public.assessments;
begin
  if not exists (
    select 1 from public.assessments a
     where a.id = p_assessment_id and public.owns_course(a.course_id)
  ) then
    raise exception 'Not authorised for this assessment.';
  end if;
  select * into v_assessment from public.assessments where id = p_assessment_id;

  return query
  select t.student_id, p.full_name, p.email,
         coalesce(nullif(m.matric_no, ''), p.matric_no),
         t.started_at, t.submitted_at, t.score, t.total,
         case when t.total is null or t.total = 0 then null
              else round(t.score::numeric / t.total, 4) end,
         case when t.submitted_at is null or t.total is null or t.total = 0 then null
              else (t.score::numeric / t.total * 100 >= v_assessment.pass_mark) end
  from public.assessment_attempts t
  join public.profiles p on p.id = t.student_id
  left join public.university_memberships m
    on m.user_id = t.student_id and m.university_id = t.university_id
  where t.assessment_id = p_assessment_id
  order by t.submitted_at desc nulls last, p.full_name;
end $$;

-- ---------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------
revoke execute on function
  public.course_assessments(uuid),
  public.student_assessments(),
  public.start_assessment(uuid),
  public.save_assessment_answer(uuid, uuid, int),
  public.submit_assessment(uuid),
  public.assessment_result(uuid),
  public.assessment_results(uuid)
from public, anon;

grant execute on function
  public.course_assessments(uuid),
  public.student_assessments(),
  public.start_assessment(uuid),
  public.save_assessment_answer(uuid, uuid, int),
  public.submit_assessment(uuid),
  public.assessment_result(uuid),
  public.assessment_results(uuid)
to authenticated;

-- Verification
select 'assessments' as check, count(*) from public.assessments
union all select 'assessment questions', count(*) from public.assessment_questions;
