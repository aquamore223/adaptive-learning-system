<script>
  import { goto } from '$app/navigation';
  import { profile, logout, redeemInvitation } from '$lib/auth.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let code = '', busy = false, error = '', success = '';

  async function redeem() {
    error = ''; success = ''; busy = true;
    try {
      if (!code.trim()) throw new Error('Enter your invitation code.');
      const result = await redeemInvitation(code.trim());
      success = `You joined ${result.university_name} as a ${String(result.role).replace(/_/g, ' ')}.`;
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
          <input
            id="redeem-code"
            bind:value={code}
            placeholder="STU-XXXX-XXXX-XXXX or LEC-XXXX-XXXX-XXXX"
            autocomplete="one-time-code"
            spellcheck="false"
            style="font-family:ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.08em;text-transform:uppercase"
            required
          />
        </div>
        <button class="btn" disabled={busy} type="submit">
          {#if busy}<span class="spinner sm"></span> Redeeming…{:else}<Icon name="check" size={16} /> Redeem invitation{/if}
        </button>
      </form>
    </div>

    <div class="card" style="background:var(--paper-2);box-shadow:none">
      <b>What to do next</b>
      <ol class="muted small" style="margin:.5rem 0 0;padding-left:1.1rem;line-height:1.7">
        <li>Ask your university administrator for an invitation code.</li>
        <li>Enter the code above, or sign out and register again with the same e-mail.</li>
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
