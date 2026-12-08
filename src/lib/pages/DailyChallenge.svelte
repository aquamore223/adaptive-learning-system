<script>
  import { onMount } from 'svelte';
  import { page } from '$app/stores';
  import { api } from '$lib/api.js';
  import { pct } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import CourseSelect from '$lib/components/CourseSelect.svelte';
  import Bar from '$lib/components/Bar.svelte';

  const letters = ['A', 'B', 'C', 'D'];
  let courses = [], courseId = '', count = 10;
  let phase = 'setup', questions = [], idx = 0, selected = null, feedback = null, results = [];
  let loading = true, starting = false, submitting = false, error = '';

  onMount(async () => {
    try {
      const en = await api.myEnrolments();
      courses = en.map((e) => e.courses).sort((a, b) => a.code.localeCompare(b.code));
      courseId = $page.url.searchParams.get('course') || '';
    } catch (e) { error = e.message; }
    loading = false;
  });

  async function start() {
    error = ''; starting = true;
    try {
      const qs = await api.dailyChallenge(courseId || null, Number(count));
      if (!qs.length) {
        error = 'No questions are available yet. Either you are not enrolled in a course, or your lecturer has not released any topics (Current / Taught) with questions.';
      } else { questions = qs; idx = 0; selected = null; feedback = null; results = []; phase = 'running'; }
    } catch (e) { error = e.message; }
    starting = false;
  }

  async function choose(i) {
    if (feedback || submitting) return;
    selected = i; submitting = true; error = '';
    try {
      feedback = await api.submitAnswer(questions[idx].question_id, i);
      results = [...results, { ...questions[idx], selected: i, is_correct: feedback.is_correct }];
    } catch (e) { error = e.message; selected = null; }
    submitting = false;
  }

  function next() {
    if (idx + 1 >= questions.length) phase = 'done';
    else { idx += 1; selected = null; feedback = null; }
  }

  function onKey(e) {
    if (phase !== 'running') return;
    const tag = e.target?.tagName;
    if (['INPUT', 'TEXTAREA', 'SELECT'].includes(tag)) return;
    if (!feedback && ['1', '2', '3', '4'].includes(e.key)) {
      const i = Number(e.key) - 1;
      if (q && i < q.options.length) { e.preventDefault(); choose(i); }
    } else if (feedback && (e.key === 'Enter' || e.key === ' ')) {
      e.preventDefault(); next();
    }
  }

  $: q = questions[idx];
  $: score = results.filter((r) => r.is_correct).length;
  $: byTopic = Object.values(results.reduce((acc, r) => {
    const k = r.topic_id;
    acc[k] = acc[k] || { title: r.topic_title, code: r.course_code, total: 0, right: 0 };
    acc[k].total += 1; if (r.is_correct) acc[k].right += 1;
    return acc;
  }, {}));
</script>

<svelte:window on:keydown={onKey} />

