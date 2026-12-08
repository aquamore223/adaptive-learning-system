<script>
  import { goto } from '$app/navigation';
  import { api } from '$lib/api.js';
  import { signUp, redeemInvitation } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  export let kind = 'student';

  const copy = {
    student: {
      eyebrow: 'Student registration',
      title: 'Join your university.',
      lead: 'Use the one-time invitation code issued by your university administrator. It links your account to the correct institution, programme and level.',
      code: 'Student invitation code',
      hint: 'Looks like STU-XXXX-XXXX-XXXX. Codes are single-use and expire.',
      aside: 'Students join with a university-issued invitation, then enrol only in published courses that match their programme and level.'
    },
    lecturer: {
      eyebrow: 'Staff registration',
      title: 'Join your university as staff.',
      lead: 'Lecturer and university administrator accounts are invitation-only. Use the single-use code issued by your institution.',
      code: 'Staff invitation code',
      hint: 'Looks like LEC-XXXX-XXXX-XXXX. Codes expire. Administrator codes use the activation page.',
      aside: 'Lecturers receive an invitation from their university administrator, then create courses, lessons and questions for their own students.'
    }
  };
  $: text = copy[kind] || copy.student;
  $: isStaff = kind === 'lecturer';

  const levels = [100, 200, 300, 400, 500];

  let full_name = '', matric_no = '', staff_id = '', email = '', password = '', code = '';
  let department_id = '', programme_id = '', level = '';
  let preview = null, checking = false;
  let error = '', success = '', busy = false, showPw = false;
  let done = null;

  // Try the code before creating an account. This catches wrong-role links,
  // revoked codes and e-mail binding mistakes early, and lets us pre-fill the
  // department / programme / level the administrator chose.
  async function loadPreview() {
    if (!code.trim()) throw new Error('Enter your invitation code.');
    checking = true;
    try {
      const p = await api.previewInvitation(code.trim(), email.trim() || null);
      if (!p?.valid) throw new Error(p?.reason || 'That invitation code is not valid.');
      if (p.role !== kind) {
        const label = String(p.role).replace(/_/g, ' ');
        throw new Error(`That is a ${label} code. Use the matching registration page.`);
      }
      preview = p;
      if (p.department_id) department_id = p.department_id;
      if (p.programme_id) programme_id = p.programme_id;
      if (p.level) level = p.level;
      return p;
    } finally {
      checking = false;
    }
  }

  async function checkCode() {
    error = ''; success = '';
    try {
      const p = await loadPreview();
      success = `Code recognised for ${p.university_name}.`;
    } catch (e) {
      preview = null;
      error = e.message;
    }
  }

  async function submit() {
    error = ''; success = ''; busy = true;
    try {
      if (!full_name.trim()) throw new Error('Please enter your full name.');
      if (password.length < 6) throw new Error('Password must be at least 6 characters.');
      if (!email.trim()) throw new Error('Enter your e-mail address.');

      const p = preview?.valid ? preview : await loadPreview();
      if (p.role !== kind) throw new Error('This is not the right registration page for that code.');

      if (kind === 'student') {
        if (!matric_no.trim()) throw new Error('Enter your matriculation number.');
      } else if (!staff_id.trim()) {
        throw new Error('Enter your staff identification number.');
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
        expected_role: kind,
        full_name: full_name.trim(),
        department_id: department_id || '',
        programme_id: programme_id || '',
        level: level || ''
      };
      if (kind === 'student') details.matric_no = matric_no.trim();
      else details.staff_id = staff_id.trim();

      const res = await signUp({
        email: email.trim(),
        password,
        full_name: details.full_name,
        matric_no: details.matric_no || '',
        staff_id: details.staff_id || '',
        level: details.level,
        department_id: details.department_id,
        programme_id: details.programme_id
      });

      if (!res.session) {
        success =
          'Account created. Check your e-mail to confirm it, then sign in. If you land on the no-access page, enter the same invitation code there to finish joining.';
        password = '';
        busy = false;
        return;
      }

      done = await redeemInvitation(code.trim(), details);
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  function dashboard() {
    const role = done?.role;
    if (role === 'university_admin') goto('/admin');
    else if (role === 'lecturer') goto('/lecturer/courses');
    else goto('/');
  }
</script>

<div class="auth-shell">
  <aside class="auth-aside">
    <a class="brand" href="/" aria-label="AdaptiveLearn home">
      <span class="mark"><Icon name="cap" size={20} /></span>
      <span>AdaptiveLearn</span>
    </a>

    <div>
      <span class="eyebrow" style="color:#d9c49a">Invitation-only onboarding</span>
      <h2>Your university controls who joins.</h2>
      <p>{text.aside}</p>
      <ul class="auth-points">
        <li><Icon name="check" size={17} /> One-time codes bound to your e-mail address</li>
        <li><Icon name="check" size={17} /> Automatically linked to the right university, programme and level</li>
        <li><Icon name="check" size={17} /> Expired, used and revoked codes are rejected server-side</li>
      </ul>
    </div>

    <p class="small" style="color:#9fae9b;margin:0">SvelteKit + Supabase · Multi-university SaaS</p>
  </aside>

  <main class="auth-main">
    <div class="auth-card">
      <a class="btn ghost sm" href="/" style="margin-bottom:1.4rem">
        <Icon name="arrow-left" size={15} /> Back to home
      </a>

      {#if done}
        <span class="eyebrow">Welcome aboard</span>
        <h1>You are in.</h1>
        <p class="muted">Your account is now linked to <b>{done.university_name}</b> as a <b>{String(done.role).replace('_', ' ')}</b>.</p>
        <div class="card" style="background:var(--forest-soft);box-shadow:none;margin-bottom:1rem">
          <b>{done.university_name}</b>
          <p class="muted small" style="margin:.25rem 0 0">The invitation has been marked as used. Keep your password safe.</p>
        </div>
        <button class="btn block lg" type="button" on:click={dashboard}>
          Go to my workspace <Icon name="arrow-right" size={17} />
        </button>
      {:else}
        <span class="eyebrow">{text.eyebrow}</span>
        <h1>{text.title}</h1>
        <p class="muted" style="margin-bottom:1.2rem">{text.lead}</p>

        <Alert {error} {success} />

        <form on:submit|preventDefault={submit}>
          <div class="field">
            <label for="fn">Full name</label>
            <input id="fn" bind:value={full_name} placeholder="e.g. Ada Okafor" autocomplete="name" required />
          </div>

          <div class="form-grid" style="margin-bottom:.2rem">
            {#if isStaff}
              <div class="field">
                <label for="sid">Staff ID</label>
                <input id="sid" bind:value={staff_id} placeholder="e.g. STAFF-0042" autocomplete="off" required />
              </div>
            {:else}
              <div class="field">
                <label for="mn">Matric number</label>
                <input id="mn" bind:value={matric_no} placeholder="e.g. E049172" autocomplete="off" required />
              </div>
            {/if}
            <div class="field">
              <label for="em">E-mail address</label>
              <input id="em" type="email" bind:value={email} placeholder="you@university.edu" autocomplete="email" required />
            </div>
          </div>

          <div class="field">
            <label for="code">{text.code}</label>
            <div class="row" style="gap:.5rem;flex-wrap:nowrap">
              <input
                id="code"
                bind:value={code}
                on:input={() => { preview = null; }}
                placeholder={isStaff ? 'LEC-XXXX-XXXX-XXXX' : 'STU-XXXX-XXXX-XXXX'}
                autocomplete="one-time-code"
                spellcheck="false"
                style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.08em;text-transform:uppercase;flex:1"
                required
              />
              <button class="btn ghost" type="button" disabled={checking || !code.trim()} on:click={checkCode}>
                {#if checking}<span class="spinner sm"></span>{:else}<Icon name="search" size={16} />{/if} Check
              </button>
            </div>
            <div class="field-help">{text.hint}</div>
          </div>

          {#if preview?.valid}
            <div class="card flat tint" style="padding:1rem;margin-bottom:.95rem">
              <div class="row between">
                <b>{preview.university_name}</b>
                <span class="badge forest" style="text-transform:capitalize">{String(preview.role).replace('_', ' ')}</span>
              </div>
              {#if preview.course_code}
                <p class="muted small" style="margin:.35rem 0 0">Linked course: <b>{preview.course_code}</b></p>
              {/if}
              <p class="muted small" style="margin:.2rem 0 0">
                {#if preview.department_id || preview.programme_id || preview.level}
                  Your administrator has fixed some details for this invitation.
                {:else}
                  Choose your department, programme and level below.
                {/if}
              </p>
            </div>

            <div class="form-grid" style="margin-bottom:.2rem">
              <div class="field">
                <label for="dept">Department</label>
                <select id="dept" bind:value={department_id} disabled={!!preview.department_id}>
                  <option value="">Select department</option>
                  {#each preview.departments || [] as d}<option value={d.id}>{d.name}</option>{/each}
                </select>
              </div>
              <div class="field">
                <label for="prog">Programme</label>
                <select id="prog" bind:value={programme_id} disabled={!!preview.programme_id}>
                  <option value="">Select programme</option>
                  {#each preview.programmes || [] as p}<option value={p.id}>{p.name}</option>{/each}
                </select>
              </div>
              <div class="field">
                <label for="lvl">Level</label>
                <select id="lvl" bind:value={level} disabled={!!preview.level}>
                  <option value="">Select level</option>
                  {#each levels as l}<option value={l}>{l} level</option>{/each}
                </select>
              </div>
            </div>
          {:else if code.trim()}
            <p class="field-help" style="margin-bottom:.95rem">
              <button class="btn-link" type="button" on:click={checkCode}>Check this code</button> to confirm your university and details.
            </p>
          {/if}

          <div class="field">
            <label for="pw">Password</label>
            <div class="input-wrap">
              <input
                id="pw"
                type={showPw ? 'text' : 'password'}
                bind:value={password}
                placeholder="At least 6 characters"
                autocomplete="new-password"
                required
              />
              <button class="eye" type="button" aria-label={showPw ? 'Hide password' : 'Show password'} on:click={() => (showPw = !showPw)}>
                <Icon name={showPw ? 'eye-off' : 'eye'} size={17} />
              </button>
            </div>
          </div>

          <button class="btn block lg" disabled={busy} type="submit">
            {#if busy}
              <span class="spinner sm"></span> Creating your account…
            {:else}
              Create account <Icon name="arrow-right" size={17} />
            {/if}
          </button>
        </form>

        <p class="auth-foot">
          Already registered? <a href="/login">Sign in</a> ·
          {#if kind === 'student'}Staff? <a href="/register/lecturer">Staff registration</a>{:else}Student? <a href="/register/student">Student registration</a>{/if}
        </p>
      {/if}
    </div>
  </main>
</div>
