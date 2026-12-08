-- =====================================================================
-- 03_functions.sql
-- Server-side business logic: eligibility gate, scoring, adaptive selection,
-- performance tracking and lecturer analytics.
-- Run this THIRD (after 02_security_rls.sql).
--
-- Why server-side?  The "Not Taught" gate and the scoring cannot be bypassed
-- by editing the browser code, because they run inside the database.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Internal: accuracy over each student's most recent 20 attempts per topic
-- (the "recent performance" window used by the adaptive engine).
-- Not callable from the browser - only from the functions below.
-- ---------------------------------------------------------------------
create or replace function public.recent_topic_stats(p_student uuid)
returns table (topic_id uuid, n int, k int)
language sql security definer stable set search_path = public as
$$
  select r.tid, count(*)::int, (count(*) filter (where r.ok))::int
  from (
    select a.topic_id as tid, a.is_correct as ok,
           row_number() over (partition by a.topic_id order by a.created_at desc) as rn
    from public.attempts a
    where a.student_id = p_student and a.topic_id is not null
  ) r
  where r.rn <= 20
  group by r.tid
$$;
revoke execute on function public.recent_topic_stats(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- DAILY CHALLENGE  (eligibility gate + adaptive selection)
--   1. ELIGIBLE: only questions whose topic status is 'current' or 'taught'
--      AND belong to a course the student is enrolled in.
--   2. ADAPTIVE: each topic gets a weight  w = 1 + 4 * (1 - smoothed accuracy)
--      where smoothed accuracy = (correct + 1) / (attempts + 2).
--      Weak / unseen topics get a bigger weight, so they appear more often.
--   3. Weighted random sampling without replacement (Efraimidis-Spirakis):
--      order by  -ln(u) / w  ascending.
--   The correct answer is NEVER returned here.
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
    where t.status in ('current', 'taught')                 -- << the eligibility gate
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

-- ---------------------------------------------------------------------
-- SUBMIT ANSWER  (re-checks eligibility, scores, stores the attempt, returns
-- immediate corrective feedback)
-- ---------------------------------------------------------------------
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

  select q.id as qid, q.correct_index, q.explanation, t.id as tid, t.status, c.id as cid
    into rec
  from public.questions q
  join public.topics t  on t.id = q.topic_id
  join public.courses c on c.id = t.course_id
  where q.id = p_question_id;

  if not found then
    raise exception 'Question not found.';
  end if;
  if rec.status = 'not_taught' then
    raise exception 'This topic has not been released by the lecturer.';
  end if;
  if not exists (select 1 from public.enrolments e where e.course_id = rec.cid and e.student_id = auth.uid()) then
    raise exception 'You are not enrolled in this course.';
  end if;

  v_correct := (p_selected = rec.correct_index);

  insert into public.attempts (student_id, question_id, topic_id, course_id, selected_index, is_correct)
  values (auth.uid(), rec.qid, rec.tid, rec.cid, p_selected, v_correct);

  return jsonb_build_object(
    'is_correct',    v_correct,
    'score_delta',   case when v_correct then 1 else 0 end,
    'correct_index', rec.correct_index,
    'explanation',   rec.explanation
  );
end $$;

-- ---------------------------------------------------------------------
-- STUDENT: topic-by-topic performance (eligible topics only)
--   mastery: not_started | weak (<60%) | developing (60-79%) | mastered (>=80%)
-- ---------------------------------------------------------------------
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
    and (p_course_id is null or c.id = p_course_id)
  order by c.code, t.position, t.title
$$;

-- ---------------------------------------------------------------------
-- STUDENT: adaptive recommendations (weakest eligible topics first)
-- ---------------------------------------------------------------------
create or replace function public.my_recommendations(p_limit int default 5)
returns table (
  topic_id uuid, topic_title text, course_id uuid, course_code text,
  accuracy numeric, attempts int, mastery text, priority text
)
language sql security definer stable set search_path = public as
$$
  select p.topic_id, p.topic_title, p.course_id, p.course_code, p.accuracy, p.attempts, p.mastery,
         case p.mastery when 'weak' then 'high' when 'not_started' then 'medium' else 'low' end
  from public.my_topic_performance(null) p
  where p.mastery <> 'mastered'
  order by case p.mastery when 'weak' then 0 when 'not_started' then 1 else 2 end,
           coalesce(p.accuracy, 0.5), p.course_code, p.topic_title
  limit greatest(1, coalesce(p_limit, 5))
$$;

-- ---------------------------------------------------------------------
-- STUDENT: headline numbers for the dashboard
-- ---------------------------------------------------------------------
create or replace function public.my_stats()
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare
  v_total int; v_correct int; v_today int; v_streak int := 0;
  v_day date; v_last date;
begin
  select count(*), count(*) filter (where is_correct) into v_total, v_correct
  from public.attempts where student_id = auth.uid();

  select count(*) into v_today from public.attempts
  where student_id = auth.uid() and attempt_date = public.app_today();

  select max(attempt_date) into v_last from public.attempts where student_id = auth.uid();
  if v_last is not null and v_last >= public.app_today() - 1 then
    v_day := v_last;
    while exists (select 1 from public.attempts where student_id = auth.uid() and attempt_date = v_day) loop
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

-- ---------------------------------------------------------------------
-- LECTURER ANALYTICS (cohort level - no individual student names)
-- ---------------------------------------------------------------------
create or replace function public.lecturer_topic_analytics(p_course_id uuid)
returns table (
  topic_id uuid, topic_title text, topic_position int, status public.topic_status,
  question_count int, attempts int, correct int, accuracy numeric, students int
)
language plpgsql security definer stable set search_path = public as
$$
#variable_conflict use_column
begin
  if not public.owns_course(p_course_id) then
    raise exception 'Not authorised for this course.';
  end if;
  return query
  select t.id, t.title, t.position, t.status,
         (select count(*) from public.questions q where q.topic_id = t.id)::int,
         count(a.id)::int,
         (count(a.id) filter (where a.is_correct))::int,
         case when count(a.id) = 0 then null
              else round((count(a.id) filter (where a.is_correct))::numeric / count(a.id), 4) end,
         count(distinct a.student_id)::int
  from public.topics t
  left join public.attempts a on a.topic_id = t.id
  where t.course_id = p_course_id
  group by t.id
  order by t.position, t.title;
end $$;

create or replace function public.lecturer_question_analytics(p_course_id uuid)
returns table (
  question_id uuid, topic_title text, topic_status public.topic_status, question_text text,
  attempts int, correct int, accuracy numeric, most_chosen_wrong int
)
language plpgsql security definer stable set search_path = public as
$$
#variable_conflict use_column
begin
  if not public.owns_course(p_course_id) then
    raise exception 'Not authorised for this course.';
  end if;
  return query
  select q.id, t.title, t.status, q.text,
         count(a.id)::int,
         (count(a.id) filter (where a.is_correct))::int,
         case when count(a.id) = 0 then null
              else round((count(a.id) filter (where a.is_correct))::numeric / count(a.id), 4) end,
         (select a2.selected_index from public.attempts a2
           where a2.question_id = q.id and not a2.is_correct
           group by a2.selected_index order by count(*) desc limit 1)
  from public.questions q
  join public.topics t on t.id = q.topic_id
  left join public.attempts a on a.question_id = q.id
  where t.course_id = p_course_id
  group by q.id, t.title, t.status, t.position
  order by case when count(a.id) = 0 then 1 else 0 end,
           case when count(a.id) = 0 then 0
                else (count(a.id) filter (where a.is_correct))::numeric / count(a.id) end,
           t.position;
end $$;

create or replace function public.lecturer_course_overview(p_course_id uuid)
returns jsonb
language plpgsql security definer stable set search_path = public as
$$
declare v_enrolled int; v_att int; v_cor int; v_active int;
begin
  if not public.owns_course(p_course_id) then
    raise exception 'Not authorised for this course.';
  end if;
  select count(*) into v_enrolled from public.enrolments where course_id = p_course_id;
  select count(*), count(*) filter (where is_correct), count(distinct student_id)
    into v_att, v_cor, v_active
  from public.attempts where course_id = p_course_id;
  return jsonb_build_object(
    'enrolled', v_enrolled, 'attempts', v_att, 'active_students', v_active,
    'accuracy', case when v_att = 0 then null else round(v_cor::numeric / v_att, 4) end
  );
end $$;

-- ---------------------------------------------------------------------
-- Permissions: only signed-in users may call the public functions
-- ---------------------------------------------------------------------
revoke execute on function
  public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int),
  public.my_topic_performance(uuid), public.my_recommendations(int), public.my_stats(),
  public.lecturer_topic_analytics(uuid), public.lecturer_question_analytics(uuid),
  public.lecturer_course_overview(uuid)
from public, anon;

grant execute on function
  public.get_daily_challenge(uuid, int), public.submit_answer(uuid, int),
  public.my_topic_performance(uuid), public.my_recommendations(int), public.my_stats(),
  public.lecturer_topic_analytics(uuid), public.lecturer_question_analytics(uuid),
  public.lecturer_course_overview(uuid)
to authenticated;
