<script>
  import { onMount, onDestroy } from 'svelte';
  import { api } from '$lib/api.js';
  import {
    assessmentPhase, attemptDeadline, remainingSeconds, formatCountdown, scorePercent, pct
  } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import Bar from '$lib/components/Bar.svelte';

  const letters = ['A', 'B', 'C', 'D'];

  let list = [];
  let view = 'list'; // list | exam | result
  let attempt = null, answers = {}, saveState = {};
  let deadline = null, nowTick = Date.now(), ticker = null;
  let autoDone = false;
  let result = null;
  let loading = true, startingId = '', submitting = false, resultLoading = false;
  let error = '', success = '';

  $: openList = list.filter((a) => assessmentPhase(a) === 'open');
  $: upcomingList = list.filter((a) => assessmentPhase(a) === 'upcoming');
  $: closedList = list.filter((a) => assessmentPhase(a) === 'closed');
  $: answeredCount = attempt ? attempt.questions.filter((q) => answers[q.id] !== undefined).length : 0;
  $: totalQuestions = attempt ? attempt.questions.length : 0;
  $: remaining = view === 'exam' && deadline ? remainingSeconds(deadline, new Date(nowTick)) : null;
  $: if (view === 'exam' && attempt && remaining === 0 && !submitting && !autoDone) {
    autoSubmit();
  }

  async function refresh() {
    list = await api.studentAssessments();
  }

  onMount(() => {
    ticker = setInterval(() => { nowTick = Date.now(); }, 1000);
    (async () => {
      try { await refresh(); } catch (e) { error = e.message; }
      loading = false;
    })();
  });
  onDestroy(() => { if (ticker) clearInterval(ticker); });

  function resetAttempt() {
    attempt = null;
    answers = {};
    saveState = {};
    deadline = null;
    autoDone = false;
    submitting = false;
  }

  async function start(a) {
    if (startingId) return;
    error = ''; success = '';
    startingId = a.id;
    try {
      const payload = await api.startAssessment(a.id);
      if (payload.already_submitted) {
        await openResult(payload.attempt_id);
      } else {
        resetAttempt();
        attempt = payload;
        answers = { ...(payload.answers || {}) };
        deadline = attemptDeadline(payload.expires_at, payload.closes_at);
        nowTick = Date.now();
        view = 'exam';
        window.scrollTo({ top: 0, behavior: 'smooth' });
      }
    } catch (e) {
      error = e.message;
    }
    startingId = '';
  }

  async function submitExpired(a) {
    if (submitting) return;
    error = ''; success = '';
    submitting = true;
    try {
      await api.submitAssessment(a.attempt_id);
      await openResult(a.attempt_id);
      success = 'Your saved answers were submitted.';
    } catch (e) {
      error = e.message;
    }
    submitting = false;
  }

  async function choose(question, index) {
    if (!attempt || submitting) return;
    answers = { ...answers, [question.id]: index };
    saveState = { ...saveState, [question.id]: 'saving' };
    try {
      await api.saveAssessmentAnswer(attempt.attempt_id, question.id, index);
      saveState = { ...saveState, [question.id]: 'saved' };
    } catch (e) {
      saveState = { ...saveState, [question.id]: 'error' };
      error = e.message;
    }
  }

  async function submitNow() {
    if (!attempt || submitting) return;
    const unanswered = totalQuestions - answeredCount;
    const prompt = unanswered > 0
      ? `${unanswered} question${unanswered === 1 ? '' : 's'} not answered. Submit anyway? You cannot change answers afterwards.`
      : 'Submit this assessment? You cannot change answers afterwards.';
    if (!confirm(prompt)) return;
    submitting = true;
    error = ''; success = '';
    try {
      await api.submitAssessment(attempt.attempt_id);
      const id = attempt.attempt_id;
      resetAttempt();
      await openResult(id);
      success = 'Assessment submitted.';
    } catch (e) {
      error = e.message;
      submitting = false;
    }
  }

  async function autoSubmit() {
    if (!attempt || autoDone) return;
    autoDone = true;
    submitting = true;
    error = '';
    try {
      await api.submitAssessment(attempt.attempt_id);
      const id = attempt.attempt_id;
      resetAttempt();
      await openResult(id);
      success = 'Time is up. Your saved answers were submitted automatically.';
    } catch (e) {
      error = e.message;
      autoDone = false;
      submitting = false;
    }
  }

  async function openResult(attemptId) {
    resultLoading = true;
    error = '';
    try {
      result = await api.assessmentResult(attemptId);
      view = 'result';
      deadline = null;
      await refresh();
      window.scrollTo({ top: 0, behavior: 'smooth' });
    } catch (e) {
      error = e.message;
    }
    resultLoading = false;
  }

  function backToList() {
    view = 'list';
    resetAttempt();
    result = null;
    error = ''; success = '';
  }

  function statusLabel(a) {
    if (a.attempt_status === 'submitted') return 'Submitted';
    if (a.attempt_status === 'expired') return 'Time ended';
    if (a.attempt_status === 'in_progress') return 'In progress';
    return 'Not started';
  }

  $: resultPercent = result && result.submitted ? scorePercent(result.score, result.total) : null;
  $: reviewWaiting = result && result.answers_release_at
    ? nowTick < new Date(result.answers_release_at).getTime()
    : false;
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Assessment</span>
    <h1>Timed assessments</h1>
    <p class="muted">Graded papers from your enrolled courses. Each assessment has one attempt, a countdown and automatic scoring.</p>
  </div>
