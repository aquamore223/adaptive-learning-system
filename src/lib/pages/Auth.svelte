<script>
  import { signIn } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let email = '', password = '';
  let error = '', busy = false, showPw = false;

  async function submit() {
    error = ''; busy = true;
    try {
      await signIn(email.trim(), password);
      // The root layout redirects to the correct workspace once the
      // membership and role have loaded.
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }
</script>

<div class="auth-shell">
  <aside class="auth-aside">
    <a class="brand" href="/" aria-label="AdaptiveLearn home">
      <span class="mark"><Icon name="cap" size={20} /></span>
      <span>AdaptiveLearn</span>
    </a>

    <div>
      <span class="eyebrow" style="color:#d9c49a">Multi-university adaptive learning</span>
      <h2>Practice only what you have actually been taught.</h2>
      <p>
        Sign in to your university workspace. Students practise released topics, lecturers manage course content,
        and university administrators control who joins.
      </p>
      <ul class="auth-points">
        <li><Icon name="check" size={17} /> Tenant-isolated data for every university</li>
        <li><Icon name="check" size={17} /> Questions drawn only from Current and Taught topics</li>
        <li><Icon name="check" size={17} /> Invitation-only staff and student onboarding</li>
      </ul>
    </div>

    <p class="small" style="color:#9fae9b;margin:0">SvelteKit + Supabase · Multi-university SaaS</p>
  </aside>

  <main class="auth-main">
    <div class="auth-card">
      <a class="btn ghost sm" href="/" style="margin-bottom:1.4rem">
        <Icon name="arrow-left" size={15} /> Back to home
      </a>

      <span class="eyebrow">Returning member</span>
      <h1>Welcome back.</h1>
      <p class="muted" style="margin-bottom:1.2rem">
        Sign in to continue. Your university workspace and role are detected automatically.
      </p>

      <Alert {error} />

      <form on:submit|preventDefault={submit}>
        <div class="field">
          <label for="em">E-mail address</label>
          <input id="em" type="email" bind:value={email} placeholder="you@university.edu" autocomplete="email" required />
        </div>

        <div class="field">
          <label for="pw">Password</label>
          <div class="input-wrap">
            <input
              id="pw"
              type={showPw ? 'text' : 'password'}
              bind:value={password}
              placeholder="Your password"
              autocomplete="current-password"
              required
            />
            <button
              class="eye"
              type="button"
              aria-label={showPw ? 'Hide password' : 'Show password'}
              on:click={() => (showPw = !showPw)}
            >
              <Icon name={showPw ? 'eye-off' : 'eye'} size={17} />
            </button>
          </div>
        </div>

        <button class="btn block lg" disabled={busy} type="submit">
          {#if busy}<span class="spinner sm"></span> Signing in…{:else}<Icon name="log-in" size={17} /> Sign in{/if}
        </button>
      </form>

      <p class="auth-foot">
        New student? <a href="/register/student">Redeem an invitation</a> ·
        Staff? <a href="/register/lecturer">Staff registration</a>
      </p>
      <p class="auth-foot" style="margin-top:.35rem">
        No university on AdaptiveLearn yet? <a href="/register-university">Apply to join</a>
      </p>
    </div>
  </main>
</div>
