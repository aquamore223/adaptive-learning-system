<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import { STATUS_LABEL } from '$lib/logic.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const statuses = ['not_taught', 'current', 'taught'];

  let courses = [], departments = [], topics = [], qCounts = {}, courseId = '';
  let loading = true, error = '', success = '';
  let form = { code: '', title: '', department_id: '', level: 300, semester: 'First' };
  let topicTitle = '';
  let editingId = null, editingTitle = '';

  $: mine = $profile.role === 'university_admin' ? courses : courses.filter((c) => c.lecturer_id === $profile.id);
  $: current = mine.find((c) => c.id === courseId);
  $: eligible = topics.filter((t) => t.status !== 'not_taught').length;

  async function loadCourses() {
    courses = await api.courses();
    const own = $profile.role === 'university_admin' ? courses : courses.filter((c) => c.lecturer_id === $profile.id);
    if (!own.find((c) => c.id === courseId)) courseId = own[0]?.id || '';
  }
  async function loadTopics() {
    if (!courseId) { topics = []; qCounts = {}; return; }
    topics = await api.topics(courseId);
    const qs = await api.questions(courseId);
    qCounts = qs.reduce((a, q) => ({ ...a, [q.topic_id]: (a[q.topic_id] || 0) + 1 }), {});
  }
  async function run(fn, msg) {
    error = ''; success = '';
    try { await fn(); if (msg) success = msg; } catch (e) { error = e.message; }
  }

  onMount(async () => {
    await run(async () => { departments = await api.departments(); await loadCourses(); await loadTopics(); });
    form.department_id = $profile.department_id || departments[0]?.id || '';
    loading = false;
  });

  const createCourse = () => run(async () => {
    if (!form.department_id) throw new Error('Create a department first (Administration page).');
    const c = await api.createCourse({ ...form, code: form.code.trim().toUpperCase(), title: form.title.trim(),
      level: Number(form.level), lecturer_id: $profile.id });
    form = { ...form, code: '', title: '' };
    await loadCourses(); courseId = c.id; await loadTopics();
  }, 'Course created.');

  const deleteCourse = () => {
    if (!confirm(`Delete ${current.code} and ALL its topics and questions?`)) return;
    run(async () => { await api.deleteCourse(courseId); courseId = ''; await loadCourses(); await loadTopics(); }, 'Course deleted.');
  };

  const addTopic = () => run(async () => {
    const t = topicTitle.trim(); if (!t) return;
    const pos = topics.reduce((m, x) => Math.max(m, x.position), 0) + 1;
    await api.createTopic({ course_id: courseId, title: t, position: pos, status: 'not_taught' });
    topicTitle = ''; await loadTopics();
  }, 'Topic added with status Not Taught.');

  const setStatus = (t, status) => {
    if (t.status === status) return;
    run(async () => { await api.updateTopic(t.id, { status }); await loadTopics(); },
      `“${t.title}” is now ${STATUS_LABEL[status]}.`);
  };

  const saveTitle = (t) => run(async () => {
    await api.updateTopic(t.id, { title: editingTitle.trim() }); editingId = null; await loadTopics();
  }, 'Topic renamed.');

  const removeTopic = (t) => {
    if (!confirm(`Delete topic “${t.title}” and its questions?`)) return;
    run(async () => { await api.deleteTopic(t.id); await loadTopics(); }, 'Topic deleted.');
  };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Teaching</span>
    <h1>Courses &amp; topics</h1>
    <p class="muted">Control what students can be asked. Only <b>Current</b> and <b>Taught / Completed</b> topics reach the daily challenge.</p>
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
        <p class="muted small" style="margin:0">New courses are assigned to you as their lecturer.</p>
      </div>
      <span class="icon-tile"><Icon name="plus" size={21} /></span>
    </div>
    <form class="form-grid" on:submit|preventDefault={createCourse}>
      <div><label for="cc">Course code</label><input id="cc" bind:value={form.code} placeholder="CSC 305" required /></div>
      <div><label for="ct">Title</label><input id="ct" bind:value={form.title} placeholder="Operating Systems" required /></div>
      <div><label for="cd">Department</label>
        <select id="cd" bind:value={form.department_id} required>
          {#each departments as d}<option value={d.id}>{d.name}</option>{/each}
        </select></div>
      <div><label for="cl">Level</label>
        <select id="cl" bind:value={form.level}>{#each [100, 200, 300, 400, 500] as l}<option value={l}>{l} level</option>{/each}</select></div>
      <div><label for="cs">Semester</label>
        <select id="cs" bind:value={form.semester}><option>First</option><option>Second</option></select></div>
      <button class="btn"><Icon name="plus" size={16} /> Add course</button>
    </form>
  </div>

  {#if mine.length === 0}
    <div class="card empty">
      <div class="icon-tile brass"><Icon name="layers" size={23} /></div>
      <h2>No courses yet</h2>
      <p>Create your first course above, then add its topics and questions.</p>
    </div>
  {:else}
    <div class="card">
      <div class="card-head">
        <div class="field" style="margin:0;min-width:280px">
          <label for="cs2">Manage course</label>
          <select id="cs2" bind:value={courseId} on:change={() => run(loadTopics)}>
            {#each mine as c}<option value={c.id}>{c.code} - {c.title}</option>{/each}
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
          <span class="spacer"></span>
          <span class="badge forest">{eligible}/{topics.length} topics released</span>
        </div>
      {/if}

      <h3>Topics and teaching status</h3>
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
    </div>
  {/if}
{/if}
