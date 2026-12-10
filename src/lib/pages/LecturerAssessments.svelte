<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import { pct, assessmentPhase, scorePercent } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import CourseSelect from '$lib/components/CourseSelect.svelte';

  const pad = (n) => String(n).padStart(2, '0');
  const toLocalInput = (iso) => {
    if (!iso) return '';
    const d = new Date(iso);
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
  };
  const toIso = (value) => (value ? new Date(value).toISOString() : null);
  const inHours = (h) => toLocalInput(new Date(Date.now() + h * 3600 * 1000).toISOString());

  const blank = () => ({
    id: null,
    title: '',
    instructions: '',
    opens_at: inHours(0),
    closes_at: inHours(24),
    duration_minutes: 30,
    pass_mark: 50,
    show_answers: true,
    is_published: false,
    question_ids: []
  });

  let courses = [], courseId = '', assessments = [], questions = [];
  let form = blank(), attemptsLocked = false;
  let resultsFor = null, results = [], loadingResults = false;
  let loading = true, saving = false, error = '', success = '';

  $: selectedCourse = courses.find((c) => c.id === courseId) || null;

  const run = async (fn, message) => {
    error = ''; success = '';
    try {
      await fn();
      if (message) success = typeof message === 'function' ? message() : message;
    } catch (e) {
      error = e.message;
    }
  };

  async function loadCourse() {
    resultsFor = null; results = [];
    if (!courseId) { assessments = []; questions = []; form = blank(); return; }
    [assessments, questions] = await Promise.all([
      api.courseAssessments(courseId),
      api.questions(courseId)
    ]);
    form = blank();
    attemptsLocked = false;
  }

  onMount(async () => {
    await run(async () => {
      const all = await api.courses();
      courses = $profile.role === 'university_admin'
        ? all
        : all.filter((c) => c.lecturer_id === $profile.id);
      courseId = courses[0]?.id || '';
      await loadCourse();
    });
    loading = false;
  });

  async function edit(a) {
    await run(async () => {
      const paper = await api.assessmentQuestions(a.id);
      attemptsLocked = a.attempts > 0;
      form = {
        id: a.id,
        title: a.title,
        instructions: a.instructions || '',
        opens_at: toLocalInput(a.opens_at),
        closes_at: toLocalInput(a.closes_at),
        duration_minutes: a.duration_minutes,
        pass_mark: a.pass_mark,
        show_answers: a.show_answers,
        is_published: a.is_published,
        question_ids: paper.map((row) => row.question_id)
      };
      window.scrollTo({ top: 0, behavior: 'smooth' });
    });
  }

  function cancelEdit() {
    form = blank();
    attemptsLocked = false;
    error = ''; success = '';
  }

  async function save() {
    saving = true;
    await run(async () => {
      if (!form.title.trim()) throw new Error('Give the assessment a title.');
      if (!form.opens_at || !form.closes_at) throw new Error('Set when the assessment opens and closes.');
      if (new Date(form.closes_at) <= new Date(form.opens_at)) {
        throw new Error('The closing time must be after the opening time.');
      }
      if (!form.question_ids.length) throw new Error('Choose at least one question from the course bank.');

      const payload = {
        course_id: courseId,
        title: form.title.trim(),
        instructions: form.instructions.trim(),
        opens_at: toIso(form.opens_at),
        closes_at: toIso(form.closes_at),
        duration_minutes: Number(form.duration_minutes),
        pass_mark: Number(form.pass_mark),
        show_answers: form.show_answers,
        is_published: form.is_published
      };

      let id = form.id;
      if (id) {
        await api.updateAssessment(id, payload);
      } else {
        const created = await api.createAssessment(payload);
        id = created.id;
      }
      if (!attemptsLocked) await api.setAssessmentQuestions(id, form.question_ids);
      form = blank();
      attemptsLocked = false;
      await loadCourse();
    }, form.id ? 'Assessment updated.' : 'Assessment created.');
    saving = false;
  }

  const togglePublish = (a) => run(async () => {
    await api.updateAssessment(a.id, { is_published: !a.is_published });
    await loadCourse();
  }, a.is_published ? 'Assessment hidden from students.' : 'Assessment published.');

  const remove = (a) => {
    if (!confirm(`Delete “${a.title}” and all of its attempts?`)) return;
    run(async () => {
      await api.deleteAssessment(a.id);
      if (resultsFor === a.id) resultsFor = null;
      await loadCourse();
    }, 'Assessment deleted.');
  };

  const showResults = (a) => run(async () => {
    resultsFor = a.id;
    loadingResults = true;
    results = await api.assessmentResults(a.id);
    loadingResults = false;
  });

  const toggleQuestion = (id) => {
    form.question_ids = form.question_ids.includes(id)
      ? form.question_ids.filter((q) => q !== id)
      : [...form.question_ids, id];
  };
  const selectAll = () => { form.question_ids = questions.map((q) => q.id); };
  const clearAll = () => { form.question_ids = []; };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Assessment</span>
    <h1>Timed assessments</h1>
    <p class="muted">Build a graded paper from the course question bank, set a window and duration, and release results after the assessment closes.</p>
  </div>
  <CourseSelect {courses} bind:value={courseId} on:change={() => run(loadCourse)} />
