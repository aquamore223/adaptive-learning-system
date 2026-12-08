<script>
  import { goto } from '$app/navigation';
  import { api } from '$lib/api.js';
  import { profile, logout, redeemInvitation } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  const levels = [100, 200, 300, 400, 500];

  let code = '', busy = false, checking = false, error = '', success = '';
  let preview = null;
  let full_name = '', matric_no = '', staff_id = '';
  let department_id = '', programme_id = '', level = '';

  const roleLabel = (r) => String(r || '').replace(/_/g, ' ');

  async function check() {
    error = ''; success = '';
    if (!code.trim()) { error = 'Enter your invitation code.'; return; }
    checking = true;
    try {
      const p = await api.previewInvitation(code.trim(), $profile?.email || null);
      if (!p?.valid) throw new Error(p?.reason || 'That invitation code is not valid.');
      preview = p;
      if (p.department_id) department_id = p.department_id;
      if (p.programme_id) programme_id = p.programme_id;
      if (p.level) level = p.level;
      success = `Code recognised for ${p.university_name}.`;
    } catch (e) {
      preview = null;
      error = e.message;
    }
    checking = false;
  }

  async function redeem() {
    error = ''; success = ''; busy = true;
    try {
      const p = preview?.valid ? preview : null;
      if (!p) throw new Error('Check your invitation code first.');

      if (p.role === 'student') {
        if (!matric_no.trim()) throw new Error('Enter your matriculation number.');
      } else if (p.role === 'lecturer') {
        if (!staff_id.trim()) throw new Error('Enter your staff identification number.');
      }
      if (p.department_id && department_id !== p.department_id) {
        throw new Error('This invitation is restricted to another department.');
      }
      if (p.programme_id && programme_id !== p.programme_id) {
        throw new Error('This invitation is restricted to another programme.');
      }
      if (p.level && Number(level) !== p.level) {
        throw new Error(`This invitation is restricted to level ${p.level}.`);
      }

      const details = {
        expected_role: p.role,
        full_name: full_name.trim() || undefined,
        department_id: department_id || '',
        programme_id: programme_id || '',
        level: level || ''
      };
      if (p.role === 'student') details.matric_no = matric_no.trim();
      if (p.role === 'lecturer') details.staff_id = staff_id.trim();

      const result = await redeemInvitation(code.trim(), details);
      success = `You joined ${result.university_name} as a ${roleLabel(result.role)}.`;
      code = '';
      setTimeout(() => {
        const role = result.role;
        if (role === 'university_admin') goto('/admin');
        else if (role === 'lecturer') goto('/lecturer/courses');
        else goto('/');
      }, 700);
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  async function signOut() {
    busy = true;
    await logout();
    goto('/');
  }
</script>

<main class="boot">
  <div class="card pad-lg stack" style="max-width:620px">
    <div class="icon-tile brass"><Icon name="shield" size={24} /></div>
    <h1 style="margin:0">No university membership yet</h1>
    <p class="muted" style="margin:0">
      Your account {$profile?.email ? '(' + $profile.email + ')' : ''} is not linked to an active
      university. Lecturer and student accounts are created with an invitation issued by a university
      administrator.
    </p>

    <Alert {error} {success} />

    <div class="card" style="background:var(--paper-2);box-shadow:none">
      <b>Already have an invitation code?</b>
      <p class="muted small" style="margin:.25rem 0 .7rem">
        Enter it here to link this account to your university. Codes are single-use, may be bound to
        your e-mail address, and expire.
      </p>
      <form on:submit|preventDefault={redeem}>
        <div class="field" style="margin-bottom:.7rem">
          <label for="redeem-code">Invitation code</label>
          <div class="row" style="gap:.5rem;flex-wrap:nowrap">
            <input
              id="redeem-code"
              bind:value={code}
              on:input={() => { preview = null; }}
              placeholder="STU-XXXX-XXXX-XXXX or LEC-XXXX-XXXX-XXXX"
              autocomplete="one-time-code"
              spellcheck="false"
              style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.08em;text-transform:uppercase;flex:1"
              required
            />
            <button class="btn ghost" type="button" disabled={checking || !code.trim()} on:click={check}>
              {#if checking}<span class="spinner sm"></span>{:else}<Icon name="search" size={16} />{/if} Check
            </button>
          </div>
        </div>

        {#if preview?.valid}
          <div class="card flat tint" style="padding:1rem;margin-bottom:.8rem">
            <div class="row between">
              <b>{preview.university_name}</b>
              <span class="badge forest" style="text-transform:capitalize">{roleLabel(preview.role)}</span>
            </div>
            {#if preview.course_code}
              <p class="muted small" style="margin:.35rem 0 0">Linked course: <b>{preview.course_code}</b></p>
            {/if}
          </div>

          {#if preview.role === 'student'}
            <div class="form-grid" style="margin-bottom:.2rem">
              <div>
                <label for="r-mn">Matric number</label>
                <input id="r-mn" bind:value={matric_no} placeholder="e.g. E049172" autocomplete="off" />
              </div>
              <div>
                <label for="r-lv">Level</label>
                <select id="r-lv" bind:value={level} disabled={!!preview.level}>
                  <option value="">Select level</option>
                  {#each levels as l}<option value={l}>{l} level</option>{/each}
                </select>
              </div>
              <div>
                <label for="r-dp">Department</label>
                <select id="r-dp" bind:value={department_id} disabled={!!preview.department_id}>
                  <option value="">Select department</option>
                  {#each preview.departments || [] as d}<option value={d.id}>{d.name}</option>{/each}
                </select>
              </div>
              <div>
                <label for="r-pg">Programme</label>
                <select id="r-pg" bind:value={programme_id} disabled={!!preview.programme_id}>
                  <option value="">Select programme</option>
                  {#each preview.programmes || [] as p}<option value={p.id}>{p.name}</option>{/each}
                </select>
              </div>
            </div>
          {:else if preview.role === 'lecturer'}
            <div class="form-grid" style="margin-bottom:.2rem">
              <div>
                <label for="r-sid">Staff ID</label>
                <input id="r-sid" bind:value={staff_id} placeholder="e.g. STAFF-0042" autocomplete="off" />
              </div>
              <div>
                <label for="r-ldp">Department</label>
                <select id="r-ldp" bind:value={department_id} disabled={!!preview.department_id}>
                  <option value="">Select department</option>
                  {#each preview.departments || [] as d}<option value={d.id}>{d.name}</option>{/each}
                </select>
              </div>
            </div>
          {:else}
            <div class="field" style="margin-bottom:.2rem">
              <label for="r-fn">Full name</label>
              <input id="r-fn" bind:value={full_name} placeholder="Your name" autocomplete="name" />
            </div>
          {/if}
        {/if}

        <button class="btn" disabled={busy || !preview?.valid} type="submit">
          {#if busy}<span class="spinner sm"></span> Redeeming…{:else}<Icon name="check" size={16} /> Redeem invitation{/if}
        </button>
      </form>
    </div>

    <div class="card" style="background:var(--paper-2);box-shadow:none">
      <b>What to do next</b>
      <ol class="muted small" style="margin:.5rem 0 0;padding-left:1.1rem;line-height:1.7">
        <li>Ask your university administrator for an invitation code.</li>
        <li>Check the code above, fill in the details it asks for, then redeem.</li>
        <li>Your dashboard opens automatically once the membership is active.</li>
      </ol>
    </div>

    <div class="row" style="flex-wrap:wrap">
      <a class="btn ghost" href="/register/student"><Icon name="graduation-cap" size={16} /> Student registration</a>
      <a class="btn ghost" href="/register/lecturer"><Icon name="users" size={16} /> Staff registration</a>
      <button class="btn subtle" type="button" disabled={busy} on:click={signOut}>
        <Icon name="log-out" size={16} /> Sign out
      </button>
    </div>
    <p class="muted small" style="margin:0">
      University not on AdaptiveLearn yet? <a class="inline-link" href="/register-university">Apply to join the platform</a>.
    </p>
  </div>
</main>
