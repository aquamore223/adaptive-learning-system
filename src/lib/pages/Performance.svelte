<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { pct } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import CourseSelect from '$lib/components/CourseSelect.svelte';
  import Bar from '$lib/components/Bar.svelte';
  import MasteryPill from '$lib/components/MasteryPill.svelte';
  import StatusPill from '$lib/components/StatusPill.svelte';

  let courses = [], courseId = '', rows = [], history = [], loading = true, error = '';

  async function load() {
    loading = true; error = '';
    try { [rows, history] = await Promise.all([api.myPerformance(courseId || null), api.myHistory(15)]); }
    catch (e) { error = e.message; }
    loading = false;
  }
  onMount(async () => {
    try { courses = (await api.myEnrolments()).map((e) => e.courses).sort((a, b) => a.code.localeCompare(b.code)); } catch (e) { error = e.message; }
    await load();
  });

  $: attempts = rows.reduce((a, r) => a + Number(r.attempts), 0);
  $: correct = rows.reduce((a, r) => a + Number(r.correct), 0);
  $: overall = attempts ? correct / attempts : null;
  $: weak = rows.filter((r) => r.mastery === 'weak').length;
  $: mastered = rows.filter((r) => r.mastery === 'mastered').length;
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Progress</span>
    <h1>My performance</h1>
    <p class="muted">Accuracy per topic, based on your 20 most recent attempts in each topic. Recent work matters more than old work.</p>
  </div>
  <CourseSelect {courses} bind:value={courseId} allowAll on:change={load} label="Filter by course" />
</div>

<Alert {error} />

{#if loading}
  <div class="grid c4" style="margin-bottom:1rem">
    {#each Array(4) as _}<div class="card"><div class="skeleton line" style="width:45%"></div><div class="skeleton line" style="width:70%"></div></div>{/each}
  </div>
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:75%"></div></div>
{:else}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat">
      <span class="stat-icon"><Icon name="layers" size={20} /></span>
      <div class="num">{rows.length}</div>
      <div class="lab">Topics tracked</div>
      <div class="hint">Released topics in scope</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="check-circle" size={20} /></span>
      <div class="num">{attempts}</div>
      <div class="lab">Attempts recorded</div>
      <div class="hint">{correct} correct answers</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="target" size={20} /></span>
      <div class="num">{pct(overall)}</div>
      <div class="lab">Overall accuracy</div>
      <div class="hint">Across the topics shown</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="flame" size={20} /></span>
      <div class="num">{weak}</div>
      <div class="lab">Weak topics</div>
      <div class="hint">{mastered} mastered so far</div>
    </div>
  </div>

  <div class="card-head" style="margin-top:1.4rem">
    <div>
      <h2>Topic accuracy</h2>
      <p class="muted small" style="margin:0">A topic moves to Mastered at 80% or above across its recent attempts.</p>
    </div>
  </div>

  {#if rows.length === 0}
    <div class="card empty">
      <div class="icon-tile"><Icon name="bar-chart" size={23} /></div>
      <h2>No released topics yet</h2>
      <p>Once your lecturer releases a topic and you answer questions on it, accuracy will appear here.</p>
      <a class="btn ghost" href="/student/challenge">Start a challenge</a>
    </div>
  {:else}
    <div class="grid c2">
      {#each rows as r}
        <div class="card">
          <div class="course-top">
            <div>
              <span class="badge">{r.course_code}</span>
              <h3 style="margin:.5rem 0 0">{r.topic_title}</h3>
            </div>
            <MasteryPill mastery={r.mastery} />
          </div>

          <div class="meter-row" style="margin-top:.7rem">
            <div class="meter-top"><span class="muted">Accuracy</span><span>{pct(r.accuracy)}</span></div>
            <Bar value={r.accuracy} tone={r.mastery} />
          </div>

          <div class="row between" style="margin-top:.7rem">
            <StatusPill status={r.status} />
            <span class="small muted">{r.correct}/{r.attempts} correct</span>
          </div>
        </div>
      {/each}
    </div>
  {/if}

  <div class="card" style="margin-top:1rem">
    <div class="card-head"><h2>Recent attempts</h2><span class="badge">Last {history.length}</span></div>
    {#if history.length === 0}
      <div class="empty">
        <div class="icon-tile brass"><Icon name="clock" size={22} /></div>
        <h3>No attempts yet</h3>
        <p>Take your first daily challenge to start building a record.</p>
        <a class="btn" href="/student/challenge">Start a challenge</a>
      </div>
    {:else}
      <div class="timeline">
        {#each history as h}
          <div class="timeline-item">
            <div class="timeline-dot" class:bad={!h.is_correct}>
              <Icon name={h.is_correct ? 'check' : 'x'} size={16} />
            </div>
            <div class="timeline-body">
              <div class="row between">
                <b>{h.topics?.title || 'Topic'}</b>
                <span class="badge {h.is_correct ? 'forest' : 'clay'}">{h.is_correct ? 'Correct' : 'Incorrect'}</span>
              </div>
              <span>{h.courses?.code || '-'} · {new Date(h.created_at).toLocaleString()}</span>
            </div>
          </div>
        {/each}
      </div>
    {/if}
  </div>
{/if}
