<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import { STATUS_LABEL, pct } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const statuses = ['not_taught', 'current', 'taught'];
  const panels = [
    ['setup', 'Course setup', 'settings'],
    ['content', 'Lessons & materials', 'book-open'],
    ['students', 'Students & feedback', 'users']
  ];

  let courses = [], departments = [], programmes = [], sessions = [], topics = [], qCounts = {};
  let lessons = [], roster = [], feedback = [];
  let courseId = '', panel = 'setup';
  let loading = true, error = '', success = '';

  let form = {
    code: '', title: '', department_id: '', programme_id: '', session_id: '',
    level: 300, semester: 'First'
  };
  let topicTitle = '';
  let editingId = null, editingTitle = '';

  let editingLesson = null;
  let lessonForm = blankLesson();
  let feedbackDrafts = {};

  function blankLesson() {
    return { title: '', notes: '', resource_url: '', topic_id: '', is_published: false };
  }

  $: mine = $profile.role === 'university_admin' ? courses : courses.filter((c) => c.lecturer_id === $profile.id);
  $: current = mine.find((c) => c.id === courseId);
  $: eligible = topics.filter((t) => t.status !== 'not_taught').length;
  $: publishedLessons = lessons.filter((l) => l.is_published).length;
  $: feedbackByStudent = feedback.reduce((acc, f) => {
    if (!acc[f.student_id]) acc[f.student_id] = [];
    acc[f.student_id].push(f);
    return acc;
  }, {});

  async function loadCourses() {
    courses = await api.courses();
    const own = $profile.role === 'university_admin' ? courses : courses.filter((c) => c.lecturer_id === $profile.id);
    if (!own.find((c) => c.id === courseId)) courseId = own[0]?.id || '';
  }

  async function loadCourseData() {
    if (!courseId) {
      topics = []; qCounts = {}; lessons = []; roster = []; feedback = [];
      return;
    }
    const [ts, qs, ls, rs, fs] = await Promise.all([
      api.topics(courseId),
      api.questions(courseId),
      api.lessons(courseId),
      api.courseRoster(courseId),
      api.courseFeedback(courseId)
    ]);
    topics = ts;
    qCounts = qs.reduce((a, q) => ({ ...a, [q.topic_id]: (a[q.topic_id] || 0) + 1 }), {});
    lessons = ls;
    roster = rs;
    feedback = fs;
    const drafts = {};
    roster.forEach((r) => { drafts[r.student_id] = feedbackDrafts[r.student_id] || ''; });
    feedbackDrafts = drafts;
  }

  async function run(fn, msg) {
    error = ''; success = '';
    try {
      const out = await fn();
      if (msg) success = typeof msg === 'function' ? msg(out) : msg;
    } catch (e) {
      error = e.message;
    }
  }

  onMount(async () => {
    await run(async () => {
      [departments, programmes, sessions] = await Promise.all([
        api.departments(),
        api.programmes(),
        api.sessions()
      ]);
      await loadCourses();
      await loadCourseData();
    });
    const currentSession = sessions.find((s) => s.is_current);
    form.department_id = $profile.department_id || departments[0]?.id || '';
    form.programme_id = $profile.programme_id || programmes[0]?.id || '';
    form.session_id = currentSession?.id || sessions[0]?.id || '';
    loading = false;
  });

  async function selectCourse() {
    await run(loadCourseData);
  }

  const createCourse = () => run(async () => {
    if (!form.department_id) throw new Error('Create a department first (Administration → Academic structure).');
    const created = await api.createCourse({
      ...form,
      code: form.code.trim().toUpperCase(),
      title: form.title.trim(),
      level: Number(form.level),
      programme_id: form.programme_id || null,
      session_id: form.session_id || null,
      lecturer_id: $profile.id
    });
    form = { ...form, code: '', title: '' };
    await loadCourses();
    courseId = created.id;
    await loadCourseData();
  }, 'Course created as a draft. Publish it when you are ready for students to see it.');

  const deleteCourse = () => {
    if (!confirm(`Delete ${current.code} and ALL its topics, lessons and questions?`)) return;
    run(async () => {
      await api.deleteCourse(courseId);
      courseId = '';
      await loadCourses();
      await loadCourseData();
    }, 'Course deleted.');
  };

  const togglePublish = () => run(async () => {
    await api.updateCourse(courseId, {
      is_published: !current.is_published,
      published_at: current.is_published ? null : new Date().toISOString()
    });
    await loadCourses();
  }, current.is_published ? 'Course moved back to draft.' : 'Course published. Students can now see it and its published lessons.');

  const toggleRegistration = () => run(async () => {
    await api.updateCourse(courseId, { registration_open: !current.registration_open });
    await loadCourses();
  }, current.registration_open ? 'Registration closed.' : 'Registration opened for eligible students.');

  const toggleAnswers = () => run(async () => {
    await api.updateCourse(courseId, { show_answers: !current.show_answers });
    await loadCourses();
  }, current.show_answers ? 'Correct answers hidden after each attempt.' : 'Correct answers and explanations shown after each attempt.');

  const addTopic = () => run(async () => {
    const t = topicTitle.trim();
    if (!t) return;
    const pos = topics.reduce((m, x) => Math.max(m, x.position), 0) + 1;
    await api.createTopic({ course_id: courseId, title: t, position: pos, status: 'not_taught' });
    topicTitle = '';
    await loadCourseData();
  }, 'Topic added with status Not Taught.');

  const setStatus = (t, status) => {
    if (t.status === status) return;
    run(async () => {
      await api.updateTopic(t.id, { status });
      await loadCourseData();
    }, `“${t.title}” is now ${STATUS_LABEL[status]}.`);
  };

  const saveTitle = (t) => run(async () => {
    await api.updateTopic(t.id, { title: editingTitle.trim() });
    editingId = null;
    await loadCourseData();
  }, 'Topic renamed.');

  const removeTopic = (t) => {
    if (!confirm(`Delete topic “${t.title}” and its questions?`)) return;
    run(async () => {
      await api.deleteTopic(t.id);
      await loadCourseData();
    }, 'Topic deleted.');
  };

  function startLesson(l = null) {
    editingLesson = l?.id || null;
    lessonForm = l
      ? {
          title: l.title,
          notes: l.notes || '',
          resource_url: l.resource_url || '',
          topic_id: l.topic_id || '',
          is_published: l.is_published
        }
      : blankLesson();
  }

  const saveLesson = () => run(async () => {
    const title = lessonForm.title.trim();
    if (!title) throw new Error('Give the lesson a title.');
    const wasEditing = !!editingLesson;
    const payload = {
      title,
      notes: lessonForm.notes || '',
      resource_url: lessonForm.resource_url.trim() || null,
      topic_id: lessonForm.topic_id || null,
      is_published: !!lessonForm.is_published
    };
    if (wasEditing) {
      await api.updateLesson(editingLesson, payload);
    } else {
      await api.createLesson({
        ...payload,
        course_id: courseId,
        position: lessons.reduce((m, x) => Math.max(m, x.position), 0) + 1
      });
    }
    startLesson();
    await loadCourseData();
    return wasEditing;
  }, (wasEditing) => (wasEditing ? 'Lesson updated.' : 'Lesson added.'));

  const toggleLesson = (l) => run(async () => {
    await api.updateLesson(l.id, { is_published: !l.is_published });
    await loadCourseData();
  }, l.is_published ? 'Lesson hidden from students.' : 'Lesson published.');

  const removeLesson = (l) => {
    if (!confirm(`Delete the lesson “${l.title}”?`)) return;
    run(async () => {
      await api.deleteLesson(l.id);
      await loadCourseData();
    }, 'Lesson deleted.');
  };

  const sendFeedback = (student) => run(async () => {
    const body = (feedbackDrafts[student.student_id] || '').trim();
    if (!body) throw new Error('Write a feedback note first.');
    await api.createFeedback({ course_id: courseId, student_id: student.student_id, body });
    feedbackDrafts = { ...feedbackDrafts, [student.student_id]: '' };
    await loadCourseData();
  }, (name) => `Feedback sent to ${name}.`);

  const removeFeedback = (f) => {
    if (!confirm('Delete this feedback note?')) return;
    run(async () => {
      await api.deleteFeedback(f.id);
      await loadCourseData();
    }, 'Feedback deleted.');
  };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Teaching</span>
    <h1>Courses &amp; content</h1>
    <p class="muted">Publish courses, release topics, add lessons and materials, and give enrolled students feedback.</p>
  </div>
