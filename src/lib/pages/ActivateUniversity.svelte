<script>
  import { goto } from '$app/navigation';
  import { api } from '$lib/api.js';
  import { profile, signIn, signUp, redeemInvitation, logout } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let full_name = '', email = '', password = '', code = '';
  let error = '', success = '', busy = false, showPw = false;
  let preview = null, checking = false;

  $: signedIn = !!$profile;

  async function checkCode() {
    error = ''; success = ''; checking = true;
    try {
      if (!code.trim()) throw new Error('Enter your university activation code.');
      const p = await api.previewInvitation(code.trim(), email.trim() || null);
      if (!p?.valid) throw new Error(p?.reason || 'That activation code is not valid.');
      if (p.role !== 'university_admin') {
        throw new Error('That code is not a university administrator activation code.');
      }
      preview = p;
      success = `Code recognised for ${p.university_name}.`;
    } catch (e) {
      preview = null;
      error = e.message;
    }
    checking = false;
  }

  async function submit() {
    error = ''; success = ''; busy = true;
    try {
      const p = preview?.valid ? preview : await (async () => {
        if (!code.trim()) throw new Error('Enter your university activation code.');
        const out = await api.previewInvitation(code.trim(), email.trim() || null);
        if (!out?.valid) throw new Error(out?.reason || 'That activation code is not valid.');
        if (out.role !== 'university_admin') throw new Error('That code is not a university administrator activation code.');
        preview = out;
        return out;
      })();

      if (!signedIn) {
        if (!full_name.trim()) throw new Error('Enter your full name.');
        if (!email.trim()) throw new Error('Enter your e-mail address.');
        if (password.length < 6) throw new Error('Password must be at least 6 characters.');
        const res = await signUp({ email: email.trim(), password, full_name: full_name.trim() });
        if (!res.session) {
          success =
            'Account created. Check your e-mail to confirm it, then sign in and open this page again with the same activation code.';
          password = '';
          busy = false;
          return;
        }
      }

      const done = await redeemInvitation(code.trim(), {
        expected_role: 'university_admin',
        full_name: full_name.trim() || undefined
      });
      success = `You now administer ${done.university_name}.`;
      setTimeout(() => goto('/admin'), 600);
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  async function signOut() {
    busy = true;
    await logout();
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
      <span class="eyebrow" style="color:#d9c49a">University activation</span>
      <h2>Turn approval into a workspace.</h2>
      <p>
        Once the platform administrator approves your institution, an activation code is issued to the
        first administrator. Redeem it here to create the university workspace and start inviting staff.
      </p>
      <ul class="auth-points">
        <li><Icon name="check" size={17} /> The code is single-use and bound to your e-mail</li>
        <li><Icon name="check" size={17} /> You become the university administrator for that tenant</li>
        <li><Icon name="check" size={17} /> Only then can staff and students be invited</li>
      </ul>
    </div>

    <p class="small" style="color:#9fae9b;margin:0">Already a member? <a class="inline-link" href="/login" style="color:#d9c49a">Sign in</a>.</p>
  </aside>

  <main class="auth-main">
    <div class="auth-card">
      <a class="btn ghost sm" href="/" style="margin-bottom:1.4rem">
        <Icon name="arrow-left" size={15} /> Back to home
      </a>

      <span class="eyebrow">Activate your university</span>
      <h1>Redeem your activation code.</h1>
      <p class="muted" style="margin-bottom:1.2rem">
        {#if signedIn}
          You are signed in as <b>{$profile.email}</b>. Enter the administrator activation code issued by the platform.
        {:else}
          Create the administrator account and enter the activation code from your approval message.
        {/if}
      </p>

      <Alert {error} {success} />

      <form on:submit|preventDefault={submit}>
        {#if !signedIn}
          <div class="field">
            <label for="fn">Full name</label>
            <input id="fn" bind:value={full_name} placeholder="e.g. Dr Ada Okafor" autocomplete="name" required />
          </div>
          <div class="field">
            <label for="em">E-mail address</label>
            <input id="em" type="email" bind:value={email} placeholder="you@university.edu" autocomplete="email" required />
          </div>
        {:else}
          <input type="hidden" bind:value={email} />
        {/if}

        <div class="field">
          <label for="code">Activation code</label>
          <div class="row" style="gap:.5rem;flex-wrap:nowrap">
            <input
              id="code"
              bind:value={code}
              on:input={() => { preview = null; }}
              placeholder="ADM-XXXX-XXXX-XXXX"
              autocomplete="one-time-code"
              spellcheck="false"
              style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.08em;text-transform:uppercase;flex:1"
              required
            />
            <button class="btn ghost" type="button" disabled={checking || !code.trim()} on:click={checkCode}>
              {#if checking}<span class="spinner sm"></span>{:else}<Icon name="search" size={16} />{/if} Check
            </button>
          </div>
          {#if preview?.valid}
            <div class="field-help">This code activates <b>{preview.university_name}</b>.</div>
          {:else}
            <div class="field-help">Ask the platform administrator to reissue the code if it has expired.</div>
          {/if}
        </div>

        {#if !signedIn}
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
        {/if}

        <button class="btn block lg" disabled={busy} type="submit">
          {#if busy}
            <span class="spinner sm"></span> Activating…
          {:else}
            Activate university <Icon name="arrow-right" size={17} />
          {/if}
        </button>
      </form>

      <p class="auth-foot">
        {#if signedIn}
          Wrong account? <button class="btn-link" type="button" on:click={signOut}>Sign out</button>
        {:else}
          Already activated? <a href="/login">Sign in</a> · University not on AdaptiveLearn? <a href="/register-university">Apply</a>
        {/if}
      </p>
    </div>
  </main>
</div>
