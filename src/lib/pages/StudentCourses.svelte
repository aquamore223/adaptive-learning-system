<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let courses = [], enrolledIds = new Set(), loading = true, error = '', success = '';
  let lessonsByCourse = {}, openLessons = {}, loadingLessons = {};

  async function load() {
    const [cs, en] = await Promise.all([api.courses(), api.myEnrolments()]);
    // The database only returns published courses that match the student's
    // programme and level, so no client-side "show everything" bypass exists.
    courses = cs;
    enrolledIds = new Set(en.map((e) => e.course_id));
  }
  onMount(async () => {
    try { await load(); } catch (e) { error = e.message; }
    loading = false;
  });

  async function toggle(c) {
    error = ''; success = '';
    try {
      if (enrolledIds.has(c.id)) {
        await api.unenrol($profile.id, c.id);
        success = `You have left ${c.code}.`;
      } else {
        if (!c.registration_open) throw new Error(`Registration is closed for ${c.code}. Contact your lecturer.`);
        await api.enrol($profile.id, c.id);
        success = `You are now enrolled in ${c.code}.`;
      }
      await load();
    } catch (e) { error = e.message; }
  }

  async function toggleLessons(c) {
    error = '';
    if (openLessons[c.id]) {
      openLessons = { ...openLessons, [c.id]: false };
      return;
    }
    try {
      if (!lessonsByCourse[c.id]) {
        loadingLessons = { ...loadingLessons, [c.id]: true };
        lessonsByCourse = { ...lessonsByCourse, [c.id]: await api.lessons(c.id) };
      }
      openLessons = { ...openLessons, [c.id]: true };
    } catch (e) {
      error = e.message;
    }
    loadingLessons = { ...loadingLessons, [c.id]: false };
  }

  $: enrolledCourses = courses.filter((c) => enrolledIds.has(c.id));
  $: openCourses = courses.filter((c) => !enrolledIds.has(c.id));
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Enrolment</span>
    <h1>My courses</h1>
    <p class="muted">Only published courses for your university, programme and level appear here. Enrol while registration is open, then read your lessons and practise released topics.</p>
  </div>
</div>

<Alert {error} {success} />

