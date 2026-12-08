<script>
  import { api } from '$lib/api.js';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';

  let form = {
    name: '',
    official_email: '',
    contact_name: '',
    contact_email: '',
    phone: '',
    country: '',
    website: ''
  };
  let error = '', busy = false, submitted = null;

  async function submit() {
    error = ''; busy = true;
    try {
      if (!form.name.trim()) throw new Error('Enter the university name.');
      if (!form.contact_email.trim()) throw new Error('Enter the contact e-mail address.');
      const res = await api.registerUniversity({
        p_name: form.name.trim(),
        p_official_email: form.official_email.trim() || form.contact_email.trim(),
        p_contact_name: form.contact_name.trim(),
        p_contact_email: form.contact_email.trim(),
        p_phone: form.phone.trim(),
        p_country: form.country.trim(),
        p_website: form.website.trim()
      });
      submitted = res;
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
      <span class="eyebrow" style="color:#d9c49a">Bring your institution on board</span>
      <h2>One platform. Your university, isolated.</h2>
      <p>
        Each university gets its own academic structure, lecturers, students, courses and records.
        Applications are reviewed before a tenant is activated, so only verified institutions can issue invitations.
      </p>
      <ul class="auth-points">
        <li><Icon name="check" size={17} /> Tenant-isolated data enforced by row level security</li>
        <li><Icon name="check" size={17} /> Invitation-only lecturer and student onboarding</li>
        <li><Icon name="check" size={17} /> Your own departments, courses and analytics</li>
      </ul>
    </div>

    <p class="small" style="color:#9fae9b;margin:0">Manual approval protects the integrity of the platform.</p>
  </aside>

  <main class="auth-main">
    <div class="auth-card">
      <a class="btn ghost sm" href="/" style="margin-bottom:1.4rem">
        <Icon name="arrow-left" size={15} /> Back to home
      </a>

      {#if submitted}
        <span class="eyebrow">Application received</span>
        <h1>Thank you.</h1>
        <p class="muted">
          <b>{form.name}</b> has been added to the platform review queue. The platform administrator will
          review the application and, if approved, send an administrator invitation to
          <b>{form.contact_email}</b>.
        </p>
        <div class="card" style="background:var(--paper-2);box-shadow:none;margin-bottom:1rem">
          <b>Application reference</b>
          <p class="muted small" style="margin:.25rem 0 0;font-family:ui-monospace,monospace">{submitted}</p>
          <p class="muted small" style="margin:.35rem 0 0">Keep this reference for any follow-up.</p>
        </div>
        <a class="btn block lg" href="/">Return to the homepage <Icon name="arrow-right" size={17} /></a>
      {:else}
        <span class="eyebrow">University application</span>
        <h1>Register your university.</h1>
        <p class="muted" style="margin-bottom:1.2rem">
          Tell us about your institution. Once approved, the first administrator receives an invitation
          to configure departments, courses and staff.
        </p>

        <Alert {error} />

        <form on:submit|preventDefault={submit}>
          <div class="field">
            <label for="un">University name</label>
            <input id="un" bind:value={form.name} placeholder="e.g. University of Ibadan" required />
          </div>

          <div class="form-grid" style="margin-bottom:.95rem">
            <div>
              <label for="oe">Official e-mail</label>
              <input id="oe" type="email" bind:value={form.official_email} placeholder="registry@university.edu" />
            </div>
            <div>
              <label for="cn">Contact person</label>
              <input id="cn" bind:value={form.contact_name} placeholder="Full name" />
            </div>
          </div>

          <div class="form-grid" style="margin-bottom:.95rem">
            <div>
              <label for="ce">Contact e-mail</label>
              <input id="ce" type="email" bind:value={form.contact_email} placeholder="you@university.edu" required />
            </div>
            <div>
              <label for="ph">Phone number</label>
              <input id="ph" bind:value={form.phone} placeholder="+234 …" autocomplete="tel" />
            </div>
          </div>

          <div class="form-grid" style="margin-bottom:1rem">
            <div>
              <label for="co">Country</label>
              <input id="co" bind:value={form.country} placeholder="Nigeria" autocomplete="country-name" />
            </div>
            <div>
              <label for="wb">Website (optional)</label>
              <input id="wb" type="url" bind:value={form.website} placeholder="https://university.edu" />
            </div>
          </div>

          <button class="btn block lg" disabled={busy} type="submit">
            {#if busy}
              <span class="spinner sm"></span> Submitting application…
            {:else}
              Submit application <Icon name="arrow-right" size={17} />
            {/if}
          </button>
        </form>

        <p class="auth-foot">
          Already have an account? <a href="/login">Sign in</a> ·
          Student? <a href="/register/student">Register</a>
        </p>
      {/if}
    </div>
  </main>
</div>
