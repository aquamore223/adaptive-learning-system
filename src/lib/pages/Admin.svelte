<script>
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { page } from '$app/stores';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const tabs = [
    ['invitations', 'Invitations', 'mail'],
    ['members', 'Members', 'users'],
    ['departments', 'Departments', 'layers'],
    ['courses', 'Courses', 'book-open']
  ];

  const validTabs = tabs.map((t) => t[0]);
  let tab = 'invitations';
  $: {
    const requested = $page.url.searchParams.get('tab');
    if (requested && validTabs.includes(requested) && requested !== tab) tab = requested;
  }
  function setTab(next) {
    tab = next;
    goto('/admin?tab=' + next, { replaceState: true, noScroll: true, keepFocus: true });
  }
  let members = [], departments = [], courses = [], invitations = [];
  let loading = true, busy = false, error = '', success = '';
  let newDept = '';

  const blankInvite = () => ({
    role: 'student',
    email: '',
    department_id: '',
    course_id: '',
    max_uses: 1,
    expires_in_days: 7,
    label: ''
  });
  let invite = blankInvite();
  let created = null;
  let showInviteForm = false;

  async function load() {
    [members, departments, courses, invitations] = await Promise.all([
      api.members(),
      api.departments(),
      api.courses(),
      api.invitations()
    ]);
  }
  const run = async (fn, msg) => {
    error = ''; success = '';
    try {
      await fn();
      if (msg) success = typeof msg === 'function' ? msg() : msg;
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
  $: lecturers = activeMembers.filter((m) => m.role === 'lecturer' || m.role === 'university_admin');
  $: staffCount = activeMembers.filter((m) => m.role !== 'student').length;
  $: activeInvites = invitations.filter((i) => !i.revoked_at && i.uses < i.max_uses && (!i.expires_at || new Date(i.expires_at) > new Date()));
  const deptName = (id) => departments.find((d) => d.id === id)?.name || '—';

  function inviteStatus(i) {
    if (i.revoked_at) return { label: 'Revoked', tone: 'clay' };
    if (i.uses >= i.max_uses) return { label: 'Used up', tone: 'forest' };
    if (i.expires_at && new Date(i.expires_at) <= new Date()) return { label: 'Expired', tone: 'clay' };
    return { label: 'Active', tone: 'forest' };
  }
  const roleLabel = (r) => String(r || '').replace(/_/g, ' ');

  async function createInvite() {
    error = ''; success = ''; busy = true;
    try {
      const payload = {
        role: invite.role,
        email: invite.email.trim() || null,
        department_id: invite.department_id || null,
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

  const addDept = () => run(async () => {
    const name = newDept.trim();
    if (!name) return;
    await api.createDepartment(name);
    newDept = '';
  }, 'Department added.');
  const delDept = (d) => {
    if (!confirm(`Delete department “${d.name}”? Courses that use it must be removed or reassigned first.`)) return;
    run(() => api.deleteDepartment(d.id), 'Department deleted.');
  };

  const assign = (c, lecturer_id) =>
    run(() => api.updateCourse(c.id, { lecturer_id: lecturer_id || null }), `Lecturer updated for ${c.code}.`);
  const deleteCourse = (c) => {
    if (!confirm(`Delete ${c.code} and all of its topics, questions and enrolments?`)) return;
    run(() => api.deleteCourse(c.id), `${c.code} deleted.`);
  };
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">University administration</span>
    <h1>{$profile.university_name || 'Your university'}</h1>
    <p class="muted">Invite staff and students, manage membership roles, and keep the academic structure in order.</p>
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
        <p class="muted small" style="margin:0">Individual codes are single-use. Group codes can be shared with a cohort or course, with a fixed usage limit and expiry.</p>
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
            <label for="ic">Restrict to course (optional)</label>
            <select id="ic" bind:value={invite.course_id}>
              <option value="">No course restriction</option>
              {#each courses as c}<option value={c.id}>{c.code} — {c.title}</option>{/each}
            </select>
          </div>
        </div>

        <div class="form-grid">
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
                {#if i.courses?.code}<div class="small muted">{i.courses.code}</div>{/if}
                {#if i.departments?.name}<div class="small muted">{i.departments.name}</div>{/if}
                {#if !i.email && !i.courses?.code && !i.departments?.name}<span class="muted">Open group code</span>{/if}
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
  <div class="card">
    <div class="card-head">
      <div>
        <h2>Members <span class="badge">{members.length}</span></h2>
        <p class="muted small" style="margin:0">Roles live in your university workspace. Students and lecturers join only through an invitation.</p>
      </div>
      <span class="icon-tile"><Icon name="users" size={21} /></span>
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Name</th><th>E-mail</th><th>Matric</th><th>Department</th><th>Role</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each members as m}
            <tr>
              <td data-label="Name"><b>{m.full_name || '—'}</b>{#if m.status !== 'active'}<div class="small muted" style="text-transform:capitalize">{m.status}</div>{/if}</td>
              <td data-label="E-mail">{m.email}</td>
              <td data-label="Matric">{m.matric_no || '—'}</td>
              <td data-label="Department">{deptName(m.department_id)}</td>
              <td data-label="Role">
                <select value={m.role} aria-label={'Role for ' + (m.full_name || m.email)} disabled={m.user_id === $profile.id} on:change={(e) => changeRole(m, e.target.value)} style="width:auto">
                  <option value="student">student</option>
                  <option value="lecturer">lecturer</option>
                  <option value="university_admin">university admin</option>
                </select>
              </td>
              <td data-label="">
                <div class="row end">
                  {#if m.user_id !== $profile.id && m.status === 'active'}
                    <button class="btn danger sm" type="button" on:click={() => removeMember(m)}>
                      <Icon name="x" size={14} /> Remove
                    </button>
                  {/if}
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="6" class="muted">No members yet. Invite staff and students to get started.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>
{:else if tab === 'departments'}
  <div class="card">
    <div class="card-head">
      <div>
        <h2>Departments <span class="badge">{departments.length}</span></h2>
        <p class="muted small" style="margin:0">Departments group courses and member profiles inside your university.</p>
      </div>
      <span class="icon-tile brass"><Icon name="layers" size={21} /></span>
    </div>

    <form class="row" on:submit|preventDefault={addDept} style="margin-bottom:1rem">
      <input bind:value={newDept} placeholder="e.g. Computer Science" required style="max-width:340px" />
      <button class="btn"><Icon name="plus" size={16} /> Add department</button>
    </form>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Department</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each departments as d}
            <tr>
              <td data-label="Department"><b>{d.name}</b></td>
              <td data-label="">
                <div class="row end">
                  <button class="btn ghost sm" type="button" on:click={() => delDept(d)}><Icon name="trash" size={14} /> Delete</button>
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="2" class="muted">No departments yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>
{:else}
  <div class="card">
    <div class="card-head">
      <div>
        <h2>Courses <span class="badge">{courses.length}</span></h2>
        <p class="muted small" style="margin:0">Assign each course to a lecturer. Students can only see and join courses that have a lecturer.</p>
      </div>
      <span class="icon-tile slate"><Icon name="book-open" size={21} /></span>
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>Code</th><th>Title</th><th>Department</th><th>Level / Sem.</th><th>Lecturer</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each courses as c}
            <tr>
              <td data-label="Code"><b>{c.code}</b></td>
              <td data-label="Title">{c.title}</td>
              <td data-label="Department">{c.departments?.name || '—'}</td>
              <td data-label="Level / Sem.">{c.level} level · {c.semester}</td>
              <td data-label="Lecturer">
                <select value={c.lecturer_id || ''} aria-label={'Lecturer for ' + c.code} on:change={(e) => assign(c, e.target.value)} style="width:auto">
                  <option value="">— unassigned —</option>
                  {#each lecturers as l}<option value={l.user_id}>{l.full_name || l.email}</option>{/each}
                </select>
              </td>
              <td data-label="">
                <div class="row end">
                  <button class="btn ghost sm" type="button" on:click={() => deleteCourse(c)}><Icon name="trash" size={14} /> Delete</button>
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="6" class="muted">No courses yet. A lecturer can create one from the teaching workspace.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>
{/if}
