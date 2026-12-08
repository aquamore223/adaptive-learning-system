<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import CourseSelect from '$lib/components/CourseSelect.svelte';
  import StatusPill from '$lib/components/StatusPill.svelte';

  const letters = ['A', 'B', 'C', 'D'];
  const blank = () => ({ id: null, topic_id: '', text: '', options: ['', '', '', ''], correct_index: 0, explanation: '' });

  let courses = [], courseId = '', topics = [], questions = [], topicFilter = '';
  let form = blank(), loading = true, error = '', success = '';

  $: shown = topicFilter ? questions.filter((q) => q.topic_id === topicFilter) : questions;

  async function loadCourse() {
    if (!courseId) { topics = []; questions = []; return; }
    [topics, questions] = await Promise.all([api.topics(courseId), api.questions(courseId)]);
    topicFilter = '';
    form = { ...blank(), topic_id: topics[0]?.id || '' };
  }
  const run = async (fn, msg) => {
    error = ''; success = '';
    try { await fn(); if (msg) success = msg; } catch (e) { error = e.message; }
  };

  onMount(async () => {
    await run(async () => {
      const all = await api.courses();
      courses = $profile.role === 'university_admin' ? all : all.filter((c) => c.lecturer_id === $profile.id);
      courseId = courses[0]?.id || '';
      await loadCourse();
    });
    loading = false;
  });

  const save = () => run(async () => {
    const clean = form.options.map((o) => o.trim());
    if (!form.topic_id) throw new Error('Choose a topic (add one on the Courses & Topics page first).');
    if (!form.text.trim()) throw new Error('Enter the question text.');
    if (clean.some((o) => !o)) throw new Error('Fill in all four options.');
    if (new Set(clean.map((o) => o.toLowerCase())).size < 4) throw new Error('The four options must be different.');
    const payload = { topic_id: form.topic_id, text: form.text.trim(), options: clean,
      correct_index: Number(form.correct_index), explanation: form.explanation.trim() };
    if (form.id) await api.updateQuestion(form.id, payload);
    else await api.createQuestion({ ...payload, created_by: $profile.id });
    const keep = form.topic_id;
    await loadCourse(); form = { ...blank(), topic_id: keep };
  }, form.id ? 'Question updated.' : 'Question added.');

  const edit = (q) => {
    form = { id: q.id, topic_id: q.topic_id, text: q.text, options: [...q.options],
      correct_index: q.correct_index, explanation: q.explanation || '' };
    window.scrollTo({ top: 0, behavior: 'smooth' });
  };
  const remove = (q) => {
    if (!confirm('Delete this question?')) return;
    run(async () => { await api.deleteQuestion(q.id); await loadCourse(); }, 'Question deleted.');
  };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Assessment</span>
    <h1>Question bank</h1>
    <p class="muted">Single-answer multiple-choice questions linked to a topic. Questions inherit eligibility from their topic’s teaching status.</p>
  </div>
  <CourseSelect {courses} bind:value={courseId} on:change={() => run(loadCourse)} />
</div>

<Alert {error} {success} />

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:80%"></div><div class="skeleton line" style="width:55%"></div></div>
{:else if courses.length === 0}
  <div class="card empty">
    <div class="icon-tile brass"><Icon name="file-text" size={23} /></div>
    <h2>Create a course first</h2>
    <p>Questions belong to topics, and topics belong to courses. Start by creating a course.</p>
    <a class="btn" href="/lecturer/courses">Go to Courses &amp; Topics <Icon name="arrow-right" size={16} /></a>
  </div>
{:else}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>{form.id ? 'Edit question' : 'Add a question'}</h2>
        <p class="muted small" style="margin:0">Four distinct options, one correct answer, and an optional explanation.</p>
      </div>
      <span class="icon-tile brass"><Icon name={form.id ? 'pencil' : 'plus'} size={21} /></span>
    </div>

    {#if topics.length === 0}
      <p class="muted">This course has no topics yet. <a href="/lecturer/courses">Add a topic</a> first.</p>
    {:else}
      <form on:submit|preventDefault={save}>
        <div class="field" style="max-width:380px">
          <label for="qt">Topic</label>
          <select id="qt" bind:value={form.topic_id}>{#each topics as t}<option value={t.id}>{t.title}</option>{/each}</select>
        </div>
        <div class="field">
          <label for="qx">Question</label>
          <textarea id="qx" bind:value={form.text} placeholder="Write the question exactly as students should read it."></textarea>
        </div>
        <div class="form-grid">
          {#each letters as l, i}
            <div><label for={'op' + i}>Option {l}</label><input id={'op' + i} bind:value={form.options[i]} placeholder={'Option ' + l} /></div>
          {/each}
        </div>
        <div class="row" style="margin:.85rem 0">
          <b class="small">Correct answer:</b>
          {#each letters as l, i}
            <label class="row" style="margin:0;font-weight:600"><input type="radio" style="width:auto" bind:group={form.correct_index} value={i} /> {l}</label>
          {/each}
        </div>
        <div class="field">
          <label for="ex">Explanation shown after answering</label>
          <textarea id="ex" bind:value={form.explanation} placeholder="Why is the correct answer correct?"></textarea>
        </div>
        <div class="row">
          <button class="btn">{#if form.id}<Icon name="check" size={16} /> Save changes{:else}<Icon name="plus" size={16} /> Add question{/if}</button>
          {#if form.id}<button type="button" class="btn ghost" on:click={() => (form = { ...blank(), topic_id: form.topic_id })}>Cancel edit</button>{/if}
        </div>
      </form>
    {/if}
  </div>

  <div class="card">
    <div class="card-head">
      <div><h2>Questions <span class="badge">{shown.length}</span></h2></div>
      <select bind:value={topicFilter} aria-label="Filter questions by topic" style="max-width:260px">
        <option value="">All topics</option>
        {#each topics as t}<option value={t.id}>{t.title}</option>{/each}
      </select>
    </div>

    {#if questions.length === 0}
      <div class="empty">
        <div class="icon-tile"><Icon name="file-text" size={22} /></div>
        <h3>No questions yet</h3>
        <p>Add the first question using the form above.</p>
      </div>
    {:else}
      <div class="table-wrap table-cards">
        <table>
          <thead><tr><th>Question</th><th>Topic</th><th>Answer</th><th><span class="sr-only">Actions</span></th></tr></thead>
          <tbody>
            {#each shown as q}
              <tr>
                <td data-label="Question">{q.text}</td>
                <td data-label="Topic">
                  <b>{q.topics.title}</b><br />
                  <StatusPill status={q.topics.status} />
                  {#if q.topics.status === 'not_taught'}<div class="small muted">hidden from students</div>{/if}
                </td>
                <td data-label="Answer">{letters[q.correct_index]}. {q.options[q.correct_index]}</td>
                <td data-label="">
                  <div class="row end">
                    <button class="btn ghost sm" type="button" on:click={() => edit(q)}><Icon name="pencil" size={14} /> Edit</button>
                    <button class="btn ghost sm" type="button" on:click={() => remove(q)}><Icon name="trash" size={14} /> Delete</button>
                  </div>
                </td>
              </tr>
            {:else}
              <tr><td colspan="4" class="muted">No questions match this topic filter.</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
    {/if}
  </div>
{/if}
