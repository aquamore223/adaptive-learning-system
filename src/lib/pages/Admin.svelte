<script>
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { page } from '$app/stores';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const tabs = [
    ['overview', 'Overview', 'grid'],
    ['invitations', 'Invitations', 'mail'],
    ['members', 'Members', 'users'],
    ['structure', 'Academic structure', 'layers'],
    ['sessions', 'Sessions', 'calendar'],
    ['courses', 'Courses', 'book-open'],
    ['reports', 'Reports', 'bar-chart']
  ];

  const validTabs = tabs.map((t) => t[0]);
  let tab = 'overview';
  $: {
    const requested = $page.url.searchParams.get('tab');
    if (requested && validTabs.includes(requested) && requested !== tab) tab = requested;
  }
  function setTab(next) {
    tab = next;
    goto('/admin?tab=' + next, { replaceState: true, noScroll: true, keepFocus: true });
  }

  let members = [], departments = [], faculties = [], programmes = [], sessions = [], courses = [],
    invitations = [], stats = null;
  let loading = true, busy = false, error = '', success = '';

  let newDept = '', newDeptFaculty = '';
  let newFaculty = '';
  let newProgramme = '', newProgrammeFaculty = '';
  let newSession = { name: '', starts_on: '', ends_on: '', is_current: false };

  let memberFilter = { role: 'all', status: 'active', q: '' };
  let editingMember = null;

  const blankInvite = () => ({
    role: 'student',
    email: '',
    department_id: '',
    programme_id: '',
    level: '',
    course_id: '',
    max_uses: 1,
    expires_in_days: 7,
    label: ''
  });
  let invite = blankInvite();
  let created = null;
  let showInviteForm = false;

  async function load() {
    [members, departments, faculties, programmes, sessions, courses, invitations] = await Promise.all([
      api.members(),
      api.departments(),
      api.faculties(),
      api.programmes(),
      api.sessions(),
      api.courses(),
      api.invitations()
    ]);
    stats = await api.universityStats().catch(() => null);
  }
  const run = async (fn, msg) => {
    error = ''; success = '';
    try {
      const out = await fn();
      if (msg) success = typeof msg === 'function' ? msg(out) : msg;
      await load();
    } catch (e) {
      error = e.message;
    }
  };
  onMount(async () => {
    try { await load(); } catch (e) { error = e.message; }
    loading = false;
  });

  $: activeMembers = members.filter((m) => m.status === 'active');
  $: pendingMembers = members.filter((m) => m.status !== 'active');
  $: lecturers = activeMembers.filter((m) => m.role === 'lecturer' || m.role === 'university_admin');
  $: staffCount = activeMembers.filter((m) => m.role !== 'student').length;
  $: activeInvites = invitations.filter(
    (i) => !i.revoked_at && i.uses < i.max_uses && (!i.expires_at || new Date(i.expires_at) > new Date())
  );
  $: filteredMembers = members.filter((m) => {
    if (memberFilter.status !== 'all' && m.status !== memberFilter.status) return false;
    if (memberFilter.role !== 'all' && m.role !== memberFilter.role) return false;
    const q = memberFilter.q.trim().toLowerCase();
    if (!q) return true;
    return [m.full_name, m.email, m.matric_no, m.staff_id]
      .filter(Boolean)
      .some((v) => String(v).toLowerCase().includes(q));
  });

  const deptName = (id) => departments.find((d) => d.id === id)?.name || '—';
  const facultyName = (id) => faculties.find((f) => f.id === id)?.name || '—';
  const programmeName = (id) => programmes.find((p) => p.id === id)?.name || '—';
  const courseName = (id) => {
    const c = courses.find((x) => x.id === id);
    return c ? c.code : '—';
  };
  const roleLabel = (r) => String(r || '').replace(/_/g, ' ');
  const currentSession = () => sessions.find((s) => s.is_current);

  function inviteStatus(i) {
    if (i.revoked_at) return { label: 'Revoked', tone: 'clay' };
    if (i.uses >= i.max_uses) return { label: 'Used up', tone: 'forest' };
    if (i.expires_at && new Date(i.expires_at) <= new Date()) return { label: 'Expired', tone: 'clay' };
    return { label: 'Active', tone: 'forest' };
  }

  async function createInvite() {
    error = ''; success = ''; busy = true;
    try {
      const payload = {
        role: invite.role,
        email: invite.email.trim() || null,
        department_id: invite.department_id || null,
        programme_id: invite.programme_id || null,
        level: invite.level === '' ? null : Number(invite.level),
        course_id: invite.course_id || null,
        max_uses: Number(invite.max_uses) || 1,
        expires_in_days: Number(invite.expires_in_days) || 7,
        label: invite.label.trim() || null
      };
      created = await api.createInvitation(payload);
      success = 'Invitation created. Copy the code now — it is shown only once.';
      invite = blankInvite();
      await load();
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  async function copyCode() {
    try {
      await navigator.clipboard.writeText(created.code);
      success = 'Invitation code copied.';
    } catch {
      error = 'Copy failed — select the code and copy it manually.';
    }
  }

  const changeRole = (m, role) =>
    run(() => api.setMemberRole(m.user_id, role), `${m.full_name || m.email} is now a ${roleLabel(role)}.`);
  const removeMember = (m) => {
    if (!confirm(`Remove ${m.full_name || m.email} from this university?`)) return;
    run(() => api.removeMember(m.user_id), `${m.full_name || m.email} was removed.`);
  };
  const revoke = (i) => {
    if (!confirm('Revoke this invitation? It can no longer be redeemed.')) return;
    run(() => api.revokeInvitation(i.id), 'Invitation revoked.');
  };

  function startEdit(m) {
    editingMember = {
      user_id: m.user_id,
      full_name: m.full_name || '',
      department_id: m.department_id || '',
      programme_id: m.programme_id || '',
      level: m.level ?? '',
      matric_no: m.matric_no || '',
      staff_id: m.staff_id || '',
      role: m.role
    };
  }
  const saveMember = () => run(async () => {
    await api.updateMemberDetails(editingMember.user_id, editingMember);
    const name = editingMember.full_name || 'Member';
    editingMember = null;
    return name;
  }, (name) => `${name} updated.`);

  const addFaculty = () => run(async () => {
    const name = newFaculty.trim();
    if (!name) throw new Error('Enter a faculty name.');
    await api.createFaculty(name);
    newFaculty = '';
  }, 'Faculty added.');
  const delFaculty = (f) => {
    if (!confirm(`Delete faculty “${f.name}”? Programmes and departments will be detached from it.`)) return;
    run(() => api.deleteFaculty(f.id), 'Faculty deleted.');
  };

  const addProgramme = () => run(async () => {
    const name = newProgramme.trim();
    if (!name) throw new Error('Enter a programme name.');
    await api.createProgramme({ name, faculty_id: newProgrammeFaculty || null });
    newProgramme = '';
  }, 'Programme added.');
  const delProgramme = (p) => {
    if (!confirm(`Delete programme “${p.name}”? Members and courses keep their records but lose the programme link.`)) return;
    run(() => api.deleteProgramme(p.id), 'Programme deleted.');
  };

  const addDept = () => run(async () => {
    const name = newDept.trim();
    if (!name) throw new Error('Enter a department name.');
    await api.createDepartment(name, newDeptFaculty || null);
    newDept = '';
  }, 'Department added.');
  const delDept = (d) => {
    if (!confirm(`Delete department “${d.name}”? Courses that use it must be removed or reassigned first.`)) return;
    run(() => api.deleteDepartment(d.id), 'Department deleted.');
  };

  const addSession = () => run(async () => {
    if (!newSession.name.trim()) throw new Error('Enter a session name, e.g. 2025/2026.');
    await api.createSession({
      name: newSession.name.trim(),
      starts_on: newSession.starts_on || null,
      ends_on: newSession.ends_on || null,
      is_current: newSession.is_current
    });
    newSession = { name: '', starts_on: '', ends_on: '', is_current: false };
  }, 'Academic session added.');
  const makeCurrent = (s) => run(() => api.setCurrentSession(s.id), `${s.name} is now the current session.`);
  const delSession = (s) => {
    if (!confirm(`Delete session “${s.name}”? Courses linked to it keep their other details.`)) return;
    run(() => api.deleteSession(s.id), 'Session deleted.');
  };

  const assign = (c, lecturer_id) =>
    run(() => api.updateCourse(c.id, { lecturer_id: lecturer_id || null }), `Lecturer updated for ${c.code}.`);
  const publish = (c) => run(
    () => api.updateCourse(c.id, {
      is_published: !c.is_published,
      published_at: c.is_published ? null : new Date().toISOString()
    }),
    c.is_published ? `${c.code} moved back to draft.` : `${c.code} is published.`
  );
  const registration = (c) => run(
    () => api.updateCourse(c.id, { registration_open: !c.registration_open }),
    c.registration_open ? `Registration closed for ${c.code}.` : `Registration opened for ${c.code}.`
  );
  const answers = (c) => run(
    () => api.updateCourse(c.id, { show_answers: !c.show_answers }),
    c.show_answers ? `Answer review disabled for ${c.code}.` : `Answer review enabled for ${c.code}.`
  );
  const deleteCourse = (c) => {
    if (!confirm(`Delete ${c.code} and all of its topics, questions and enrolments?`)) return;
    run(() => api.deleteCourse(c.id), `${c.code} deleted.`);
  };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">University administration</span>
    <h1>{$profile.university_name || 'Your university'}</h1>
    <p class="muted">Run your academic structure, invite staff and students, publish courses and monitor participation.</p>
  </div>
  <span class="badge forest"><Icon name="shield" size={13} /> University admin</span>
</div>

<div class="seg" style="margin-bottom:1rem;flex-wrap:wrap">
  {#each tabs as [key, label, icon]}
    <button type="button" class="taught" class:on={tab === key} on:click={() => setTab(key)}>
      <Icon name={icon} size={14} /> {label}
    </button>
  {/each}
</div>

<Alert {error} {success} />

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>
{:else if tab === 'overview'}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{stats?.students ?? 0}</span><span class="lab">Students</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="graduation-cap" size={19} /></span><span class="num">{stats?.lecturers ?? 0}</span><span class="lab">Lecturers</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="book-open" size={19} /></span><span class="num">{stats?.published_courses ?? 0}</span><span class="lab">Published courses</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="zap" size={19} /></span><span class="num">{stats?.attempts ?? 0}</span><span class="lab">Practice attempts</span></div>
  </div>

  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="clock" size={19} /></span><span class="num">{stats?.published_assessments ?? 0}</span><span class="lab">Published assessments</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="file-text" size={19} /></span><span class="num">{stats?.assessment_submissions ?? 0}</span><span class="lab">Assessment submissions</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{stats?.active_members ?? 0}{stats?.seat_limit ? ' / ' + stats.seat_limit : ''}</span><span class="lab">Seats used</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="mail" size={19} /></span><span class="num">{stats?.invitations_active ?? activeInvites.length}</span><span class="lab">Active invitations</span></div>
  </div>

  <div class="grid c2">
    <div class="card">
      <div class="card-head">
        <div>
          <h2>Workspace at a glance</h2>
          <p class="muted small" style="margin:0">Your current session and the size of your academic structure.</p>
        </div>
        <span class="icon-tile brass"><Icon name="layers" size={21} /></span>
      </div>
      <div class="stack">
        <div class="row between"><span class="muted">Current session</span><b>{currentSession()?.name || 'Not set'}</b></div>
        <div class="row between"><span class="muted">Faculties</span><b>{stats?.faculties ?? faculties.length}</b></div>
        <div class="row between"><span class="muted">Programmes</span><b>{stats?.programmes ?? programmes.length}</b></div>
        <div class="row between"><span class="muted">Departments</span><b>{stats?.departments ?? departments.length}</b></div>
        <div class="row between"><span class="muted">Open registration</span><b>{stats?.open_registration ?? 0} course(s)</b></div>
        <div class="row between"><span class="muted">Active invitations</span><b>{stats?.invitations_active ?? activeInvites.length}</b></div>
      </div>
      <div class="row" style="margin-top:1rem">
        <button class="btn sm" type="button" on:click={() => setTab('invitations')}><Icon name="mail" size={15} /> Invite people</button>
        <button class="btn ghost sm" type="button" on:click={() => setTab('structure')}><Icon name="layers" size={15} /> Academic structure</button>
        <button class="btn ghost sm" type="button" on:click={() => setTab('reports')}><Icon name="bar-chart" size={15} /> Reports</button>
      </div>
    </div>

    <div class="card">
      <div class="card-head">
        <div>
          <h2>Active members</h2>
          <p class="muted small" style="margin:0">Accounts currently linked to your university.</p>
        </div>
        <span class="icon-tile"><Icon name="users" size={21} /></span>
      </div>
      <div class="table-wrap table-cards">
        <table>
          <thead><tr><th>Name</th><th>Role</th><th>Status</th></tr></thead>
          <tbody>
            {#each activeMembers.slice(0, 6) as m}
              <tr>
                <td data-label="Name"><b>{m.full_name || '—'}</b><div class="small muted">{m.email}</div></td>
                <td data-label="Role" style="text-transform:capitalize">{roleLabel(m.role)}</td>
                <td data-label="Status"><span class="badge forest">{m.status}</span></td>
              </tr>
            {:else}
              <tr><td colspan="3" class="muted">No members yet. Invite your first lecturer or student.</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
    </div>
  </div>

  <div class="card" style="margin-top:1rem">
    <div class="card-head">
      <div>
        <h2>Course lifecycle</h2>
        <p class="muted small" style="margin:0">Publish a course, open registration, then let students enrol. Draft courses are invisible to students.</p>
      </div>
      <span class="icon-tile slate"><Icon name="book-open" size={21} /></span>
    </div>
    <div class="grid c3">
      {#each courses.slice(0, 6) as c}
        <div class="card flat tint" style="padding:.9rem">
          <div class="row between" style="align-items:flex-start">
            <div><span class="badge brass">{c.code}</span><div class="small muted" style="margin-top:.35rem">{c.title}</div></div>
            <span class="badge {c.is_published ? 'forest' : 'clay'}">{c.is_published ? 'Published' : 'Draft'}</span>
          </div>
          <div class="small muted" style="margin-top:.5rem">
            {c.registration_open ? 'Registration open' : 'Registration closed'} · {c.level} level
          </div>
        </div>
      {:else}
        <p class="muted small">No courses yet. A lecturer can create one from the teaching workspace.</p>
      {/each}
    </div>
  </div>

{:else if tab === 'invitations'}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="mail" size={19} /></span><span class="num">{invitations.length}</span><span class="lab">Invitations issued</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="check-circle" size={19} /></span><span class="num">{activeInvites.length}</span><span class="lab">Ready to use</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{activeMembers.length}</span><span class="lab">Active members</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="graduation-cap" size={19} /></span><span class="num">{staffCount}</span><span class="lab">Staff accounts</span></div>
  </div>

  {#if created}
    <div class="card" style="border-color:color-mix(in srgb,var(--brass) 45%,transparent);margin-bottom:1rem">
      <div class="card-head">
        <div>
          <h2 style="margin:0">Invitation ready</h2>
          <p class="muted small" style="margin:.2rem 0 0">
            {#if created.email}Send this code to <b>{created.email}</b>.{:else}Share this code with the people you are inviting.{/if}
            It allows up to <b>{created.max_uses}</b> use{created.max_uses === 1 ? '' : 's'} and expires on
            <b>{new Date(created.expires_at).toLocaleDateString()}</b>.
          </p>
        </div>
        <span class="icon-tile brass"><Icon name="mail" size={21} /></span>
      </div>
      <div class="row" style="flex-wrap:wrap">
        <code style="font-size:1.1rem;letter-spacing:.12em;background:var(--paper-2);padding:.6rem .9rem;border-radius:10px">{created.code}</code>
        <button class="btn sm" type="button" on:click={copyCode}><Icon name="check" size={15} /> Copy code</button>
        <button class="btn ghost sm" type="button" on:click={() => (created = null)}>Dismiss</button>
      </div>
    </div>
  {/if}

  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>Create an invitation</h2>
        <p class="muted small" style="margin:0">Codes are restricted to the role you choose. Students and staff redeem them on the matching registration page.</p>
      </div>
      <button class="btn sm" type="button" on:click={() => (showInviteForm = !showInviteForm)}>
        <Icon name={showInviteForm ? 'chevron-up' : 'plus'} size={15} /> {showInviteForm ? 'Hide form' : 'New invitation'}
      </button>
    </div>

    {#if showInviteForm}
      <form on:submit|preventDefault={createInvite}>
        <div class="form-grid">
          <div>
            <label for="ir">Role</label>
            <select id="ir" bind:value={invite.role}>
              <option value="student">Student</option>
              <option value="lecturer">Lecturer</option>
              <option value="university_admin">University administrator</option>
            </select>
          </div>
          <div>
            <label for="ie">E-mail binding (optional)</label>
            <input id="ie" type="email" bind:value={invite.email} placeholder="Only this address can redeem" />
          </div>
        </div>

        <div class="form-grid">
          <div>
            <label for="idp">Department (optional)</label>
            <select id="idp" bind:value={invite.department_id}>
              <option value="">No department</option>
              {#each departments as d}<option value={d.id}>{d.name}</option>{/each}
            </select>
          </div>
          <div>
            <label for="ipg">Programme (optional)</label>
            <select id="ipg" bind:value={invite.programme_id}>
              <option value="">No programme</option>
              {#each programmes as p}<option value={p.id}>{p.name}</option>{/each}
            </select>
          </div>
          <div>
            <label for="ilv">Level (optional)</label>
            <select id="ilv" bind:value={invite.level}>
              <option value="">Any level</option>
              {#each [100, 200, 300, 400, 500] as l}<option value={l}>{l} level</option>{/each}
            </select>
          </div>
        </div>

        <div class="form-grid">
          <div>
            <label for="ic">Restrict to course (optional)</label>
            <select id="ic" bind:value={invite.course_id}>
              <option value="">No course restriction</option>
              {#each courses as c}<option value={c.id}>{c.code} — {c.title}</option>{/each}
            </select>
          </div>
          <div>
            <label for="im">Usage limit</label>
            <input id="im" type="number" min="1" max="1000" bind:value={invite.max_uses} />
          </div>
          <div>
            <label for="idx">Expires in (days)</label>
            <input id="idx" type="number" min="1" max="365" bind:value={invite.expires_in_days} />
          </div>
        </div>

        <div class="field">
          <label for="il">Label (optional)</label>
          <input id="il" bind:value={invite.label} placeholder="e.g. CSC 301 group invitation" />
        </div>

        <button class="btn" disabled={busy} type="submit">
          {#if busy}<span class="spinner sm"></span> Creating…{:else}<Icon name="plus" size={16} /> Create invitation{/if}
        </button>
      </form>
    {:else}
      <p class="muted small" style="margin:0">Use a single-use code for one person, or set a higher usage limit to onboard a full course group.</p>
    {/if}
  </div>

  <div class="card">
    <div class="card-head">
      <div>
        <h2>Invitations <span class="badge">{invitations.length}</span></h2>
        <p class="muted small" style="margin:0">Codes are stored as hashes. Only the prefix is shown after creation.</p>
      </div>
      <span class="icon-tile brass"><Icon name="mail" size={21} /></span>
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Code</th><th>Role</th><th>Audience</th><th>Uses</th><th>Expires</th><th>Status</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each invitations as i}
            {@const st = inviteStatus(i)}
            <tr>
              <td data-label="Code"><code>{i.code_prefix}…</code>{#if i.label}<div class="small muted">{i.label}</div>{/if}</td>
              <td data-label="Role" style="text-transform:capitalize">{roleLabel(i.role)}</td>
              <td data-label="Audience">
                {#if i.email}<div>{i.email}</div>{/if}
                {#if i.programmes?.name}<div class="small muted">{i.programmes.name}{#if i.level} · {i.level} level{/if}</div>{/if}
                {#if i.courses?.code}<div class="small muted">{i.courses.code}</div>{/if}
                {#if i.departments?.name}<div class="small muted">{i.departments.name}</div>{/if}
                {#if !i.email && !i.courses?.code && !i.departments?.name && !i.programmes?.name}<span class="muted">Open group code</span>{/if}
              </td>
              <td data-label="Uses">{i.uses} / {i.max_uses}</td>
              <td data-label="Expires">{i.expires_at ? new Date(i.expires_at).toLocaleDateString() : 'Never'}</td>
              <td data-label="Status"><span class="badge {st.tone}" style="text-transform:capitalize">{st.label}</span></td>
              <td data-label="">
                <div class="row end">
                  {#if !i.revoked_at && i.uses < i.max_uses}
                    <button class="btn danger sm" type="button" on:click={() => revoke(i)}>
                      <Icon name="x" size={14} /> Revoke
                    </button>
                  {/if}
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="7" class="muted">No invitations yet. Create your first one above.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

{:else if tab === 'members'}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>Members <span class="badge">{members.length}</span></h2>
        <p class="muted small" style="margin:0">Roles live in your university workspace. Accounts join only through an invitation.</p>
      </div>
      <span class="icon-tile"><Icon name="users" size={21} /></span>
    </div>

    <div class="form-grid" style="margin-bottom:1rem">
      <div>
        <label for="mfq">Search</label>
        <input id="mfq" bind:value={memberFilter.q} placeholder="Name, e-mail, matric or staff ID" />
      </div>
      <div>
        <label for="mfr">Role</label>
        <select id="mfr" bind:value={memberFilter.role}>
          <option value="all">All roles</option>
          <option value="student">Students</option>
          <option value="lecturer">Lecturers</option>
          <option value="university_admin">Administrators</option>
        </select>
      </div>
      <div>
        <label for="mfs">Status</label>
        <select id="mfs" bind:value={memberFilter.status}>
          <option value="active">Active</option>
          <option value="removed">Removed</option>
          <option value="suspended">Suspended</option>
          <option value="all">All statuses</option>
        </select>
      </div>
    </div>

    {#if editingMember}
      <div class="card flat tint" style="padding:1rem;margin-bottom:1rem">
        <div class="card-head">
          <div><h3 style="margin:0">Edit member details</h3><p class="muted small" style="margin:0">Changes are checked against your university and duplicate identifiers.</p></div>
          <button class="btn ghost sm" type="button" on:click={() => (editingMember = null)}>Cancel</button>
        </div>
        <div class="form-grid">
          <div><label for="efn">Full name</label><input id="efn" bind:value={editingMember.full_name} /></div>
          <div>
            <label for="edp">Department</label>
            <select id="edp" bind:value={editingMember.department_id}>
              <option value="">No department</option>
              {#each departments as d}<option value={d.id}>{d.name}</option>{/each}
            </select>
          </div>
          <div>
            <label for="epg">Programme</label>
            <select id="epg" bind:value={editingMember.programme_id}>
              <option value="">No programme</option>
              {#each programmes as p}<option value={p.id}>{p.name}</option>{/each}
            </select>
          </div>
          <div>
            <label for="elv">Level</label>
            <select id="elv" bind:value={editingMember.level}>
              <option value="">No level</option>
              {#each [100, 200, 300, 400, 500] as l}<option value={l}>{l} level</option>{/each}
            </select>
          </div>
          {#if editingMember.role === 'student'}
            <div><label for="emn">Matric number</label><input id="emn" bind:value={editingMember.matric_no} /></div>
          {:else}
            <div><label for="esid">Staff ID</label><input id="esid" bind:value={editingMember.staff_id} /></div>
          {/if}
        </div>
        <button class="btn" type="button" on:click={saveMember}><Icon name="check" size={16} /> Save changes</button>
      </div>
    {/if}

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Name</th><th>E-mail</th><th>Matric / Staff</th><th>Department</th><th>Programme</th><th>Level</th><th>Role</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each filteredMembers as m}
            <tr>
              <td data-label="Name"><b>{m.full_name || '—'}</b>{#if m.status !== 'active'}<div class="small muted" style="text-transform:capitalize">{m.status}</div>{/if}</td>
              <td data-label="E-mail">{m.email}</td>
              <td data-label="Matric / Staff">{m.matric_no || m.staff_id || '—'}</td>
              <td data-label="Department">{deptName(m.department_id)}</td>
              <td data-label="Programme">{programmeName(m.programme_id)}</td>
              <td data-label="Level">{m.level || '—'}</td>
              <td data-label="Role">
                <select value={m.role} aria-label={'Role for ' + (m.full_name || m.email)} disabled={m.user_id === $profile.id} on:change={(e) => changeRole(m, e.target.value)} style="width:auto">
                  <option value="student">student</option>
                  <option value="lecturer">lecturer</option>
                  <option value="university_admin">university admin</option>
                </select>
              </td>
              <td data-label="">
                <div class="row end">
                  <button class="btn ghost sm" type="button" on:click={() => startEdit(m)}><Icon name="pencil" size={14} /> Edit</button>
                  {#if m.user_id !== $profile.id && m.status === 'active'}
                    <button class="btn danger sm" type="button" on:click={() => removeMember(m)}>
                      <Icon name="x" size={14} /> Remove
                    </button>
                  {/if}
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="8" class="muted">No members match these filters.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
    {#if pendingMembers.length}
      <p class="muted small" style="margin:.7rem 0 0">{pendingMembers.length} inactive or removed membership record{pendingMembers.length === 1 ? '' : 's'} are hidden by the status filter.</p>
    {/if}
  </div>

{:else if tab === 'structure'}
  <div class="grid c3" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="layers" size={19} /></span><span class="num">{faculties.length}</span><span class="lab">Faculties</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="award" size={19} /></span><span class="num">{programmes.length}</span><span class="lab">Programmes</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="book" size={19} /></span><span class="num">{departments.length}</span><span class="lab">Departments</span></div>
  </div>

  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div><h2>Faculties</h2><p class="muted small" style="margin:0">Faculties group related programmes and departments.</p></div>
      <span class="icon-tile brass"><Icon name="layers" size={21} /></span>
    </div>
    <form class="row" on:submit|preventDefault={addFaculty} style="margin-bottom:1rem">
      <input bind:value={newFaculty} aria-label="New faculty name" placeholder="e.g. Faculty of Science" required style="max-width:340px" />
      <button class="btn"><Icon name="plus" size={16} /> Add faculty</button>
    </form>
    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Faculty</th><th>Programmes</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each faculties as f}
            <tr>
              <td data-label="Faculty"><b>{f.name}</b></td>
              <td data-label="Programmes">{programmes.filter((p) => p.faculty_id === f.id).length}</td>
              <td data-label=""><div class="row end"><button class="btn ghost sm" type="button" on:click={() => delFaculty(f)}><Icon name="trash" size={14} /> Delete</button></div></td>
            </tr>
          {:else}
            <tr><td colspan="3" class="muted">No faculties yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div><h2>Programmes</h2><p class="muted small" style="margin:0">Students belong to a programme and a level; courses can target a programme.</p></div>
      <span class="icon-tile"><Icon name="award" size={21} /></span>
    </div>
    <form class="row" on:submit|preventDefault={addProgramme} style="margin-bottom:1rem">
      <input bind:value={newProgramme} aria-label="New programme name" placeholder="e.g. B.Sc. Computer Science" required style="max-width:340px" />
      <select bind:value={newProgrammeFaculty} aria-label="Faculty for the new programme" style="max-width:240px">
        <option value="">No faculty</option>
        {#each faculties as f}<option value={f.id}>{f.name}</option>{/each}
      </select>
      <button class="btn"><Icon name="plus" size={16} /> Add programme</button>
    </form>
    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Programme</th><th>Faculty</th><th>Members</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each programmes as p}
            <tr>
              <td data-label="Programme"><b>{p.name}</b></td>
              <td data-label="Faculty">{facultyName(p.faculty_id)}</td>
              <td data-label="Members">{members.filter((m) => m.programme_id === p.id).length}</td>
              <td data-label=""><div class="row end"><button class="btn ghost sm" type="button" on:click={() => delProgramme(p)}><Icon name="trash" size={14} /> Delete</button></div></td>
            </tr>
          {:else}
            <tr><td colspan="4" class="muted">No programmes yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <div><h2>Departments</h2><p class="muted small" style="margin:0">Departments group courses and member profiles inside your university.</p></div>
      <span class="icon-tile brass"><Icon name="book" size={21} /></span>
    </div>
    <form class="row" on:submit|preventDefault={addDept} style="margin-bottom:1rem">
      <input bind:value={newDept} aria-label="New department name" placeholder="e.g. Computer Science" required style="max-width:340px" />
      <select bind:value={newDeptFaculty} aria-label="Faculty for the new department" style="max-width:240px">
        <option value="">No faculty</option>
        {#each faculties as f}<option value={f.id}>{f.name}</option>{/each}
      </select>
      <button class="btn"><Icon name="plus" size={16} /> Add department</button>
    </form>
    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Department</th><th>Faculty</th><th>Courses</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each departments as d}
            <tr>
              <td data-label="Department"><b>{d.name}</b></td>
              <td data-label="Faculty">{facultyName(d.faculty_id)}</td>
              <td data-label="Courses">{courses.filter((c) => c.department_id === d.id).length}</td>
              <td data-label=""><div class="row end"><button class="btn ghost sm" type="button" on:click={() => delDept(d)}><Icon name="trash" size={14} /> Delete</button></div></td>
            </tr>
          {:else}
            <tr><td colspan="4" class="muted">No departments yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

{:else if tab === 'sessions'}
  <div class="card" style="margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2>Sessions <span class="badge">{sessions.length}</span></h2>
        <p class="muted small" style="margin:0">Courses belong to an academic session. Exactly one session can be current.</p>
      </div>
      <span class="icon-tile brass"><Icon name="calendar" size={21} /></span>
    </div>

    <form class="form-grid" on:submit|preventDefault={addSession} style="margin-bottom:1rem">
      <div><label for="sn">Session name</label><input id="sn" bind:value={newSession.name} placeholder="2025/2026" required /></div>
      <div><label for="ss">Starts on</label><input id="ss" type="date" bind:value={newSession.starts_on} /></div>
      <div><label for="se">Ends on</label><input id="se" type="date" bind:value={newSession.ends_on} /></div>
      <div>
        <label for="sc">Current</label>
        <select id="sc" bind:value={newSession.is_current}>
          <option value={false}>No</option>
          <option value={true}>Yes</option>
        </select>
      </div>
      <button class="btn"><Icon name="plus" size={16} /> Add session</button>
    </form>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Session</th><th>Starts</th><th>Ends</th><th>Courses</th><th>Status</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each sessions as s}
            <tr>
              <td data-label="Session"><b>{s.name}</b></td>
              <td data-label="Starts">{s.starts_on ? new Date(s.starts_on).toLocaleDateString() : '—'}</td>
              <td data-label="Ends">{s.ends_on ? new Date(s.ends_on).toLocaleDateString() : '—'}</td>
              <td data-label="Courses">{courses.filter((c) => c.session_id === s.id).length}</td>
              <td data-label="Status">
                {#if s.is_current}<span class="badge forest">Current</span>{:else}<span class="badge">Inactive</span>{/if}
              </td>
              <td data-label="">
                <div class="row end">
                  {#if !s.is_current}
                    <button class="btn ghost sm" type="button" on:click={() => makeCurrent(s)}><Icon name="check" size={14} /> Make current</button>
                  {/if}
                  <button class="btn danger sm" type="button" on:click={() => delSession(s)}><Icon name="trash" size={14} /> Delete</button>
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="6" class="muted">No academic sessions yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

{:else if tab === 'courses'}
  <div class="card">
    <div class="card-head">
      <div>
        <h2>Courses <span class="badge">{courses.length}</span></h2>
        <p class="muted small" style="margin:0">Assign a lecturer, publish the course, then open registration. Students never see draft courses.</p>
      </div>
      <span class="icon-tile slate"><Icon name="book-open" size={21} /></span>
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Code</th><th>Title</th><th>Department / Programme</th><th>Level / Sem.</th><th>Lecturer</th><th>Status</th><th>Registration</th><th>Answers</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each courses as c}
            <tr>
              <td data-label="Code"><b>{c.code}</b></td>
              <td data-label="Title">{c.title}</td>
              <td data-label="Department / Programme">
                <div>{c.departments?.name || '—'}</div>
                <div class="small muted">{c.programmes?.name || 'All programmes'}</div>
              </td>
              <td data-label="Level / Sem.">{c.level} level · {c.semester}<div class="small muted">{c.academic_sessions?.name || 'No session'}</div></td>
              <td data-label="Lecturer">
                <select value={c.lecturer_id || ''} aria-label={'Lecturer for ' + c.code} on:change={(e) => assign(c, e.target.value)} style="width:auto">
                  <option value="">— unassigned —</option>
                  {#each lecturers as l}<option value={l.user_id}>{l.full_name || l.email}</option>{/each}
                </select>
              </td>
              <td data-label="Status">
                <button class="chip" class:on={c.is_published} type="button" on:click={() => publish(c)}>
                  {c.is_published ? 'Published' : 'Draft'}
                </button>
              </td>
              <td data-label="Registration">
                <button class="chip" class:on={c.registration_open} type="button" on:click={() => registration(c)}>
                  {c.registration_open ? 'Open' : 'Closed'}
                </button>
              </td>
              <td data-label="Answers">
                <button class="chip" class:on={c.show_answers} type="button" on:click={() => answers(c)}>
                  {c.show_answers ? 'Shown' : 'Hidden'}
                </button>
              </td>
              <td data-label="">
                <div class="row end">
                  <button class="btn ghost sm" type="button" on:click={() => deleteCourse(c)}><Icon name="trash" size={14} /> Delete</button>
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="9" class="muted">No courses yet. A lecturer can create one from the teaching workspace.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>

{:else if tab === 'reports'}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{stats?.students ?? 0}</span><span class="lab">Students</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="book-open" size={19} /></span><span class="num">{stats?.courses ?? 0}</span><span class="lab">Courses</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="check-circle" size={19} /></span><span class="num">{stats?.enrolments ?? 0}</span><span class="lab">Enrolments</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="target" size={19} /></span><span class="num">{stats?.accuracy == null ? '—' : Math.round(stats.accuracy * 100) + '%'}</span><span class="lab">Overall accuracy</span></div>
  </div>

  <div class="grid c2">
    <div class="card">
      <div class="card-head">
        <div><h2>Teaching activity</h2><p class="muted small" style="margin:0">Live counts from your university workspace.</p></div>
        <span class="icon-tile brass"><Icon name="bar-chart" size={21} /></span>
      </div>
      <div class="stack">
        <div class="row between"><span class="muted">Questions in the bank</span><b>{stats?.questions ?? 0}</b></div>
        <div class="row between"><span class="muted">Practice attempts recorded</span><b>{stats?.attempts ?? 0}</b></div>
        <div class="row between"><span class="muted">Published courses</span><b>{stats?.published_courses ?? 0}</b></div>
        <div class="row between"><span class="muted">Open registration</span><b>{stats?.open_registration ?? 0}</b></div>
        <div class="row between"><span class="muted">Active invitations</span><b>{stats?.invitations_active ?? 0}</b></div>
        <div class="row between"><span class="muted">Current session</span><b>{stats?.current_session || 'Not set'}</b></div>
      </div>
    </div>

    <div class="card">
      <div class="card-head">
        <div><h2>Membership mix</h2><p class="muted small" style="margin:0">Who is active in your tenant right now.</p></div>
        <span class="icon-tile"><Icon name="users" size={21} /></span>
      </div>
      <div class="stack">
        <div class="row between"><span class="muted">Students</span><b>{stats?.students ?? 0}</b></div>
        <div class="row between"><span class="muted">Lecturers</span><b>{stats?.lecturers ?? 0}</b></div>
        <div class="row between"><span class="muted">Administrators</span><b>{stats?.admins ?? 0}</b></div>
        <div class="row between"><span class="muted">Departments</span><b>{stats?.departments ?? 0}</b></div>
        <div class="row between"><span class="muted">Programmes</span><b>{stats?.programmes ?? 0}</b></div>
      </div>
      <div class="row" style="margin-top:1rem">
        <button class="btn ghost sm" type="button" on:click={load}><Icon name="refresh" size={15} /> Refresh report</button>
        <button class="btn ghost sm" type="button" on:click={() => setTab('courses')}><Icon name="book-open" size={15} /> Manage courses</button>
      </div>
    </div>
  </div>

  <div class="card" style="margin-top:1rem">
    <div class="card-head">
      <div><h2>Course status</h2><p class="muted small" style="margin:0">Publishing and registration state for every course.</p></div>
      <span class="icon-tile slate"><Icon name="book-open" size={21} /></span>
    </div>
    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Code</th><th>Title</th><th>Session</th><th>Enrolments visible</th><th>State</th></tr></thead>
        <tbody>
          {#each courses as c}
            <tr>
              <td data-label="Code"><b>{c.code}</b></td>
              <td data-label="Title">{c.title}</td>
              <td data-label="Session">{c.academic_sessions?.name || '—'}</td>
              <td data-label="Enrolments visible">{c.is_published ? 'Yes' : 'No (draft)'}</td>
              <td data-label="State">
                <span class="badge {c.is_published ? 'forest' : 'clay'}">{c.is_published ? 'Published' : 'Draft'}</span>
                <span class="badge {c.registration_open ? 'brass' : ''}">{c.registration_open ? 'Registration open' : 'Registration closed'}</span>
              </td>
            </tr>
          {:else}
            <tr><td colspan="5" class="muted">No courses yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>
{/if}