</div>

<Alert {error} {success} />

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>
{:else}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>Create a course</h2>
        <p class="muted small" style="margin:0">New courses start as drafts assigned to you. Publish when the outline is ready.</p>
      </div>
      <span class="icon-tile"><Icon name="plus" size={21} /></span>
    </div>
    <form class="form-grid" on:submit|preventDefault={createCourse}>
      <div><label for="cc">Course code</label><input id="cc" bind:value={form.code} placeholder="CSC 305" required /></div>
      <div><label for="ct">Title</label><input id="ct" bind:value={form.title} placeholder="Operating Systems" required /></div>
      <div>
        <label for="cd">Department</label>
        <select id="cd" bind:value={form.department_id} required>
          {#each departments as d}<option value={d.id}>{d.name}</option>{/each}
        </select>
      </div>
      <div>
        <label for="cp">Programme (optional)</label>
        <select id="cp" bind:value={form.programme_id}>
          <option value="">All programmes</option>
          {#each programmes as p}<option value={p.id}>{p.name}</option>{/each}
        </select>
      </div>
      <div>
        <label for="csn">Academic session</label>
        <select id="csn" bind:value={form.session_id}>
          <option value="">No session</option>
          {#each sessions as s}<option value={s.id}>{s.name}{s.is_current ? ' (current)' : ''}</option>{/each}
        </select>
      </div>
      <div>
        <label for="cl">Level</label>
        <select id="cl" bind:value={form.level}>{#each [100, 200, 300, 400, 500] as l}<option value={l}>{l} level</option>{/each}</select>
      </div>
      <div>
        <label for="cs">Semester</label>
        <select id="cs" bind:value={form.semester}><option>First</option><option>Second</option></select>
      </div>
      <button class="btn"><Icon name="plus" size={16} /> Add course</button>
    </form>
  </div>

  {#if mine.length === 0}
    <div class="card empty">
      <div class="icon-tile brass"><Icon name="layers" size={23} /></div>
      <h2>No courses yet</h2>
      <p>Create your first course above, then add topics, lessons and questions.</p>
    </div>
  {:else}
    <div class="card">
      <div class="card-head">
        <div class="field" style="margin:0;min-width:280px">
          <label for="cs2">Manage course</label>
          <select id="cs2" bind:value={courseId} on:change={selectCourse}>
            {#each mine as c}<option value={c.id}>{c.code} - {c.title}{c.is_published ? '' : ' (draft)'}</option>{/each}
          </select>
        </div>
        <button class="btn danger sm" type="button" on:click={deleteCourse}>
          <Icon name="trash" size={15} /> Delete course
        </button>
      </div>

      {#if current}
        <div class="row" style="margin-bottom:1rem">
          <span class="badge brass">{current.code}</span>
          <span class="muted small">{current.title} · {current.level} level · {current.semester} semester</span>
          <span class="badge {current.is_published ? 'forest' : 'clay'}">{current.is_published ? 'Published' : 'Draft'}</span>
          <span class="badge {current.registration_open ? 'brass' : ''}">{current.registration_open ? 'Registration open' : 'Registration closed'}</span>
          <span class="spacer"></span>
          <span class="badge forest">{eligible}/{topics.length} topics released</span>
        </div>

        <div class="form-grid" style="margin-bottom:1rem">
          <button class="btn {current.is_published ? 'ghost' : ''}" type="button" on:click={togglePublish}>
            <Icon name={current.is_published ? 'eye-off' : 'play'} size={16} />
            {current.is_published ? 'Move back to draft' : 'Publish course'}
          </button>
          <button class="btn {current.registration_open ? 'ghost' : ''}" type="button" on:click={toggleRegistration}>
            <Icon name={current.registration_open ? 'lock' : 'check-circle'} size={16} />
            {current.registration_open ? 'Close registration' : 'Open registration'}
          </button>
          <button class="btn ghost" type="button" on:click={toggleAnswers}>
            <Icon name={current.show_answers ? 'eye-off' : 'eye'} size={16} />
            {current.show_answers ? 'Hide correct answers' : 'Show correct answers'}
          </button>
        </div>

        <div class="seg" style="margin-bottom:1rem;flex-wrap:wrap">
          {#each panels as [key, label, icon]}
            <button type="button" class="taught" class:on={panel === key} on:click={() => (panel = key)}>
              <Icon name={icon} size={14} /> {label}
            </button>
          {/each}
        </div>

        {#if panel === 'setup'}
          <h3>Topics and teaching status</h3>
          <p class="muted small">Only <b>Current</b> and <b>Taught / Completed</b> topics reach the daily challenge.</p>
          <div class="table-wrap table-cards">
            <table>
              <thead><tr><th>#</th><th>Topic</th><th>Questions</th><th>Teaching status</th><th><span class="sr-only">Actions</span></th></tr></thead>
              <tbody>
                {#each topics as t}
                  <tr>
                    <td data-label="#">{t.position}</td>
                    <td data-label="Topic">
                      {#if editingId === t.id}
                        <div class="row">
                          <input bind:value={editingTitle} style="min-width:190px" />
                          <button class="btn sm" type="button" on:click={() => saveTitle(t)}>Save</button>
                          <button class="btn ghost sm" type="button" on:click={() => (editingId = null)}>Cancel</button>
                        </div>
                      {:else}<b>{t.title}</b>{/if}
                    </td>
                    <td data-label="Questions">{qCounts[t.id] || 0}</td>
                    <td data-label="Status">
                      <div class="seg">
                        {#each statuses as s}
                          <button type="button" class={s} class:on={t.status === s} on:click={() => setStatus(t, s)}>{STATUS_LABEL[s]}</button>
                        {/each}
                      </div>
                    </td>
                    <td data-label="">
                      <div class="row end">
                        <button class="btn ghost sm" type="button" on:click={() => { editingId = t.id; editingTitle = t.title; }}>
                          <Icon name="pencil" size={14} /> Rename
                        </button>
                        <button class="btn ghost sm" type="button" on:click={() => removeTopic(t)}>
                          <Icon name="trash" size={14} /> Delete
                        </button>
                      </div>
                    </td>
                  </tr>
                {:else}
                  <tr><td colspan="5" class="muted">No topics yet. Add the first topic below.</td></tr>
                {/each}
              </tbody>
            </table>
          </div>

          <form class="row" style="margin-top:1rem" on:submit|preventDefault={addTopic}>
            <input bind:value={topicTitle} placeholder="New topic title, e.g. Hash Tables" style="flex:1;min-width:220px" />
            <button class="btn"><Icon name="plus" size={16} /> Add topic</button>
          </form>

        {:else if panel === 'content'}
          <div class="card-head">
            <div>
              <h3 style="margin:0">Lessons &amp; materials</h3>
              <p class="muted small" style="margin:0">{publishedLessons} of {lessons.length} lesson{lessons.length === 1 ? '' : 's'} visible to students.</p>
            </div>
            <span class="icon-tile brass"><Icon name="book-open" size={21} /></span>
          </div>

          <div class="table-wrap table-cards" style="margin-bottom:1rem">
            <table>
              <thead><tr><th>Title</th><th>Topic</th><th>Material</th><th>Status</th><th><span class="sr-only">Actions</span></th></tr></thead>
              <tbody>
                {#each lessons as l}
                  <tr>
                    <td data-label="Title"><b>{l.title}</b>{#if l.notes}<div class="small muted">{l.notes.slice(0, 100)}{l.notes.length > 100 ? '…' : ''}</div>{/if}</td>
                    <td data-label="Topic">{l.topics?.title || 'General'}</td>
                    <td data-label="Material">
                      {#if l.resource_url}<a class="inline-link small" href={l.resource_url} target="_blank" rel="noopener">Open link</a>{:else}<span class="muted small">Notes only</span>{/if}
                    </td>
                    <td data-label="Status">
                      <button class="chip" class:on={l.is_published} type="button" on:click={() => toggleLesson(l)}>
                        {l.is_published ? 'Published' : 'Draft'}
                      </button>
                    </td>
                    <td data-label="">
                      <div class="row end">
                        <button class="btn ghost sm" type="button" on:click={() => startLesson(l)}><Icon name="pencil" size={14} /> Edit</button>
                        <button class="btn ghost sm" type="button" on:click={() => removeLesson(l)}><Icon name="trash" size={14} /> Delete</button>
                      </div>
                    </td>
                  </tr>
                {:else}
                  <tr><td colspan="5" class="muted">No lessons yet. Add notes or a resource link below.</td></tr>
                {/each}
              </tbody>
            </table>
          </div>

          <div class="card flat tint" style="padding:1rem">
            <div class="card-head">
              <h4 style="margin:0">{editingLesson ? 'Edit lesson' : 'New lesson'}</h4>
              {#if editingLesson}<button class="btn ghost sm" type="button" on:click={() => startLesson()}>Cancel edit</button>{/if}
            </div>
            <div class="form-grid">
              <div><label for="lt">Title</label><input id="lt" bind:value={lessonForm.title} placeholder="e.g. Process scheduling" /></div>
              <div>
                <label for="ltp">Topic (optional)</label>
                <select id="ltp" bind:value={lessonForm.topic_id}>
                  <option value="">General course material</option>
                  {#each topics as t}<option value={t.id}>{t.title}</option>{/each}
                </select>
              </div>
              <div><label for="lu">Resource link (optional)</label><input id="lu" type="url" bind:value={lessonForm.resource_url} placeholder="https://…" /></div>
              <div>
                <label for="lpub">Visibility</label>
                <select id="lpub" bind:value={lessonForm.is_published}>
                  <option value={false}>Draft — staff only</option>
                  <option value={true}>Published — enrolled students</option>
                </select>
              </div>
            </div>
            <div class="field">
              <label for="ln">Notes</label>
              <textarea id="ln" rows="4" bind:value={lessonForm.notes} placeholder="Explain the concept, add examples or a summary…"></textarea>
            </div>
            <button class="btn" type="button" on:click={saveLesson}>
              <Icon name={editingLesson ? 'check' : 'plus'} size={16} /> {editingLesson ? 'Save lesson' : 'Add lesson'}
            </button>
          </div>

        {:else}
          <div class="card-head">
            <div>
              <h3 style="margin:0">Enrolled students</h3>
              <p class="muted small" style="margin:0">Scores and feedback are private to you and the student.</p>
            </div>
            <span class="icon-tile"><Icon name="users" size={21} /></span>
          </div>

          <div class="table-wrap table-cards">
            <table>
              <thead><tr><th>Student</th><th>Matric</th><th>Level / Programme</th><th>Attempts</th><th>Accuracy</th><th>Last active</th><th>Feedback</th></tr></thead>
              <tbody>
                {#each roster as s}
                  <tr>
                    <td data-label="Student"><b>{s.full_name || '—'}</b><div class="small muted">{s.email}</div></td>
                    <td data-label="Matric">{s.matric_no || '—'}</td>
                    <td data-label="Level / Programme">{s.level || '—'}<div class="small muted">{s.programme_name || '—'}</div></td>
                    <td data-label="Attempts">{s.attempts}</td>
                    <td data-label="Accuracy">{s.accuracy == null ? '—' : pct(s.accuracy)}</td>
                    <td data-label="Last active">{s.last_active ? new Date(s.last_active).toLocaleDateString() : '—'}</td>
                    <td data-label="Feedback">
                      {#if feedbackByStudent[s.student_id]?.length}
                        <div class="stack" style="gap:.35rem">
                          {#each feedbackByStudent[s.student_id] as f}
                            <div class="row between" style="gap:.5rem;align-items:flex-start">
                              <span class="small">{f.body}</span>
                              <button class="btn ghost sm" type="button" on:click={() => removeFeedback(f)} aria-label="Delete feedback">
                                <Icon name="trash" size={13} />
                              </button>
                            </div>
                          {/each}
                        </div>
                      {/if}
                      <div class="row" style="gap:.4rem;margin-top:.4rem;flex-wrap:nowrap">
                        <input bind:value={feedbackDrafts[s.student_id]} placeholder="Private note…" aria-label={'Feedback for ' + (s.full_name || s.email)} style="min-width:140px" />
                        <button class="btn sm" type="button" on:click={() => sendFeedback(s)}>
                          <Icon name="mail" size={13} /> Send
                        </button>
                      </div>
                    </td>
                  </tr>
                {:else}
                  <tr><td colspan="7" class="muted">No students are enrolled in this course yet.</td></tr>
                {/each}
              </tbody>
            </table>
          </div>
        {/if}
      {/if}
    </div>
  {/if}
{/if}
