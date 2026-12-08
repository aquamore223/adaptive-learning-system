<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import { pct } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import MasteryPill from '$lib/components/MasteryPill.svelte';
  import Bar from '$lib/components/Bar.svelte';

  let stats = null, recs = [], enrolled = [], feedback = [], loading = true, error = '';

  onMount(async () => {
    try {
      [stats, recs, enrolled, feedback] = await Promise.all([
        api.myStats(),
        api.myRecommendations(5),
        api.myEnrolments(),
        api.myFeedback(6).catch(() => [])
      ]);
    } catch (e) { error = e.message; }
    loading = false;
  });

  $: first = ($profile.full_name || 'student').split(' ')[0];
  $: hour = new Date().getHours();
  $: greeting = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
  $: note = stats && stats.streak_days >= 3
    ? 'Your streak is alive — a short session keeps it going.'
    : 'Short daily practice beats last-minute cramming.';
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Student dashboard</span>
    <h1>{greeting}, {first}.</h1>
    <p class="muted">{note} Only topics your lecturer has released appear in your practice.</p>
  </div>
  <a class="btn lg" href="/student/challenge">
    <Icon name="play" size={17} /> Start today’s challenge
  </a>
</div>

<Alert {error} />

{#if loading}
  <div class="grid c4" style="margin-bottom:1rem">
    {#each Array(4) as _}<div class="card"><div class="skeleton line" style="width:45%"></div><div class="skeleton line" style="width:70%"></div></div>{/each}
  </div>
  <div class="card">
    <div class="skeleton title"></div>
    <div class="skeleton line"></div>
    <div class="skeleton line" style="width:80%"></div>
    <div class="skeleton line" style="width:60%"></div>
  </div>
{:else if enrolled.length === 0}
  <div class="card empty">
    <div class="icon-tile brass"><Icon name="book-open" size={23} /></div>
    <h2>You are not enrolled in a course yet</h2>
    <p>Enrol in the courses you are taking this semester to receive daily questions.</p>
    <a class="btn" href="/student/courses"><Icon name="arrow-right" size={16} /> Browse courses</a>
  </div>
{:else}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat">
      <span class="stat-icon"><Icon name="check-circle" size={20} /></span>
      <div class="num">{stats.total_attempts}</div>
      <div class="lab">Questions answered</div>
      <div class="hint">Across all enrolled courses</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="target" size={20} /></span>
      <div class="num">{pct(stats.accuracy)}</div>
      <div class="lab">Overall accuracy</div>
      <div class="hint">All recorded attempts</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="calendar" size={20} /></span>
      <div class="num">{stats.today_attempts}</div>
      <div class="lab">Answered today</div>
      <div class="hint">A small daily set is enough</div>
    </div>
    <div class="card stat">
      <span class="stat-icon"><Icon name="flame" size={20} /></span>
      <div class="num">{stats.streak_days}</div>
      <div class="lab">Day streak</div>
      <div class="hint">{stats.streak_days > 0 ? 'Keep it going today' : 'Start a new streak today'}</div>
    </div>
  </div>

  <div class="card-head">
    <div>
      <h2>Recommended practice</h2>
      <p class="muted small" style="margin:0">Ranked by your recent accuracy. Weak topics are given more questions in the daily challenge.</p>
    </div>
    <a class="btn ghost sm" href="/student/performance">Full performance <Icon name="arrow-right" size={15} /></a>
  </div>

  {#if recs.length === 0}
    <div class="card empty">
      <div class="icon-tile"><Icon name="award" size={23} /></div>
      <h2>Everything released is mastered</h2>
      <p>Check back when your lecturer releases another topic, or revisit past attempts in your performance history.</p>
      <a class="btn ghost" href="/student/performance">View performance</a>
    </div>
  {:else}
    <div class="grid c2">
      {#each recs as r}
        <div class="card tint flat course-card">
          <div class="course-top">
            <div>
              <span class="badge forest">{r.course_code}</span>
              <h3 style="margin:.5rem 0 0">{r.topic_title}</h3>
            </div>
            <MasteryPill mastery={r.mastery} />
          </div>

          <div class="meter-row">
            <div class="meter-top"><span class="muted">Accuracy</span><span>{pct(r.accuracy)}</span></div>
            <Bar value={r.accuracy} tone={r.mastery} />
          </div>

          <div class="course-foot">
            <span class="small muted">
              {r.attempts} attempt{r.attempts === 1 ? '' : 's'} · priority
              <span class="pill {r.priority}" style="margin-left:.25rem">{r.priority}</span>
            </span>
            <a class="btn sm" href={'/student/challenge?course=' + r.course_id}>
              Practise <Icon name="arrow-right" size={14} />
            </a>
          </div>
        </div>
      {/each}
    </div>
  {/if}

  {#if feedback.length}
    <div class="card-head" style="margin-top:1.4rem">
      <div>
        <h2>Feedback from your lecturers</h2>
        <p class="muted small" style="margin:0">Private notes about your progress. Only you and the lecturer who wrote them can read them.</p>
      </div>
      <span class="icon-tile brass"><Icon name="mail" size={21} /></span>
    </div>

    <div class="stack">
      {#each feedback as f}
        <div class="card flat tint" style="padding:1rem">
          <div class="row between" style="align-items:flex-start">
            <div>
              {#if f.courses?.code}<span class="badge brass">{f.courses.code}</span>{/if}
              <div class="small muted" style="margin-top:.35rem">
                {f.lecturer?.full_name || 'Your lecturer'} · {new Date(f.created_at).toLocaleDateString()}
              </div>
            </div>
          </div>
          <p style="margin:.6rem 0 0;white-space:pre-line">{f.body}</p>
        </div>
      {/each}
    </div>
  {/if}
{/if}
