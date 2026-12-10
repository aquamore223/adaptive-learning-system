<script>
  import { onMount } from 'svelte';
  import { api } from '$lib/api.js';
  import { profile } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const tabs = [
    ['overview', 'Overview', 'grid'],
    ['universities', 'Universities', 'database'],
    ['subscriptions', 'Subscriptions', 'award']
  ];

  let tab = 'overview';
  let rows = [], stats = null, usage = {}, loading = true, error = '', success = '', busyId = null;
  let revealed = null;
  let subDrafts = {};
  let statusFilter = 'all';

  const plans = ['trial', 'starter', 'institution', 'enterprise'];
  const subStatuses = ['trialing', 'active', 'past_due', 'cancelled'];
  const statuses = ['pending', 'active', 'suspended', 'rejected'];

  async function load() {
    error = '';
    try {
      const [universities, platformStats, platformUsage] = await Promise.all([
        api.universities(),
        api.platformStats().catch(() => null),
        api.platformUsage().catch(() => [])
      ]);
      rows = universities;
      stats = platformStats;
      usage = Object.fromEntries((platformUsage || []).map((u) => [u.university_id, u]));
      const drafts = {};
      rows.forEach((u) => {
        drafts[u.id] = {
          plan: u.plan || 'trial',
          subscription_status: u.subscription_status || 'trialing',
          seat_limit: u.seat_limit ?? ''
        };
      });
      subDrafts = drafts;
    } catch (e) {
      error = e.message;
    }
    loading = false;
  }
  onMount(load);

  const run = async (id, fn, msg) => {
    error = ''; success = ''; busyId = id;
    try {
      const out = await fn();
      if (msg) success = typeof msg === 'function' ? msg(out) : msg;
      await load();
    } catch (e) {
      error = e.message;
    }
    busyId = null;
  };

  const approve = (u, reissue = false) => {
    const email = prompt(
      reissue
        ? `New administrator invitation for ${u.name}\n\nA fresh single-use code will be bound to this address. Any earlier unused code is revoked so only the new one works.`
        : `Administrator e-mail for ${u.name}\n\nAn invitation code will be generated for this address.`,
      u.contact_email || u.official_email || ''
    );
    if (email === null) return;
    run(
      u.id,
      async () => {
        const out = await api.approveUniversity(u.id, email);
        // Keep exactly one live administrator code per university: revoke any
        // older, still-unused codes so a lost or superseded invite dies here.
        try {
          if (out?.code) {
            const all = await api.invitations();
            const live = all
              .filter((i) => i.university_id === u.id && i.role === 'university_admin' && !i.revoked_at)
              .sort((a, b) => new Date(b.created_at) - new Date(a.created_at));
            await Promise.all(live.slice(1).map((i) => api.revokeInvitation(i.id)));
          }
        } catch {
          // The new code is already issued; a cleanup failure must not hide it.
        }
        return out;
      },
      (out) => {
        revealed = out;
        return reissue
          ? `A fresh administrator code for ${u.name} is ready below.`
          : `${u.name} is active. The administrator invitation is ready below.`;
      }
    );
  };
  const reject = (u) => {
    if (!confirm(`Reject the application from ${u.name}?`)) return;
    run(u.id, () => api.rejectUniversity(u.id), `${u.name} was rejected.`);
  };
  const suspend = (u) => {
    if (!confirm(`Suspend ${u.name}? Staff and students will lose access until reactivated.`)) return;
    run(u.id, () => api.suspendUniversity(u.id), `${u.name} is suspended.`);
  };
  const reactivate = (u) => run(u.id, () => api.reactivateUniversity(u.id), `${u.name} is active again.`);

  const saveSubscription = (u) => {
    const d = subDrafts[u.id];
    if (!d) return;
    run(
      u.id,
      () => api.updateSubscription(u.id, d.plan, d.subscription_status, d.seat_limit),
      `${u.name} subscription updated.`
    );
  };

  $: counts = {
    total: rows.length,
    pending: rows.filter((u) => u.status === 'pending').length,
    active: rows.filter((u) => u.status === 'active').length,
    suspended: rows.filter((u) => u.status === 'suspended').length,
    rejected: rows.filter((u) => u.status === 'rejected').length
  };

  $: filteredRows = statusFilter === 'all' ? rows : rows.filter((u) => u.status === statusFilter);
  $: planCounts = plans.map((p) => ({
    plan: p,
    count: rows.filter((u) => (u.plan || 'trial') === p).length
  }));
  $: seatsUsed = Object.values(usage).reduce((n, u) => n + (u.active_members || 0), 0);
  $: seatsAllocated = rows.reduce((n, u) => n + (u.seat_limit || 0), 0);
  $: usageFor = (id) => usage[id] || { active_members: 0, students: 0, lecturers: 0, admins: 0 };

  const tone = (s) => (s === 'active' ? 'forest' : s === 'pending' ? 'brass' : 'clay');

  async function copyCode() {
    try {
      await navigator.clipboard.writeText(revealed.code);
      success = 'Invitation code copied.';
    } catch {
      error = 'Copy failed — select the code and copy it manually.';
    }
  }
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Platform control</span>
    <h1>Universities</h1>
    <p class="muted">Approve applications, activate tenants, issue administrator invitations and manage subscriptions.</p>
  </div>
  <span class="badge forest"><Icon name="shield" size={13} /> {$profile.full_name || 'Platform administrator'}</span>