</div>

<Alert {error} {success} />

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>
{:else if view === 'exam' && attempt}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2 style="margin:0">{attempt.title}</h2>
        <p class="muted small" style="margin:0">{attempt.duration_minutes} minutes · auto-scored on submit</p>
      </div>
      <div class="exam-clock {remaining !== null && remaining <= 300 ? 'urgent' : ''}" role="timer" aria-label="Time remaining">
        <Icon name="clock" size={18} />
        <b>{formatCountdown(remaining ?? 0)}</b>
      </div>
    </div>

    {#if attempt.instructions}<div class="alert info" style="margin-bottom:1rem">{attempt.instructions}</div>{/if}

    <div class="row between" style="margin-bottom:.4rem">
      <span class="muted small">Answered {answeredCount} of {totalQuestions}</span>
      <span class="muted small">Closing {new Date(attempt.closes_at).toLocaleString()}</span>
    </div>
    <Bar value={totalQuestions ? answeredCount / totalQuestions : 0} label="Questions answered" />

    {#each attempt.questions as q, i}
      <div class="exam-question">
        <div class="row between">
          <h3 style="margin:0">Question {i + 1}</h3>
          {#if saveState[q.id] === 'saving'}<span class="muted small">Saving…</span>
          {:else if saveState[q.id] === 'saved'}<span class="badge forest">Saved</span>
          {:else if saveState[q.id] === 'error'}<span class="badge clay">Not saved</span>{/if}
        </div>
        <p>{q.text}</p>
        <div class="exam-options">
          {#each q.options as option, idx}
            <label class="exam-option" class:selected={answers[q.id] === idx}>
              <input
                type="radio"
                name={'question-' + q.id}
                value={idx}
                checked={answers[q.id] === idx}
                disabled={submitting}
                on:change={() => choose(q, idx)}
              />
              <span class="exam-letter">{letters[idx]}</span>
              <span>{option}</span>
            </label>
          {/each}
        </div>
      </div>
    {/each}

    <div class="row" style="margin-top:1rem">
      <button class="btn" type="button" on:click={submitNow} disabled={submitting}>
        <Icon name="check-circle" size={16} /> {submitting ? 'Submitting…' : 'Submit assessment'}
      </button>
      <span class="muted small">Your answers save automatically as you choose them.</span>
    </div>
  </div>
{:else if view === 'result' && result && resultLoading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div></div>
{:else if view === 'result' && result}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <span class="eyebrow">{result.course_code}</span>
        <h2 style="margin:0">{result.title}</h2>
      </div>
      <button class="btn ghost sm" type="button" on:click={backToList}>
        <Icon name="arrow-left" size={14} /> Back to assessments
      </button>
    </div>

    {#if !result.submitted}
      <div class="alert info">This attempt has not been submitted yet.</div>
    {:else}
      <div class="row" style="align-items:stretch;margin-bottom:1rem">
        <div class="stat card flat tint" style="flex:1;min-width:150px">
          <span class="num">{result.score} / {result.total}</span>
          <span class="lab">Score</span>
        </div>
        <div class="stat card flat tint" style="flex:1;min-width:150px">
          <span class="num">{resultPercent === null ? '-' : Math.round(resultPercent) + '%'}</span>
          <span class="lab">Percentage</span>
        </div>
        <div class="stat card flat tint" style="flex:1;min-width:150px">
          <span class="num">{result.pass_mark}%</span>
          <span class="lab">Pass mark</span>
        </div>
        <div class="stat card flat tint" style="flex:1;min-width:150px">
          <span class="num">
            {#if result.passed}<span class="badge forest">Passed</span>{:else}<span class="badge clay">Not passed</span>{/if}
          </span>
          <span class="lab">Outcome</span>
        </div>
      </div>

      {#if result.reveal_answers}
        <h3>Answer review</h3>
        {#each result.questions as q, i}
          <div class="exam-question">
            <h4 style="margin:0">Question {i + 1}</h4>
            <p>{q.text}</p>
            <div class="exam-options">
              {#each q.options as option, idx}
                <div
                  class="exam-option"
                  class:correct={q.correct_index === idx}
                  class:wrong={q.selected_index === idx && q.correct_index !== idx}
                  class:muted-option={q.correct_index !== idx && q.selected_index !== idx}
                >
                  <span class="exam-letter">{letters[idx]}</span>
                  <span>{option}</span>
                  {#if q.correct_index === idx}<span class="badge forest">Correct</span>{/if}
                  {#if q.selected_index === idx}<span class="badge brass">Your answer</span>{/if}
                </div>
              {/each}
            </div>
            {#if q.selected_index === undefined || q.selected_index === null}
              <p class="small muted">You did not answer this question.</p>
            {/if}
            {#if q.explanation}<p class="small muted"><b>Why:</b> {q.explanation}</p>{/if}
          </div>
        {/each}
      {:else}
        <div class="alert info">
          {#if reviewWaiting && result.answers_release_at}
            Correct answers will be available after the assessment closes on {new Date(result.answers_release_at).toLocaleString()}.
          {:else}
            Your lecturer has chosen not to release correct answers for this assessment.
          {/if}
          Your score is final and already recorded.
        </div>
      {/if}
    {/if}
  </div>
{:else}
  {#if list.length === 0}
    <div class="card empty">
      <div class="icon-tile brass"><Icon name="clock" size={23} /></div>
      <h2>No assessments yet</h2>
      <p>When a lecturer publishes a timed assessment in one of your enrolled courses, it will appear here.</p>
      <a class="btn" href="/student/courses">Browse my courses <Icon name="arrow-right" size={16} /></a>
    </div>
  {:else}
    <div class="card" style="margin-bottom:1rem">
      <div class="card-head">
        <div>
          <h2>Open now <span class="badge">{openList.length}</span></h2>
          <p class="muted small" style="margin:0">Start when you are ready. The countdown begins immediately and cannot be paused.</p>
        </div>
      </div>
      {#if openList.length === 0}
        <p class="muted">No assessments are open right now.</p>
      {:else}
        <div class="grid c2">
          {#each openList as a}
            <div class="card flat tint">
              <div class="row between">
                <span class="badge brass">{a.course_code}</span>
                <span class="badge">{statusLabel(a)}</span>
              </div>
              <h3 style="margin:.6rem 0 .2rem">{a.title}</h3>
              <p class="muted small" style="margin:0">{a.course_title}</p>
              <p class="small muted" style="margin:.4rem 0">
                {a.question_count} question{a.question_count === 1 ? '' : 's'} · {a.duration_minutes} minutes · pass {a.pass_mark}%
              </p>
              <p class="small muted" style="margin:.2rem 0 .6rem">Closes {new Date(a.closes_at).toLocaleString()}</p>
              <div class="row">
                {#if a.attempt_status === 'submitted'}
                  <button class="btn" type="button" on:click={() => openResult(a.attempt_id)} disabled={resultLoading}>
                    <Icon name="award" size={16} /> View result
                  </button>
                {:else if a.attempt_status === 'expired'}
                  <button class="btn" type="button" on:click={() => submitExpired(a)} disabled={submitting}>
                    <Icon name="check-circle" size={16} /> Submit saved answers
                  </button>
                {:else}
                  <button class="btn" type="button" on:click={() => start(a)} disabled={startingId === a.id}>
                    <Icon name="play" size={16} />
                    {startingId === a.id ? 'Starting…' : a.attempt_status === 'in_progress' ? 'Resume attempt' : 'Start assessment'}
                  </button>
                {/if}
              </div>
            </div>
          {/each}
        </div>
      {/if}
    </div>

    {#if upcomingList.length > 0}
      <div class="card" style="margin-bottom:1rem">
        <div class="card-head"><h2>Upcoming <span class="badge">{upcomingList.length}</span></h2></div>
        <div class="table-wrap table-cards">
          <table>
            <thead><tr><th>Assessment</th><th>Course</th><th>Opens</th><th>Closes</th><th>Details</th></tr></thead>
            <tbody>
              {#each upcomingList as a}
                <tr>
                  <td data-label="Assessment"><b>{a.title}</b></td>
                  <td data-label="Course">{a.course_code}</td>
                  <td data-label="Opens">{new Date(a.opens_at).toLocaleString()}</td>
                  <td data-label="Closes">{new Date(a.closes_at).toLocaleString()}</td>
                  <td data-label="Details">{a.question_count} questions · {a.duration_minutes} min</td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      </div>
    {/if}

    {#if closedList.length > 0}
      <div class="card">
        <div class="card-head"><h2>Closed <span class="badge">{closedList.length}</span></h2></div>
        <div class="table-wrap table-cards">
          <table>
            <thead><tr><th>Assessment</th><th>Course</th><th>Closed</th><th>Status</th><th><span class="sr-only">Actions</span></th></tr></thead>
            <tbody>
              {#each closedList as a}
                <tr>
                  <td data-label="Assessment"><b>{a.title}</b></td>
                  <td data-label="Course">{a.course_code}</td>
                  <td data-label="Closed">{new Date(a.closes_at).toLocaleString()}</td>
                  <td data-label="Status">
                    {statusLabel(a)}
                    {#if a.score !== null && a.score !== undefined}<div class="small muted">{a.score} / {a.total} · {pct(scorePercent(a.score, a.total) / 100)}</div>{/if}
                  </td>
                  <td data-label="">
                    <div class="row end">
                      {#if a.attempt_status === 'submitted'}
                        <button class="btn ghost sm" type="button" on:click={() => openResult(a.attempt_id)} disabled={resultLoading}>
                          <Icon name="award" size={14} /> View result
                        </button>
                      {:else if a.attempt_status === 'expired'}
                        <button class="btn ghost sm" type="button" on:click={() => submitExpired(a)} disabled={submitting}>
                          <Icon name="check-circle" size={14} /> Submit saved answers
                        </button>
                      {:else}
                        <span class="muted small">Missed</span>
                      {/if}
                    </div>
                  </td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      </div>
    {/if}
  {/if}
{/if}

<style>
  .exam-clock {
    display: inline-flex; align-items: center; gap: 0.4rem;
    padding: 0.45rem 0.8rem; border-radius: 999px;
    background: var(--surface-2); border: 1px solid var(--line);
    font-variant-numeric: tabular-nums;
  }
  .exam-clock.urgent { color: var(--clay); border-color: var(--clay); background: var(--clay-soft); }
  .exam-question { border-top: 1px solid var(--line); padding-top: 1rem; margin-top: 1rem; }
  .exam-options { display: grid; gap: 0.5rem; margin-top: 0.6rem; }
  .exam-option {
    display: flex; align-items: center; gap: 0.7rem;
    padding: 0.65rem 0.8rem; border: 1px solid var(--line);
    border-radius: 10px; background: var(--surface); cursor: pointer;
  }
  .exam-option input { width: auto; margin: 0; }
  .exam-option.selected { border-color: var(--brass); background: var(--brass-soft); }
  .exam-option.correct { border-color: var(--forest); background: var(--forest-soft); cursor: default; }
  .exam-option.wrong { border-color: var(--clay); background: var(--clay-soft); cursor: default; }
  .exam-option.muted-option { opacity: 0.7; cursor: default; }
  .exam-option .badge { margin-left: auto; }
  .exam-letter {
    display: inline-grid; place-items: center;
    width: 1.7rem; height: 1.7rem; border-radius: 50%;
    background: var(--surface-2); font-weight: 700; font-size: 0.8rem; flex: none;
  }
</style>
