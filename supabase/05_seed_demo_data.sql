-- =====================================================================
-- 05_seed_demo_data.sql
-- Fills the database with demo content so your live presentation looks real:
--   * 1 department, 2 courses, 7 topics (all three statuses), 29 questions
--   * the demo student is enrolled and has 3 days of past attempts
--     (so the dashboard, streak, weak-topic recommendations and lecturer
--     analytics already show data).
--
-- RUN ORDER: 01 -> 02 -> 03 -> 07 -> register 3 accounts in the app -> 04 -> this file.
-- Safe to run more than once (it rebuilds the demo courses each time).
-- =====================================================================
do $seed$
declare
  v_lecturer_email text := 'lecturer@demo.com';   -- change if you used other e-mails
  v_student_email  text := 'student@demo.com';
  v_uni uuid; lec uuid; stu uuid; dep uuid; c1 uuid; c2 uuid;
  r record; p numeric; ok boolean; d int;
begin
  select id into v_uni from public.universities where slug = 'adaptivelearn-demo';
  if v_uni is null then
    raise exception 'Demo university not found. Run 07_saas_migration.sql before this seed file.';
  end if;

  select m.user_id into lec
    from public.university_memberships m
    join public.profiles p on p.id = m.user_id
   where m.university_id = v_uni and m.role = 'lecturer' and m.status = 'active'
     and p.email = v_lecturer_email;
  if lec is null then
    raise exception 'Lecturer % not found or not promoted. Create the auth user, then run 04_promote_demo_users.sql first.', v_lecturer_email;
  end if;

  select m.user_id into stu
    from public.university_memberships m
    join public.profiles p on p.id = m.user_id
   where m.university_id = v_uni and m.role = 'student' and m.status = 'active'
     and p.email = v_student_email;
  if stu is null then
    raise exception 'Student % not found. Create the auth user, then run 04_promote_demo_users.sql first.', v_student_email;
  end if;

  -- Department
  insert into public.departments (name, university_id) values ('Computer Science', v_uni)
  on conflict (university_id, name) do nothing;
  select id into dep from public.departments
   where name = 'Computer Science' and university_id = v_uni;

  update public.profiles
     set department_id = dep, level = 300,
         full_name = case when full_name = '' then 'Demo Student' else full_name end
   where id = stu;

  -- Clean previous demo data for this tenant only
  delete from public.attempts where student_id = stu and university_id = v_uni;
  delete from public.courses where university_id = v_uni and code in ('CSC 301', 'CSC 303');

  -- Courses
  insert into public.courses (code, title, department_id, university_id, level, semester, lecturer_id)
  values ('CSC 301', 'Data Structures and Algorithms', dep, v_uni, 300, 'First', lec) returning id into c1;
  insert into public.courses (code, title, department_id, university_id, level, semester, lecturer_id)
  values ('CSC 303', 'Database Systems', dep, v_uni, 300, 'First', lec) returning id into c2;

  -- Topics (note the three different statuses)
  insert into public.topics (course_id, university_id, title, position, status) values
    (c1, v_uni, 'Arrays and Linked Lists', 1, 'taught'),
    (c1, v_uni, 'Stacks and Queues',       2, 'taught'),
    (c1, v_uni, 'Trees and Graphs',        3, 'current'),
    (c1, v_uni, 'Sorting Algorithms',      4, 'not_taught'),
    (c2, v_uni, 'The Relational Model',    1, 'taught'),
    (c2, v_uni, 'SQL Fundamentals',        2, 'current'),
    (c2, v_uni, 'Normalisation',           3, 'not_taught');

  -- Questions
  insert into public.questions (topic_id, university_id, text, options, correct_index, explanation, created_by)
  select t.id, v_uni, v.q, v.opts, v.ci, v.ex, lec
  from (values
    -- Arrays and Linked Lists
    ('Arrays and Linked Lists', 'What is the time complexity of accessing an array element by its index?',
      array['O(1)','O(n)','O(log n)','O(n^2)'], 0,
      'Arrays are stored contiguously, so the address of any element is computed directly from its index in constant time.'),
    ('Arrays and Linked Lists', 'Which operation takes constant time in a singly linked list when you only hold a pointer to the head?',
      array['Searching for a value','Inserting a new node at the head','Accessing the k-th element','Deleting the last node'], 1,
      'Inserting at the head only needs the new node to point to the old head and the head pointer to be updated.'),
    ('Arrays and Linked Lists', 'What is a major disadvantage of a linked list compared with an array?',
      array['Insertion at the head is slow','They cannot store integers','They must have a fixed size','Random access by index is slow'], 3,
      'To reach the k-th node you must walk from the head, which takes O(k) time. Arrays jump straight to the index.'),
    ('Arrays and Linked Lists', 'Each node of a doubly linked list stores:',
      array['Only data','Data and a next pointer','Data, a next pointer and a previous pointer','Data and its index'], 2,
      'A doubly linked list node keeps pointers in both directions, which allows traversal forwards and backwards.'),
    ('Arrays and Linked Lists', 'What is the worst-case time to insert an element at the beginning of a dynamic array?',
      array['O(1)','O(n)','O(log n)','O(n log n)'], 1,
      'Every existing element has to be shifted one position to the right to make room, so the cost grows linearly with n.'),
    -- Stacks and Queues
    ('Stacks and Queues', 'Which principle does a stack follow?',
      array['First In First Out','Priority based','Random access','Last In First Out'], 3,
      'A stack removes the most recently added element first: Last In, First Out (LIFO).'),
    ('Stacks and Queues', 'Which abstract data type is normally used to implement breadth-first search?',
      array['Stack','Queue','Heap','Hash table'], 1,
      'BFS visits nodes level by level, which needs First-In-First-Out ordering, so a queue is used.'),
    ('Stacks and Queues', 'Push 1, then 2, then 3 onto an empty stack, then pop once. What is returned?',
      array['1','2','3','Error'], 2,
      'The last element pushed (3) is the first one popped.'),
    ('Stacks and Queues', 'Which of these is a typical application of a stack?',
      array['Printer job scheduling','Round-robin CPU scheduling','Breadth-first traversal','Undo operation in an editor'], 3,
      'Undo reverses the most recent action first, which matches LIFO behaviour. The call stack in programming languages works the same way.'),
    ('Stacks and Queues', 'What is the main advantage of a circular queue over a simple array queue?',
      array['It reuses empty slots left after dequeues','It uses LIFO order','It can never be empty','It needs no pointers'], 0,
      'The rear wraps around to the start of the array, so space freed by dequeues is reused instead of wasted.'),
    -- Trees and Graphs
    ('Trees and Graphs', 'In-order traversal of a binary search tree visits the keys in what order?',
      array['Descending order','Level by level','Random order','Ascending sorted order'], 3,
      'Left subtree, node, right subtree: smaller keys are always visited before larger ones.'),
    ('Trees and Graphs', 'What is the maximum number of nodes in a binary tree of height h (a single root has height 0)?',
      array['2^h','2^(h+1) - 1','h^2','2h + 1'], 1,
      'Level i holds at most 2^i nodes, so the total is 1 + 2 + 4 + ... + 2^h = 2^(h+1) - 1.'),
    ('Trees and Graphs', 'A connected graph that contains no cycles is called a:',
      array['Clique','Multigraph','Tree','Hypergraph'], 2,
      'By definition a tree is a connected acyclic graph.'),
    ('Trees and Graphs', 'Depth-first search is naturally implemented using:',
      array['A queue','A hash table','A sorted array','A stack (or recursion)'], 3,
      'DFS goes as deep as possible before backtracking, which is exactly what a stack or the recursion call stack provides.'),
    ('Trees and Graphs', 'What is the average search complexity in a balanced binary search tree?',
      array['O(1)','O(n)','O(log n)','O(n^2)'], 2,
      'Each comparison discards about half of the remaining nodes, giving logarithmic height and search time.'),
    -- Sorting Algorithms (NOT TAUGHT - students must never see these)
    ('Sorting Algorithms', 'What is the worst-case time complexity of bubble sort?',
      array['O(n)','O(log n)','O(n^2)','O(1)'], 2,
      'Bubble sort compares adjacent pairs in nested passes, which gives quadratic time in the worst case.'),
    ('Sorting Algorithms', 'Merge sort is an example of which algorithm design technique?',
      array['Divide and conquer','Greedy method','Backtracking','Dynamic programming'], 0,
      'Merge sort splits the list in halves, sorts each half and merges the results.'),
    ('Sorting Algorithms', 'Which of these sorting algorithms is stable in its standard form?',
      array['Selection sort','Quick sort','Heap sort','Merge sort'], 3,
      'Merge sort keeps equal elements in their original order when merging.'),
    -- The Relational Model
    ('The Relational Model', 'What does a primary key do?',
      array['Allows duplicate rows','Uniquely identifies each tuple (row)','Links two databases','Encrypts a column'], 1,
      'A primary key value is unique and not null, so it identifies exactly one row in the table.'),
    ('The Relational Model', 'A foreign key is a column (or set of columns) that:',
      array['References the primary key of another table','Sorts the rows of a table','Removes duplicate rows','Stores encrypted data'], 0,
      'Foreign keys create relationships between tables and enforce referential integrity.'),
    ('The Relational Model', 'In relational terminology, a row of a table is called a:',
      array['Attribute','Domain','Tuple','Schema'], 2,
      'A row is a tuple; a column is an attribute.'),
    ('The Relational Model', 'The degree of a relation is:',
      array['The number of tuples','The number of attributes','The number of keys','The number of tables'], 1,
      'Degree = number of attributes (columns). The number of tuples is called the cardinality.'),
    -- SQL Fundamentals
    ('SQL Fundamentals', 'Which SQL statement is used to retrieve data from a table?',
      array['INSERT','SELECT','UPDATE','CREATE'], 1,
      'SELECT reads rows from one or more tables.'),
    ('SQL Fundamentals', 'Which clause filters rows before they are returned?',
      array['ORDER BY','GROUP BY','WHERE','JOIN'], 2,
      'WHERE keeps only the rows that satisfy the condition.'),
    ('SQL Fundamentals', 'Which expression counts all rows in a table?',
      array['COUNT(*)','TOTAL(*)','SUM(*)','NUMBER(*)'], 0,
      'COUNT(*) is the standard SQL aggregate that counts rows.'),
    ('SQL Fundamentals', 'An INNER JOIN returns:',
      array['All rows from both tables','Only rows with matching values in both tables','Only unmatched rows','Only rows from the left table'], 1,
      'INNER JOIN keeps a row only when the join condition matches in both tables.'),
    -- Normalisation (NOT TAUGHT)
    ('Normalisation', 'First Normal Form (1NF) requires that:',
      array['Column values are atomic (indivisible)','The table has no primary key','There is only one table','There are no foreign keys'], 0,
      'In 1NF every cell holds a single atomic value with no repeating groups.'),
    ('Normalisation', 'Second Normal Form (2NF) removes:',
      array['Transitive dependencies','Partial dependencies','Multivalued attributes','Foreign keys'], 1,
      'A table in 2NF has no non-key attribute depending on only part of a composite key.'),
    ('Normalisation', 'Third Normal Form (3NF) removes:',
      array['Transitive dependencies','Primary keys','Indexes','All attributes'], 0,
      'In 3NF non-key attributes depend only on the key, not on other non-key attributes.')
  ) as v(ttitle, q, opts, ci, ex)
  join public.topics t on t.title = v.ttitle and t.course_id in (c1, c2);

  -- Enrol the demo student
  insert into public.enrolments (student_id, course_id, university_id)
  values (stu, c1, v_uni), (stu, c2, v_uni)
  on conflict do nothing;

  -- Past attempts (3 previous days) with a different strength per topic
  for r in
    select q.id as qid, q.correct_index as ci, t.id as tid, t.course_id as cid, t.title as ttitle
    from public.questions q join public.topics t on t.id = q.topic_id
    where t.course_id in (c1, c2) and t.status in ('current', 'taught')
  loop
    p := case r.ttitle
           when 'Arrays and Linked Lists' then 0.90
           when 'Stacks and Queues'       then 0.70
           when 'Trees and Graphs'        then 0.30
           when 'The Relational Model'    then 0.85
           else 0.50 end;
    for d in 1..3 loop
      ok := (abs(hashtext(r.qid::text || '-' || d::text)) % 100) < (p * 100);  -- repeatable pseudo-random
      insert into public.attempts (student_id, question_id, topic_id, course_id, university_id,
                                   selected_index, is_correct, attempt_date, created_at)
      values (stu, r.qid, r.tid, r.cid, v_uni,
              case when ok then r.ci else (r.ci + 1) % 4 end, ok,
              public.app_today() - d, now() - make_interval(days => d));
    end loop;
  end loop;

  raise notice 'Demo data created successfully.';
end
$seed$;

-- Quick summary (you should see 7 topics with their statuses)
select c.code, t.title as topic, t.status, count(q.id) as questions
from public.topics t
join public.courses c on c.id = t.course_id
left join public.questions q on q.topic_id = t.id
where c.code in ('CSC 301', 'CSC 303')
group by c.code, t.title, t.status, t.position
order by c.code, t.position;
