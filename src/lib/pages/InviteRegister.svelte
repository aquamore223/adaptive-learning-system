<script>
  import { goto } from '$app/navigation';
  import { signUp, redeemInvitation } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  export let kind = 'student';

  const copy = {
    student: {
      eyebrow: 'Student registration',
      title: 'Join your university.',
      lead: 'Use the one-time invitation code issued by your university administrator. It links your account to the correct institution and department.',
      code: 'Student invitation code',
      hint: 'Looks like STU-XXXX-XXXX-XXXX. Ask your university administrator if you do not have one.',
      aside: 'Students join with a university-issued invitation. You then enrol only in courses that a lecturer has published.'
    },
    lecturer: {
      eyebrow: 'Staff registration',
      title: 'Join your university as staff.',
      lead: 'Lecturer and university administrator accounts are invitation-only. Use the single-use code issued by your institution.',
      code: 'Staff invitation code',
      hint: 'Looks like LEC-XXXX-XXXX-XXXX or ADM-XXXX-XXXX-XXXX. Codes expire.',
      aside: 'Lecturers receive an invitation from their university administrator, then create courses, topics and questions for their own students.'
    }
  };
  $: text = copy[kind] || copy.student;

  let full_name = '', matric_no = '', email = '', password = '', code = '';
  let error = '', success = '', busy = false, showPw = false;
  let done = null;

  async function submit() {
    error = ''; success = ''; busy = true;
    try {
      if (!full_name.trim()) throw new Error('Please enter your full name.');
      if (password.length < 6) throw new Error('Password must be at least 6 characters.');
      if (!code.trim()) throw new Error('Enter your invitation code.');
      const res = await signUp({
        email: email.trim(),
        password,
        full_name: full_name.trim(),
        matric_no: kind === 'student' ? matric_no.trim() : '',
        level: kind === 'student' ? '300' : '',
        department_id: ''
      });
      if (!res.session) {
        success = 'Account created. Check your e-mail to confirm it, then sign in. If you land on the no-access page, enter the same invitation code there to finish joining.';
        password = '';
        busy = false;
        return;
      }
      const redeemed = await redeemInvitation(code.trim());
      done = redeemed;
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  function dashboard() {
    const role = done?.role;
    if (role === 'lecturer') goto('/lecturer/courses');
    else if (role === 'university_admin') goto('/admin');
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
        <li><Icon name="check" size={17} /> Automatically linked to the right university and department</li>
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

          {#if kind === 'student'}
            <div class="field">
              <label for="mn">Matric number</label>
              <input id="mn" bind:value={matric_no} placeholder="e.g. E049172" autocomplete="off" />
            </div>
          {/if}

          <div class="field">
            <label for="em">E-mail address</label>
            <input id="em" type="email" bind:value={email} placeholder="you@university.edu" autocomplete="email" required />
          </div>

          <div class="field">
            <label for="code">{text.code}</label>
            <input
              id="code"
              bind:value={code}
              placeholder="STU-XXXX-XXXX-XXXX"
              autocomplete="one-time-code"
              spellcheck="false"
              style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.08em;text-transform:uppercase"
              required
            />
            <div class="field-help">{text.hint}</div>
          </div>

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