{#if loading}
  <div class="grid c2">
    {#each Array(4) as _}<div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>{/each}
  </div>
{:else if courses.length === 0}
  <div class="card empty">
    <div class="icon-tile"><Icon name="book-open" size={23} /></div>
    <h2>No published courses for you yet</h2>
    <p>Courses appear once a lecturer publishes them and registration is opened for your programme and level. If you think a course is missing, ask your lecturer or university administrator.</p>
    <a class="btn ghost" href="/">Back to dashboard</a>
  </div>
{:else}
  {#if enrolledCourses.length}
    <div class="card-head">
      <div>
        <h2>Enrolled courses</h2>
        <p class="muted small" style="margin:0">Your lessons and released topics are available from these courses.</p>
      </div>
      <span class="badge forest">{enrolledCourses.length} enrolled</span>
    </div>

    <div class="grid c2" style="margin-bottom:1.4rem">
      {#each enrolledCourses as c}
        <div class="card course-card">
          <div class="course-top">
            <div>
              <span class="badge brass">{c.code}</span>
              <h2 style="margin:.5rem 0 0;font-size:1.2rem">{c.title}</h2>
            </div>
            <span class="badge forest"><Icon name="check" size={13} /> Enrolled</span>
          </div>

          <div class="stack small muted" style="margin:0">
            <span class="row" style="gap:.4rem">
              <Icon name="layers" size={14} /> {c.level} level · {c.semester} semester
            </span>
            <span class="row" style="gap:.4rem">
              <Icon name="users" size={14} />
              {c.departments?.name || 'No department'}{c.lecturer?.full_name ? ' · ' + c.lecturer.full_name : ''}
            </span>
            {#if c.programmes?.name || c.academic_sessions?.name}
              <span class="row" style="gap:.4rem">
                <Icon name="award" size={14} /> {c.programmes?.name || 'All programmes'}{c.academic_sessions?.name ? ' · ' + c.academic_sessions.name : ''}
              </span>
            {/if}
          </div>

          <div class="course-foot">
            <span class="small muted">{c.registration_open ? 'Registration open' : 'Registration closed'}</span>
            <div class="row">
              <button class="btn ghost sm" type="button" on:click={() => toggleLessons(c)}>
                <Icon name="book-open" size={15} /> {openLessons[c.id] ? 'Hide lessons' : 'Lessons & materials'}
              </button>
              <button class="btn ghost sm" type="button" on:click={() => toggle(c)}>
                <Icon name="x" size={15} /> Leave
              </button>
            </div>
          </div>

          {#if openLessons[c.id]}
            <div class="stack" style="margin-top:.3rem">
              {#if loadingLessons[c.id]}
                <div class="skeleton line"></div>
              {:else}
                {#each lessonsByCourse[c.id] || [] as l}
                  <div class="card flat tint" style="padding:.9rem">
                    <div class="row between" style="align-items:flex-start">
                      <b>{l.title}</b>
                      <span class="badge">{l.topics?.title || 'Course material'}</span>
                    </div>
                    {#if l.notes}<p class="small muted" style="margin:.45rem 0 0;white-space:pre-line">{l.notes}</p>{/if}
                    {#if l.resource_url}
                      <a class="inline-link small" href={l.resource_url} target="_blank" rel="noopener">Open resource <Icon name="arrow-up-right" size={13} /></a>
                    {/if}
                  </div>
                {:else}
                  <p class="muted small" style="margin:0">No lessons have been published for this course yet.</p>
                {/each}
              {/if}
              <a class="btn sm" href={'/student/challenge?course=' + c.id}>
                Practise this course <Icon name="arrow-right" size={14} />
              </a>
            </div>
          {/if}
        </div>
      {/each}
    </div>
  {/if}

  {#if openCourses.length}
    <div class="card-head">
      <div>
        <h2>Available to join</h2>
        <p class="muted small" style="margin:0">Published courses matching your programme and level. Enrolment needs registration to be open.</p>
      </div>
      <span class="badge">{openCourses.length} available</span>
    </div>

    <div class="grid c2">
      {#each openCourses as c}
        <div class="card course-card">
          <div class="course-top">
            <div>
              <span class="badge brass">{c.code}</span>
              <h2 style="margin:.5rem 0 0;font-size:1.2rem">{c.title}</h2>
            </div>
            <span class="badge {c.registration_open ? 'forest' : 'clay'}">{c.registration_open ? 'Registration open' : 'Registration closed'}</span>
          </div>

          <div class="stack small muted" style="margin:0">
            <span class="row" style="gap:.4rem">
              <Icon name="layers" size={14} /> {c.level} level · {c.semester} semester
            </span>
            <span class="row" style="gap:.4rem">
              <Icon name="users" size={14} />
              {c.departments?.name || 'No department'}{c.lecturer?.full_name ? ' · ' + c.lecturer.full_name : ''}
            </span>
            {#if c.programmes?.name || c.academic_sessions?.name}
              <span class="row" style="gap:.4rem">
                <Icon name="award" size={14} /> {c.programmes?.name || 'All programmes'}{c.academic_sessions?.name ? ' · ' + c.academic_sessions.name : ''}
              </span>
            {/if}
          </div>

          <div class="course-foot">
            <span class="small muted">{c.registration_open ? 'Registration is open' : 'Ask your lecturer to open registration'}</span>
            <button class="btn sm" type="button" disabled={!c.registration_open} on:click={() => toggle(c)}>
              <Icon name="plus" size={15} /> Enrol
            </button>
          </div>
        </div>
      {/each}
    </div>
  {/if}
{/if}
