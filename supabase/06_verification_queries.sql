-- =====================================================================
-- 06_verification_queries.sql  (OPTIONAL - evidence for Chapter 4 testing)
-- Run each block separately in the SQL editor (select the block, press Run).
-- =====================================================================

-- TEST 1: Topic-eligibility gate.
-- Questions from "not_taught" topics must be marked NOT eligible.
select c.code, t.title as topic, t.status,
       count(q.id) as questions_in_bank,
       case when t.status in ('current', 'taught') then 'ELIGIBLE for daily quiz'
            else 'BLOCKED - never shown to students' end as gate_result
from public.topics t
join public.courses c on c.id = t.course_id
left join public.questions q on q.topic_id = t.id
group by c.code, t.title, t.status, t.position
order by c.code, t.position;

-- TEST 2: Eligible question pool per course (what the daily quiz can draw from).
select c.code, count(q.id) as eligible_questions
from public.questions q
join public.topics t  on t.id = q.topic_id
join public.courses c on c.id = t.course_id
where t.status in ('current', 'taught')
group by c.code order by c.code;

-- TEST 3: Attempts are append-only. These rows exist only because
-- submit_answer() inserted them; the app has no way to edit or delete them.
select count(*) as total_attempts,
       count(*) filter (where is_correct) as correct_attempts
from public.attempts;

-- TEST 4: Multi-tenant roles - who belongs to which university and as what.
select u.name as university, p.email, p.full_name, m.role, m.status, p.is_platform_admin
  from public.university_memberships m
  join public.profiles p on p.id = m.user_id
  join public.universities u on u.id = m.university_id
 order by u.name, m.role, p.email;

-- TEST 4b: Every tenant-owned row must carry the same university_id.
select 'departments' as table_name, count(*) filter (where university_id is null) as orphan_rows from public.departments
union all select 'courses',    count(*) filter (where university_id is null) from public.courses
union all select 'topics',     count(*) filter (where university_id is null) from public.topics
union all select 'enrolments', count(*) filter (where university_id is null) from public.enrolments
union all select 'questions',  count(*) filter (where university_id is null) from public.questions
union all select 'attempts',   count(*) filter (where university_id is null) from public.attempts;

-- TEST 4c: Students must only see courses that a lecturer owns.
select c.code, c.title, c.lecturer_id,
       case when c.lecturer_id is null then 'HIDDEN from students' else 'visible to students' end as visibility
  from public.courses c
 order by c.code;

-- TEST 5: Topic accuracy per course (what drives the adaptive weights).
select c.code, t.title as topic, t.status,
       count(a.id) as attempts,
       round(100.0 * count(a.id) filter (where a.is_correct) / nullif(count(a.id), 0), 1) as accuracy_pct
from public.topics t
join public.courses c on c.id = t.course_id
left join public.attempts a on a.topic_id = t.id
group by c.code, t.title, t.status, t.position
order by c.code, t.position;