{#if loading}
  <div class="card q-card">
    <div class="skeleton title"></div>
    <div class="skeleton line" style="width:80%"></div>
    <div class="skeleton line" style="width:65%"></div>
    <div class="skeleton line" style="width:40%"></div>
  </div>
{:else if phase === 'setup'}
  <div class="page-head">
    <div>
      <span class="eyebrow">Adaptive practice</span>
      <h1>Daily challenge</h1>
      <p class="muted">Questions come only from topics your lecturer has released, with extra weight on the topics you find difficult.</p>
    </div>
  </div>

  <Alert {error} />

  {#if courses.length === 0}
    <div class="card empty">
      <div class="icon-tile brass"><Icon name="book-open" size={23} /></div>
      <h2>Enrol in a course first</h2>
      <p>Daily challenges are built from the courses you are enrolled in.</p>
      <a class="btn" href="/student/courses">Browse courses <Icon name="arrow-right" size={16} /></a>
    </div>
  {:else}
    <div class="split">
      <div class="card pad-lg">
        <div class="icon-tile brass"><Icon name="target" size={23} /></div>
        <h2 style="margin-top:.9rem">Set up your session</h2>
        <p class="muted small">Choose a course or practise across all enrolled courses. The system selects a weighted mix, not a fixed chapter order.</p>

        <CourseSelect {courses} bind:value={courseId} allowAll label="Practise from" />

        <div class="field" style="max-width:260px">
          <label for="cnt">Number of questions</label>
          <select id="cnt" bind:value={count}>
            {#each [5, 10, 15, 20] as n}<option value={n}>{n} questions</option>{/each}
          </select>
        </div>

        <button class="btn lg block" type="button" on:click={start} disabled={starting}>
          {#if starting}<span class="spinner sm"></span> Preparing…{:else}<Icon name="play" size={17} /> Start challenge{/if}
        </button>
      </div>

      <div class="card tint">
        <h3>What to expect</h3>
        <ul class="checklist">
          <li><Icon name="lock" size={17} /> Only Current and Taught topics are eligible.</li>
          <li><Icon name="target" size={17} /> Weak topics receive a larger share of questions.</li>
          <li><Icon name="info" size={17} /> Correct answers and explanations appear when your lecturer allows review.</li>
          <li><Icon name="bar-chart" size={17} /> Attempts are saved to your performance history immediately.</li>
        </ul>
      </div>
    </div>
  {/if}

{:else if phase === 'running'}
  <div class="q-card">
    <div class="quiz-top">
      <div class="row">
        <span class="badge forest">{q.course_code}</span>
        <span class="badge brass">{q.topic_title}</span>
      </div>
      <div class="quiz-meta">
        <span><Icon name="target" size={14} /> {idx + 1} / {questions.length}</span>
        <span>Score <b>{score}</b></span>
      </div>
    </div>

    <Bar value={(idx + (feedback ? 1 : 0)) / questions.length} />
    <Alert {error} />

    <div class="card" style="margin-top:1rem">
      <div class="q-text">{q.question_text}</div>

      {#each q.options as opt, i}
        <button
          type="button"
          class="opt"
          class:correct={feedback?.answers_visible && i === feedback.correct_index}
          class:wrong={feedback && i === selected && !feedback.is_correct}
          disabled={!!feedback || submitting}
          on:click={() => choose(i)}
        >
          <span class="letter">{letters[i]}</span><span>{opt}</span>
        </button>
      {/each}

      {#if feedback}
        <div class="feedback {feedback.is_correct ? 'good' : 'bad'}" role="status">
          <b class="row" style="gap:.4rem">
            <Icon name={feedback.is_correct ? 'check-circle' : 'x-circle'} size={18} />
            {feedback.is_correct ? 'Correct — +1' : 'Not quite.'}
          </b>
          {#if !feedback.is_correct && feedback.answers_visible && feedback.correct_index != null}
            <p style="margin:.45rem 0 0">
              The correct answer is <b>{letters[feedback.correct_index]}. {q.options[feedback.correct_index]}</b>.
            </p>
          {:else if !feedback.answers_visible}
            <p class="small" style="margin:.45rem 0 0">
              Your lecturer has turned off answer review for this course. Your score is still being recorded.
            </p>
          {/if}
          {#if feedback.explanation}
            <p class="row small" style="margin:.45rem 0 0;gap:.4rem">
              <Icon name="info" size={16} /> {feedback.explanation}
            </p>
          {/if}
        </div>
        <button class="btn" type="button" on:click={next}>
          {idx + 1 >= questions.length ? 'Finish challenge' : 'Next question'}
          <Icon name="arrow-right" size={16} />
        </button>
      {/if}
    </div>

    <p class="small muted center" style="margin-top:.8rem">
      Press <span class="kbd">1</span>–<span class="kbd">4</span> to answer, then <span class="kbd">Enter</span> for the next question.
    </p>
  </div>

{:else}
  <div class="q-card stack">
    <div class="card center pad-lg">
      <div class="icon-tile brass" style="margin:0 auto .9rem"><Icon name="award" size={24} /></div>
      <div class="muted small" style="text-transform:uppercase;letter-spacing:.1em;font-weight:800">Challenge complete</div>
      <div class="score-ring">{score} / {results.length}</div>
      <p class="muted">{pct(score / results.length)} correct — every attempt has been saved to your performance history.</p>
      <div class="row" style="justify-content:center;margin-top:1rem">
        <button class="btn" type="button" on:click={() => (phase = 'setup')}>
          <Icon name="refresh" size={16} /> Practise again
        </button>
        <a class="btn ghost" href="/student/performance">View performance</a>
        <a class="btn ghost" href="/">Dashboard</a>
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h2>Breakdown by topic</h2><span class="badge">{byTopic.length} topic{byTopic.length === 1 ? '' : 's'}</span></div>
      <div class="stack">
        {#each byTopic as t}
          <div>
            <div class="row between small">
              <span><b>{t.title}</b> <span class="muted">({t.code})</span></span>
              <span>{t.right}/{t.total}</span>
            </div>
            <Bar value={t.right / t.total} tone={t.right / t.total < 0.6 ? 'weak' : t.right / t.total < 0.8 ? 'developing' : 'mastered'} />
          </div>
        {/each}
      </div>
    </div>
  </div>
{/if}