</div>

<div class="seg" style="margin-bottom:1rem;flex-wrap:wrap">
  {#each tabs as [key, label, icon]}
    <button type="button" class="taught" class:on={tab === key} on:click={() => (tab = key)}>
      <Icon name={icon} size={14} /> {label}
    </button>
  {/each}
</div>

<Alert {error} {success} />

{#if revealed}
  <div class="card" style="border-color:color-mix(in srgb,var(--brass) 45%,transparent);margin-bottom:1rem">
    <div class="card-head">
      <div>
        <h2 style="margin:0">Administrator invitation</h2>
        <p class="muted small" style="margin:.2rem 0 0">
          Send this one-time code to <b>{revealed.email}</b>{#if revealed.name}&nbsp;for <b>{revealed.name}</b>{/if}.{#if revealed.expires_at}&nbsp;It
            expires on {new Date(revealed.expires_at).toLocaleDateString()} and can be used once.{:else}&nbsp;It can be used
            once.{/if}
        </p>
      </div>
      <span class="icon-tile brass"><Icon name="mail" size={21} /></span>
    </div>
    <div class="row" style="flex-wrap:wrap">
      <code style="font-size:1.1rem;letter-spacing:.12em;background:var(--paper-2);padding:.6rem .9rem;border-radius:10px">{revealed.code}</code>
      <button class="btn sm" type="button" on:click={copyCode}><Icon name="check" size={15} /> Copy code</button>
      <button class="btn ghost sm" type="button" on:click={() => (revealed = null)}>Dismiss</button>
    </div>
  </div>
{/if}

{#if loading}
  <div class="card"><div class="skeleton title"></div><div class="skeleton line"></div><div class="skeleton line" style="width:70%"></div></div>
{:else if tab === 'overview'}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="database" size={19} /></span><span class="num">{stats?.universities ?? counts.total}</span><span class="lab">Universities</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="check" size={19} /></span><span class="num">{stats?.active ?? counts.active}</span><span class="lab">Active tenants</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="mail" size={19} /></span><span class="num">{stats?.pending ?? counts.pending}</span><span class="lab">Awaiting review</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="x" size={19} /></span><span class="num">{stats?.suspended ?? counts.suspended}</span><span class="lab">Suspended</span></div>
  </div>

  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{stats?.members ?? seatsUsed}</span><span class="lab">Active members</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="graduation-cap" size={19} /></span><span class="num">{stats?.students ?? 0}</span><span class="lab">Students</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="book-open" size={19} /></span><span class="num">{stats?.lecturers ?? 0}</span><span class="lab">Lecturers</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="shield" size={19} /></span><span class="num">{stats?.admins ?? 0}</span><span class="lab">University admins</span></div>
  </div>

  <div class="grid c2">
    <div class="card">
      <div class="card-head">
        <div>
          <h2>Applications</h2>
          <p class="muted small" style="margin:0">Every institution that has applied to the platform.</p>
        </div>
        <span class="icon-tile brass"><Icon name="database" size={21} /></span>
      </div>
      <div class="stack" style="gap:.55rem">
        <div class="row between"><span class="muted">Pending review</span><b>{counts.pending}</b></div>
        <div class="row between"><span class="muted">Active</span><b>{counts.active}</b></div>
        <div class="row between"><span class="muted">Suspended</span><b>{counts.suspended}</b></div>
        <div class="row between"><span class="muted">Rejected</span><b>{counts.rejected}</b></div>
      </div>
    </div>

    <div class="card">
      <div class="card-head">
        <div>
          <h2>Plan mix</h2>
          <p class="muted small" style="margin:0">Subscription plans across all tenants.</p>
        </div>
        <span class="icon-tile"><Icon name="award" size={21} /></span>
      </div>
      <div class="stack" style="gap:.55rem">
        {#each planCounts as p}
          <div class="row between"><span class="muted" style="text-transform:capitalize">{p.plan}</span><b>{p.count}</b></div>
        {/each}
        <div class="row between" style="border-top:1px solid var(--line);padding-top:.55rem">
          <span class="muted">Seats used / allocated</span><b>{seatsUsed}{seatsAllocated ? ' / ' + seatsAllocated : ''}</b>
        </div>
      </div>
    </div>
  </div>

{:else if tab === 'universities'}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="shield" size={19} /></span><span class="num">{counts.total}</span><span class="lab">Applications</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="mail" size={19} /></span><span class="num">{counts.pending}</span><span class="lab">Pending review</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="check" size={19} /></span><span class="num">{counts.active}</span><span class="lab">Active tenants</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="x" size={19} /></span><span class="num">{counts.suspended + counts.rejected}</span><span class="lab">Suspended or rejected</span></div>
  </div>

  <div class="seg" style="margin-bottom:1rem;flex-wrap:wrap" aria-label="Filter universities by status">
    <button type="button" class:on={statusFilter === 'all'} on:click={() => (statusFilter = 'all')}>
      All <span class="badge">{counts.total}</span>
    </button>
    {#each statuses as s}
      <button type="button" class:on={statusFilter === s} on:click={() => (statusFilter = s)}>
        <span style="text-transform:capitalize">{s}</span> <span class="badge">{counts[s]}</span>
      </button>
    {/each}
  </div>

  {#if rows.length === 0}
    <div class="card empty">
      <div class="icon-tile brass"><Icon name="shield" size={23} /></div>
      <h2>No university applications yet</h2>
      <p>Share the public application page with institutions that want to join the platform.</p>
      <a class="btn" href="/register-university">Open the application page <Icon name="arrow-right" size={16} /></a>
    </div>
  {:else if filteredRows.length === 0}
    <div class="card empty">
      <div class="icon-tile"><Icon name="filter" size={23} /></div>
      <h2>No {statusFilter} universities</h2>
      <p>Change the filter to see the rest of the applications.</p>
      <button class="btn ghost" type="button" on:click={() => (statusFilter = 'all')}>Show all</button>
    </div>
  {:else}
    <div class="card">
      <div class="card-head">
        <div>
          <h2>University applications <span class="badge">{filteredRows.length}</span></h2>
          <p class="muted small" style="margin:0">Only active universities can issue invitations or sign users in.</p>
        </div>
        <span class="icon-tile"><Icon name="database" size={21} /></span>
      </div>

      <div class="table-wrap table-cards">
        <table>
          <thead><tr><th>University</th><th>Contact</th><th>Country</th><th>Status</th><th>Applied</th><th><span class="sr-only">Actions</span></th></tr></thead>
          <tbody>
            {#each filteredRows as u}
              <tr>
                <td data-label="University">
                  <b>{u.name}</b>
                  {#if u.website}<div class="small"><a href={u.website} target="_blank" rel="noopener">{u.website}</a></div>{/if}
                </td>
                <td data-label="Contact">
                  <div>{u.contact_name || '—'}</div>
                  <div class="small muted">{u.contact_email || u.official_email || '—'}</div>
                </td>
                <td data-label="Country">{u.country || '—'}</td>
                <td data-label="Status"><span class="badge {tone(u.status)}" style="text-transform:capitalize">{u.status}</span></td>
                <td data-label="Applied">{new Date(u.created_at).toLocaleDateString()}</td>
                <td data-label="">
                  <div class="row end" style="flex-wrap:wrap">
                    {#if u.status === 'pending'}
                      <button class="btn sm" type="button" disabled={busyId === u.id} on:click={() => approve(u)}>
                        <Icon name="check" size={14} /> Approve
                      </button>
                      <button class="btn ghost sm" type="button" disabled={busyId === u.id} on:click={() => reject(u)}>
                        <Icon name="x" size={14} /> Reject
                      </button>
                    {:else if u.status === 'active'}
                      <button class="btn ghost sm" type="button" disabled={busyId === u.id} on:click={() => approve(u, true)}>
                        <Icon name="mail" size={14} /> New admin code
                      </button>
                      <button class="btn danger sm" type="button" disabled={busyId === u.id} on:click={() => suspend(u)}>
                        <Icon name="x" size={14} /> Suspend
                      </button>
                    {:else if u.status === 'suspended'}
                      <button class="btn sm" type="button" disabled={busyId === u.id} on:click={() => reactivate(u)}>
                        <Icon name="check" size={14} /> Reactivate
                      </button>
                    {:else}
                      <button class="btn ghost sm" type="button" disabled={busyId === u.id} on:click={() => approve(u)}>
                        <Icon name="check" size={14} /> Re-approve &amp; invite
                      </button>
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

{:else}
  <div class="grid c4" style="margin-bottom:1rem">
    <div class="card stat"><span class="stat-icon"><Icon name="award" size={19} /></span><span class="num">{rows.filter((u) => (u.plan || 'trial') === 'trial').length}</span><span class="lab">Trial tenants</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="check-circle" size={19} /></span><span class="num">{rows.filter((u) => u.subscription_status === 'active').length}</span><span class="lab">Active subscriptions</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="alert" size={19} /></span><span class="num">{rows.filter((u) => u.subscription_status === 'past_due').length}</span><span class="lab">Past due</span></div>
    <div class="card stat"><span class="stat-icon"><Icon name="users" size={19} /></span><span class="num">{seatsUsed}{seatsAllocated ? ' / ' + seatsAllocated : ''}</span><span class="lab">Seats used / allocated</span></div>
  </div>

  <div class="card">
    <div class="card-head">
      <div>
        <h2>Subscriptions <span class="badge">{rows.length}</span></h2>
        <p class="muted small" style="margin:0">Plan, billing state and seat limit are managed by the platform. Seat limits apply to active memberships.</p>
      </div>
      <span class="icon-tile brass"><Icon name="award" size={21} /></span>
    </div>

    <div class="table-wrap table-cards">
      <table>
        <thead><tr><th>University</th><th>Plan</th><th>Billing status</th><th>Seat limit</th><th>Usage</th><th><span class="sr-only">Actions</span></th></tr></thead>
        <tbody>
          {#each rows as u}
            {@const use = usageFor(u.id)}
            {@const over = u.seat_limit && use.active_members > u.seat_limit}
            <tr>
              <td data-label="University">
                <b>{u.name}</b>
                <div class="small muted" style="text-transform:capitalize">{u.status}</div>
              </td>
              <td data-label="Plan">
                <select aria-label={'Plan for ' + u.name} bind:value={subDrafts[u.id].plan} style="width:auto">
                  {#each plans as p}<option value={p}>{p}</option>{/each}
                </select>
              </td>
              <td data-label="Billing status">
                <select aria-label={'Subscription status for ' + u.name} bind:value={subDrafts[u.id].subscription_status} style="width:auto">
                  {#each subStatuses as s}<option value={s}>{s.replace('_', ' ')}</option>{/each}
                </select>
              </td>
              <td data-label="Seat limit">
                <input
                  type="number"
                  min="1"
                  placeholder="Unlimited"
                  aria-label={'Seat limit for ' + u.name}
                  bind:value={subDrafts[u.id].seat_limit}
                  style="width:120px"
                />
              </td>
              <td data-label="Usage">
                <span class="badge {over ? 'clay' : 'forest'}">{use.active_members}{u.seat_limit ? ' / ' + u.seat_limit : ''}</span>
                <div class="small muted" style="margin-top:.2rem">
                  {use.students} students · {use.lecturers} lecturers
                </div>
              </td>
              <td data-label="">
                <div class="row end">
                  <button class="btn sm" type="button" disabled={busyId === u.id} on:click={() => saveSubscription(u)}>
                    <Icon name="check" size={14} /> Save
                  </button>
                </div>
              </td>
            </tr>
          {:else}
            <tr><td colspan="6" class="muted">No universities yet.</td></tr>
          {/each}
        </tbody>
      </table>
    </div>
  </div>
{/if}