</div>

<Alert {error} {success} />

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>
{:else if courses.length === 0}
  <div class="card empty">
    <div class="icon-tile brass"><Icon name="file-text" size={23} /></div>
    <h2>Create a course first</h2>
    <p>Assessments are built from a course question bank. Start by creating a course and adding questions.</p>
    <a class="btn" href="/lecturer/courses">Go to Courses &amp; Topics <Icon name="arrow-right" size={16} /></a>
  </div>
{:else}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>{form.id ? 'Edit assessment' : 'New assessment'}</h2>
        <p class="muted small" style="margin:0">
          Each student gets one attempt. Answers are auto-scored on submit.
          {#if selectedCourse}Questions come from {selectedCourse.code}.{/if}
        </p>
      </div>
      <span class="icon-tile brass"><Icon name={form.id ? 'pencil' : 'clock'} size={21} /></span>
    </div>

    {#if questions.length === 0}
      <p class="muted">This course has no questions yet. <a class="inline-link" href="/lecturer/questions">Add questions to the bank</a> first.</p>
    {:else}
      {#if attemptsLocked}
        <div class="alert info">Students have started this assessment. The window, duration, pass mark and question set are locked.</div>
      {/if}

      <form on:submit|preventDefault={save}>
        <div class="form-grid">
          <div>
            <label for="at">Title</label>
            <input id="at" bind:value={form.title} placeholder="e.g. Mid-semester test" required />
          </div>
          <div>
            <label for="ad">Duration (minutes)</label>
            <input id="ad" type="number" min="1" max="240" bind:value={form.duration_minutes} disabled={attemptsLocked} required />
          </div>
          <div>
            <label for="ap">Pass mark (%)</label>
            <input id="ap" type="number" min="0" max="100" bind:value={form.pass_mark} disabled={attemptsLocked} required />
          </div>
        </div>

        <div class="form-grid">
          <div>
            <label for="ao">Opens at</label>
            <input id="ao" type="datetime-local" bind:value={form.opens_at} disabled={attemptsLocked} required />
          </div>
          <div>
            <label for="ac">Closes at</label>
            <input id="ac" type="datetime-local" bind:value={form.closes_at} disabled={attemptsLocked} required />
          </div>
        </div>

        <div class="field">
          <label for="ai">Instructions</label>
          <textarea id="ai" bind:value={form.instructions} placeholder="Anything students should know before they begin."></textarea>
        </div>

        <div class="row" style="margin:.75rem 0">
          <label class="row" style="margin:0;font-weight:600">
            <input type="checkbox" style="width:auto" bind:checked={form.show_answers} />
            Reveal correct answers after the window closes
          </label>
          <label class="row" style="margin:0;font-weight:600">
            <input type="checkbox" style="width:auto" bind:checked={form.is_published} />
            Publish to students
          </label>
        </div>

        <div class="card-head" style="margin-top:1rem">
          <div>
            <h3 style="margin:0">Questions <span class="badge">{form.question_ids.length}</span></h3>
            <p class="muted small" style="margin:0">Select questions from this course. Order follows the question bank.</p>
          </div>
          {#if !attemptsLocked}
            <div class="row">
              <button class="btn ghost sm" type="button" on:click={selectAll}>Select all</button>
              <button class="btn ghost sm" type="button" on:click={clearAll}>Clear</button>
            </div>
          {/if}
        </div>

        <div class="table-wrap table-cards" style="margin-bottom:1rem">
          <table>
            <thead><tr><th>Include</th><th>Question</th><th>Topic</th></tr></thead>
            <tbody>
              {#each questions as q}
                <tr>
                  <td data-label="Include">
                    <input
                      type="checkbox"
                      style="width:auto"
                      aria-label={`Include question: ${q.text}`}
                      checked={form.question_ids.includes(q.id)}
                      disabled={attemptsLocked}
                      on:change={() => toggleQuestion(q.id)}
                    />
                  </td>
                  <td data-label="Question">{q.text}</td>
                  <td data-label="Topic">{q.topics?.title || 'General'}</td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>

        <div class="row">
          <button class="btn" disabled={saving}>
            {#if form.id}<Icon name="check" size={16} /> Save changes{:else}<Icon name="plus" size={16} /> Create assessment{/if}
          </button>
          {#if form.id}<button type="button" class="btn ghost" on:click={cancelEdit}>Cancel edit</button>{/if}
        </div>
      </form>
    {/if}
  </div>

  <div class="card">
    <div class="card-head">
      <div><h2>Course assessments <span class="badge">{assessments.length}</span></h2></div>
    </div>

    {#if assessments.length === 0}
      <div class="empty">
        <div class="icon-tile"><Icon name="clock" size={22} /></div>
        <h3>No assessments yet</h3>
        <p>Create the first timed assessment using the form above.</p>
      </div>
    {:else}
      <div class="table-wrap table-cards">
        <table>
          <thead><tr><th>Assessment</th><th>Window</th><th>Questions</th><th>Participation</th><th>Average</th><th>Status</th><th><span class="sr-only">Actions</span></th></tr></thead>
          <tbody>
            {#each assessments as a}
              {@const phase = assessmentPhase(a)}
              <tr>
                <td data-label="Assessment"><b>{a.title}</b><div class="small muted">{a.duration_minutes} min · pass {a.pass_mark}%</div></td>
                <td data-label="Window">
                  <div class="small">{new Date(a.opens_at).toLocaleString()}</div>
                  <div class="small muted">to {new Date(a.closes_at).toLocaleString()}</div>
                </td>
                <td data-label="Questions">{a.question_count}</td>
                <td data-label="Participation">{a.submitted}/{a.attempts} submitted</td>
                <td data-label="Average">{pct(a.average)}</td>
                <td data-label="Status">
                  <span class="badge {a.is_published ? 'forest' : ''}">{a.is_published ? 'Published' : 'Draft'}</span>
                  <div class="small muted" style="margin-top:.25rem">
                    {phase === 'upcoming' ? 'Upcoming' : phase === 'open' ? 'Open now' : 'Closed'}
                  </div>
                </td>
                <td data-label="">
                  <div class="row end">
                    <button class="btn ghost sm" type="button" on:click={() => showResults(a)}>
                      <Icon name="bar-chart" size={14} /> Results
                    </button>
                    <button class="btn ghost sm" type="button" on:click={() => edit(a)}>
                      <Icon name="pencil" size={14} /> Edit
                    </button>
                    <button class="btn ghost sm" type="button" on:click={() => togglePublish(a)}>
                      <Icon name={a.is_published ? 'eye-off' : 'play'} size={14} />
                      {a.is_published ? 'Unpublish' : 'Publish'}
                    </button>
                    <button class="btn ghost sm" type="button" on:click={() => remove(a)}>
                      <Icon name="trash" size={14} /> Delete
                    </button>
                  </div>
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
  </div>

  {#if resultsFor}
    {@const assessment = assessments.find((a) => a.id === resultsFor)}
    <div class="card" style="margin-top:1rem">
      <div class="card-head">
        <div>
          <h2>Results · {assessment?.title || 'Assessment'}</h2>
          <p class="muted small" style="margin:0">Every attempt is auto-scored. Releasing answers depends on the closing time and the reveal setting.</p>
        </div>
        <button class="btn ghost sm" type="button" on:click={() => (resultsFor = null)}>Close</button>
      </div>

      {#if loadingResults}
        <div class="skeleton line"></div>
      {:else if results.length === 0}
        <div class="empty">
          <div class="icon-tile"><Icon name="users" size={22} /></div>
          <h3>No attempts yet</h3>
          <p>Students appear here once they start the assessment.</p>
        </div>
      {:else}
        <div class="table-wrap table-cards">
          <table>
            <thead><tr><th>Student</th><th>Matric</th><th>Submitted</th><th>Score</th><th>Percentage</th><th>Outcome</th></tr></thead>
            <tbody>
              {#each results as r}
                {@const percent = scorePercent(r.score, r.total)}
                <tr>
                  <td data-label="Student"><b>{r.full_name}</b><div class="small muted">{r.email}</div></td>
                  <td data-label="Matric">{r.matric_no || '-'}</td>
                  <td data-label="Submitted">{r.submitted_at ? new Date(r.submitted_at).toLocaleString() : 'In progress'}</td>
                  <td data-label="Score">{r.score ?? '-'} / {r.total ?? '-'}</td>
                  <td data-label="Percentage">{percent === null ? '-' : `${Math.round(percent)}%`}</td>
                  <td data-label="Outcome">
                    {#if r.passed === true}<span class="badge forest">Passed</span>
                    {:else if r.passed === false}<span class="badge clay">Not passed</span>
                    {:else}<span class="muted small">Pending</span>{/if}
                  </td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      {/if}
    </div>
  {/if}
{/if}
