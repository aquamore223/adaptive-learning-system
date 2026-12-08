<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import { pct } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import CourseSelect from '$lib/components/CourseSelect.svelte';
  import Bar from '$lib/components/Bar.svelte';
  import StatusPill from '$lib/components/StatusPill.svelte';

  const letters = ['A', 'B', 'C', 'D'];
  let courses = [], courseId = '', overview = null, topicRows = [], qRows = [], loading = true, busy = false, error = '';

  const tone = (a) => (a === null ? 'not_started' : a < 0.6 ? 'weak' : a < 0.8 ? 'developing' : 'mastered');

  async function load() {
    if (!courseId) return;
    busy = true; error = '';
    try {
      [overview, topicRows, qRows] = await Promise.all([
        api.courseOverview(courseId), api.topicAnalytics(courseId), api.questionAnalytics(courseId)]);
    } catch (e) { error = e.message; }
    busy = false;
  }

  onMount(async () => {
    try {
      const all = await api.courses();
      courses = $profile.role === 'university_admin' ? all : all.filter((c) => c.lecturer_id === $profile.id);
      courseId = courses[0]?.id || '';
      await load();
    } catch (e) { error = e.message; }
    loading = false;
  });

  $: hardest = qRows.filter((r) => r.attempts > 0).slice(0, 8);
  $: hardTopics = topicRows.filter((t) => t.accuracy !== null && t.accuracy < 0.6).length;
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Cohort insight</span>
    <h1>Analytics</h1>
    <p class="muted">Identify difficult topics and questions. Figures are anonymous cohort totals, not individual student records.</p>
  </div>
  <CourseSelect {courses} bind:value={courseId} on:change={load} />
</div>

<Alert {error} />

{#if loading}
  <div class="grid c4" style="margin-bottom:1rem">
    {#each Array(4) as _}<div class="card"><div class="skeleton line" style="width:45%"></div><div class="skeleton line" style="width:70%"></div></div>{/each}
  </div>
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:80%"></div></div>
{:else if courses.length === 0}
  <div class="card empty">
    <div class="icon-tile brass"><Icon name="line-chart" size={23} /></div>
    <h2>No courses to analyse yet</h2>
    <p>Create a course and add released topics before cohort analytics become available.</p>
    <a class="btn" href="/lecturer/courses">Go to Courses &amp; Topics</a>
  </div>
{:else if overview}
  {#if busy}<div class="row small muted" style="margin-bottom:.7rem"><span class="spinner sm"></span> Refreshing figures…</div>{/if}

  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat">
      <span class="stat-icon"><Icon name="users" size={20} /></span>
      <div class="num">{overview.enrolled}</div>
      <div class="lab">Enrolled students</div>
      <div class="hint">On this course</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="zap" size={20} /></span>
      <div class="num">{overview.active_students}</div>
      <div class="lab">Active students</div>
      <div class="hint">Have at least one attempt</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="check-circle" size={20} /></span>
      <div class="num">{overview.attempts}</div>
      <div class="lab">Questions answered</div>
      <div class="hint">Across all students</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="target" size={20} /></span>
      <div class="num">{pct(overview.accuracy)}</div>
      <div class="lab">Cohort accuracy</div>
      <div class="hint">All recorded attempts</div>
    </div>
  </div>

  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>Topic difficulty</h2>
        <p class="muted small" style="margin:0">Released topics, ordered by your topic sequence. Accuracy below 60% is a useful teaching signal.</p>
      </div>
      {#if hardTopics}<span class="badge clay">{hardTopics} below 60%</span>{/if}
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Topic</th><th>Status</th><th>Questions</th><th>Students</th><th style="width:28%">Cohort accuracy</th><th>Attempts</th></tr></thead>
        <tbody>
          {#each topicRows as t}
            <tr>
              <td data-label="Topic"><b>{t.topic_title}</b></td>
              <td data-label="Status"><StatusPill status={t.status} /></td>
              <td data-label="Questions">{t.question_count}</td>
              <td data-label="Students">{t.students}</td>
              <td data-label="Accuracy">
                <div class="meter-row">
                  <Bar value={t.accuracy} tone={tone(t.accuracy)} />
                  <span class="small muted">{pct(t.accuracy)}</span>
                </div>
              </td>
              <td data-label="Attempts">{t.correct}/{t.attempts}</td>
            </tr>
          {:else}
            <tr><td colspan="6" class="muted">No topics for this course yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <div>
        <h2>Hardest questions</h2>
        <p class="muted small" style="margin:0">Lowest accuracy first. The most chosen wrong answer shows the misconception to address in class.</p>
      </div>
      <span class="badge">{hardest.length} shown</span>
    </div>

    {#if hardest.length === 0}
      <div class="empty">
        <div class="icon-tile"><Icon name="search" size={22} /></div>
        <h3>No attempts recorded yet</h3>
        <p>Once students answer released questions, the hardest ones will be listed here.</p>
      </div>
    {:else}
      <div class="table-wrap table-cards">
        <table>
          <thead><tr><th>Question</th><th>Topic</th><th>Accuracy</th><th>Attempts</th><th>Most chosen wrong answer</th></tr></thead>
          <tbody>
            {#each hardest as r}
              <tr>
                <td data-label="Question">{r.question_text}</td>
                <td data-label="Topic">{r.topic_title}</td>
                <td data-label="Accuracy"><span class="pill {tone(r.accuracy)}">{pct(r.accuracy)}</span></td>
                <td data-label="Attempts">{r.attempts}</td>
                <td data-label="Common wrong answer">{r.most_chosen_wrong === null ? '-' : letters[r.most_chosen_wrong]}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
  </div>
{/if}
