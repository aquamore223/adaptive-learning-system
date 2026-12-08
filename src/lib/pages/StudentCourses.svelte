<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let courses = [], enrolledIds = new Set(), loading = true, error = '', success = '';
  let showAll = false;

  async function load() {
    const [cs, en] = await Promise.all([api.courses(), api.myEnrolments()]);
    courses = cs; enrolledIds = new Set(en.map((e) => e.course_id));
  }
  onMount(async () => { try { await load(); } catch (e) { error = e.message; } loading = false; });

  async function toggle(c) {
    error = ''; success = '';
    try {
      if (enrolledIds.has(c.id)) { await api.unenrol($profile.id, c.id); success = `You have left ${c.code}.`; }
      else { await api.enrol($profile.id, c.id); success = `You are now enrolled in ${c.code}.`; }
      await load();
    } catch (e) { error = e.message; }
  }

  $: available = courses.filter((c) => c.lecturer_id);
  $: visible = available.filter((c) =>
    showAll || enrolledIds.has(c.id) ||
    ((!$profile.department_id || c.department_id === $profile.department_id) &&
     (!$profile.level || c.level === $profile.level)));
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Enrolment</span>
    <h1>My courses</h1>
    <p class="muted">Enrol in the courses you are taking this semester. Only courses created by a lecturer are listed, and only released topics from these courses can appear in your practice.</p>
  </div>
  <button class="chip" class:on={showAll} type="button" on:click={() => (showAll = !showAll)}>
    <Icon name="filter" size={14} /> All departments &amp; levels
  </button>
</div>

<Alert {error} {success} />

{#if loading}
  <div class="grid c2">
    {#each Array(4) as _}<div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>{/each}
  </div>
{:else if visible.length === 0}
  <div class="card empty">
    <div class="icon-tile"><Icon name="book-open" size={23} /></div>
    <h2>No matching courses yet</h2>
    <p>Only courses created by a lecturer appear here. No courses match your department and level yet — show all courses to browse everything your university has released.</p>
    <button class="btn ghost" type="button" on:click={() => (showAll = true)}>Show all courses</button>
  </div>
{:else}
  <div class="grid c2">
    {#each visible as c}
      <div class="card course-card">
        <div class="course-top">
          <div>
            <span class="badge brass">{c.code}</span>
            <h2 style="margin:.5rem 0 0;font-size:1.2rem">{c.title}</h2>
          </div>
          {#if enrolledIds.has(c.id)}
            <span class="badge forest"><Icon name="check" size={13} /> Enrolled</span>
          {/if}
        </div>

        <div class="stack small muted" style="margin:0">
          <span class="row" style="gap:.4rem">
            <Icon name="layers" size={14} /> {c.level} level · {c.semester} semester
          </span>
          <span class="row" style="gap:.4rem">
            <Icon name="users" size={14} />
            {c.departments?.name || 'No department'}{c.lecturer?.full_name ? ' · ' + c.lecturer.full_name : ' · No lecturer assigned'}
          </span>
        </div>

        <div class="course-foot">
          <span class="small muted">{enrolledIds.has(c.id) ? 'Visible on your dashboard' : 'Not enrolled yet'}</span>
          <button class="btn {enrolledIds.has(c.id) ? 'ghost' : ''} sm" type="button" on:click={() => toggle(c)}>
            <Icon name={enrolledIds.has(c.id) ? 'x' : 'plus'} size={15} />
            {enrolledIds.has(c.id) ? 'Leave course' : 'Enrol'}
          </button>
        </div>
      </div>
    {/each}
  </div>
{/if}
