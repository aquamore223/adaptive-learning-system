<script>
  import { onMount } from 'svelte';
  import { page } from '$app/stores';
  import { goto, afterNavigate } from '$app/navigation';
  import { configured } from '$lib/supabase.js';
  import { profile, authReady, initAuth, logout } from '$lib/auth.js';
  import Icon from '$lib/components/Icon.svelte';
  import Spinner from '$lib/components/Spinner.svelte';
  import NotificationBell from '$lib/components/NotificationBell.svelte';
  import NoAccess from '$lib/pages/NoAccess.svelte';
  import { startNotificationPolling, stopNotificationPolling } from '$lib/notifications.js';
  import '../app.css';

  let drawerOpen = false;
  let menuOpen = false;

  onMount(() => {
    if (configured) initAuth();
    else authReady.set(true);
  });

  afterNavigate(() => {
    drawerOpen = false;
    menuOpen = false;
    if (typeof window !== 'undefined') window.scrollTo({ top: 0, behavior: 'auto' });
  });

  $: path = $page.url.pathname;
  $: role = $profile?.role || null;
  // Pages that signed-in members are redirected away from.
  $: isAuthPath = path === '/login' || path === '/register' || path.startsWith('/register/');
  // Pages that stay reachable without a membership (public application flow).
  $: isPublicPath =
    path === '/' ||
    path === '/register-university' ||
    path === '/activate-university' ||
    path === '/no-access' ||
    isAuthPath;
  $: bare =
    !$profile ||
    isAuthPath ||
    path === '/no-access' ||
    path === '/register-university' ||
    path === '/activate-university';
  $: if (configured && $authReady) guard($profile, path);
  // Keep the notification bell in sync while a member is signed in.
  $: if (typeof window !== 'undefined' && configured) {
    if ($profile && $profile.role !== 'none') startNotificationPolling();
    else stopNotificationPolling();
  }

  function homeFor(pr) {
    if (!pr) return '/';
    if (pr.is_platform_admin) return '/platform';
    if (pr.role === 'university_admin') return '/admin';
    if (pr.role === 'lecturer') return '/lecturer/courses';
    if (pr.role === 'student') return '/';
    return '/no-access';
  }

  function guard(pr, p) {
    if (!pr) {
      if (!isPublicPath) goto('/login');
      return;
    }
    if (pr.role === 'none') {
      if (p !== '/no-access' && p !== '/register-university' && p !== '/activate-university' && !isAuthPath) goto('/no-access');
      return;
    }
    if (p === '/no-access') {
      goto(homeFor(pr));
      return;
    }
    if (p === '/activate-university') {
      goto(homeFor(pr));
      return;
    }
    if (isAuthPath) {
      goto(homeFor(pr));
      return;
    }
    if (p === '/') {
      if (pr.role !== 'student') goto(homeFor(pr));
      return;
    }
    if (p.startsWith('/student') && pr.role !== 'student') goto(homeFor(pr));
    if (p.startsWith('/lecturer') && !['lecturer', 'university_admin'].includes(pr.role)) goto(homeFor(pr));
    if (p.startsWith('/admin') && pr.role !== 'university_admin') goto(homeFor(pr));
    if (p.startsWith('/platform') && !pr.is_platform_admin) goto(homeFor(pr));
  }

  const nav = {
    student: [
      { href: '/', label: 'Dashboard', icon: 'home', group: 'Learning' },
      { href: '/student/courses', label: 'My courses', icon: 'book-open', group: 'Learning' },
      { href: '/student/assessments', label: 'Assessments', icon: 'clock', group: 'Learning' },
      { href: '/student/challenge', label: 'Daily challenge', icon: 'zap', group: 'Learning' },
      { href: '/student/performance', label: 'Performance', icon: 'bar-chart', group: 'Learning' }
    ],
    lecturer: [
      { href: '/lecturer/courses', label: 'Courses & topics', icon: 'layers', group: 'Teaching' },
      { href: '/lecturer/questions', label: 'Question bank', icon: 'file-text', group: 'Teaching' },
      { href: '/lecturer/assessments', label: 'Assessments', icon: 'clock', group: 'Teaching' },
      { href: '/lecturer/analytics', label: 'Cohort analytics', icon: 'line-chart', group: 'Insight' }
    ],
    university_admin: [
      { href: '/admin?tab=overview', label: 'Overview', icon: 'grid', group: 'University' },
      { href: '/admin?tab=invitations', label: 'Invitations', icon: 'mail', group: 'University' },
      { href: '/admin?tab=members', label: 'Members', icon: 'users', group: 'University' },
      { href: '/admin?tab=structure', label: 'Academic structure', icon: 'layers', group: 'University' },
      { href: '/admin?tab=sessions', label: 'Sessions', icon: 'calendar', group: 'University' },
      { href: '/admin?tab=courses', label: 'Courses', icon: 'book-open', group: 'University' },
      { href: '/admin?tab=reports', label: 'Reports', icon: 'bar-chart', group: 'Insight' },
      { href: '/lecturer/courses', label: 'Teaching workspace', icon: 'grid', group: 'Teaching' },
      { href: '/lecturer/assessments', label: 'Assessments', icon: 'clock', group: 'Teaching' },
      { href: '/lecturer/analytics', label: 'Cohort analytics', icon: 'line-chart', group: 'Insight' }
    ],
    platform_admin: [
      { href: '/platform', label: 'Universities', icon: 'shield', group: 'Platform' }
    ]
  };

  const ROLE_LABEL = {
    student: 'Student',
    lecturer: 'Lecturer',
    university_admin: 'University admin',
    platform_admin: 'Platform admin',
    none: 'No membership'
  };

  $: baseItems = nav[role] || [];
  $: platformItems = $profile?.is_platform_admin
    ? [{ href: '/platform', label: 'Platform control', icon: 'shield', group: 'Platform' }]
    : [];
  $: items = role === 'platform_admin' ? platformItems : [...baseItems, ...platformItems];
  $: current =
    items.find((n) => {
      const [p, q] = n.href.split('?');
      if (q) return path === p && $page.url.search === '?' + q;
      return n.href === '/' ? path === '/' : path.startsWith(n.href);
    }) ||
    // /admin without a tab renders Overview, so highlight it there too.
    (path === '/admin' && !$page.url.searchParams.get('tab')
      ? items.find((n) => n.href === '/admin?tab=overview')
      : null);
  $: pageTitle = path === '/' && role === 'student' ? 'Dashboard' : current ? current.label : 'Page not found';
  $: groups = [...new Set(items.map((n) => n.group))];
  $: initials = (($profile?.full_name || $profile?.email || '?')
    .trim()
    .split(/\s+/)
    .map((w) => w[0])
    .slice(0, 2)
    .join('')
    .toUpperCase());

  const titles = {
    '/': 'AdaptiveLearn — Adaptive Learning for Universities',
    '/login': 'Sign in · AdaptiveLearn',
    '/register': 'Create account · AdaptiveLearn',
    '/register/student': 'Student registration · AdaptiveLearn',
    '/register/lecturer': 'Staff registration · AdaptiveLearn',
    '/register-university': 'Register your university · AdaptiveLearn',
    '/activate-university': 'Activate your university · AdaptiveLearn',
    '/student/courses': 'My courses · AdaptiveLearn',
    '/student/assessments': 'Assessments · AdaptiveLearn',
    '/student/challenge': 'Daily challenge · AdaptiveLearn',
    '/student/performance': 'My performance · AdaptiveLearn',
    '/lecturer/courses': 'Courses & topics · AdaptiveLearn',
    '/lecturer/questions': 'Question bank · AdaptiveLearn',
    '/lecturer/assessments': 'Timed assessments · AdaptiveLearn',
    '/lecturer/analytics': 'Cohort analytics · AdaptiveLearn',
    '/admin': 'University administration · AdaptiveLearn',
    '/platform': 'Platform control · AdaptiveLearn',
    '/notifications': 'Notifications · AdaptiveLearn',
    '/no-access': 'No university access · AdaptiveLearn'
  };

  $: if (typeof document !== 'undefined') {
    document.title =
      role === 'student' && path === '/'
        ? 'Dashboard · AdaptiveLearn'
        : titles[path] || (current ? current.label + ' · AdaptiveLearn' : 'AdaptiveLearn');
  }

  async function signOut() {
    menuOpen = false;
    drawerOpen = false;
    stopNotificationPolling();
    await logout();
    goto('/');
  }
</script>

{#if !configured}
  <div class="boot">
    <div class="card pad-lg config-card stack">
      <div class="icon-tile brass"><Icon name="settings" size={24} /></div>
      <h1>Supabase is not connected yet</h1>
      {#if import.meta.env.PROD}
        <p class="muted">This deployment is missing its Supabase environment variables. In Vercel open <b>Project → Settings → Environment Variables</b>, add both values for Production and Preview, then redeploy.</p>
        <ol class="config-steps">
          <li>Add <code>VITE_SUPABASE_URL</code> with your project URL.</li>
          <li>Add <code>VITE_SUPABASE_ANON_KEY</code> with your anon / publishable key.</li>
          <li>Redeploy the project — Vite bakes these values in at build time.</li>
        </ol>
        <p class="muted small" style="margin:0">Use the publishable / anon key only. Never add the service-role secret.</p>
      {:else}
        <p class="muted">The app could not find your Supabase keys. Add them to a local <b>.env</b> file:</p>
        <ol class="config-steps">
          <li>Copy <b>.env.example</b> to a new file named <b>.env</b>.</li>
          <li>Paste your <b>Project URL</b> and <b>anon / publishable key</b> into it.</li>
          <li>Stop the app and run <code>npm run dev</code> again.</li>
        </ol>
      {/if}
    </div>
  </div>
{:else if !$authReady}
  <div class="boot">
    <div class="boot-mark"><Icon name="cap" size={28} /></div>
    <Spinner />
    <p class="muted small">Preparing your workspace…</p>
  </div>
{:else if bare}
  {#if $profile && isAuthPath}
    <div class="boot"><Spinner /><p class="muted small">Redirecting…</p></div>
  {:else}
    <slot />
  {/if}
{:else if !$profile}
  <div class="boot"><Spinner /><p class="muted small">Redirecting…</p></div>
{:else if role === 'none'}
  <NoAccess />
{:else}
  <a class="skip-link" href="#main-content">Skip to content</a>

  <div class="app-shell">
    <button
      class="drawer-scrim"
      class:show={drawerOpen}
      type="button"
      aria-label="Close navigation"
      on:click={() => (drawerOpen = false)}
    ></button>

    <aside class="sidebar" class:open={drawerOpen} aria-label="Primary navigation">
      <a class="brand" href={homeFor($profile)} on:click={() => (drawerOpen = false)}>
        <span class="mark"><Icon name="cap" size={20} /></span>
        <span>
          AdaptiveLearn
          <small>{$profile.university_name || ROLE_LABEL[role]}</small>
        </span>
      </a>

      <nav class="side-nav">
        {#each groups as group}
          <div class="side-label">{group}</div>
          {#each items.filter((n) => n.group === group) as item}
            <a
              class="side-link"
              class:active={current?.href === item.href}
              href={item.href}
              on:click={() => (drawerOpen = false)}
            >
              <Icon name={item.icon} size={18} />
              {item.label}
            </a>
          {/each}
        {/each}
      </nav>

      <div class="side-foot">
        <div class="side-user">
          <span class="avatar">{initials}</span>
          <div class="meta">
            <b>{$profile.full_name || 'Account'}</b>
            <span>{ROLE_LABEL[role]}</span>
          </div>
        </div>
        <button class="side-signout" type="button" on:click={signOut}>
          <Icon name="log-out" size={17} /> Sign out
        </button>
      </div>
    </aside>

    <div class="app-main">
      <header class="app-topbar">
        <button class="icon-btn menu-btn" type="button" aria-label="Open navigation" on:click={() => (drawerOpen = true)}>
          <Icon name="menu" size={20} />
        </button>
        <div class="crumb">
          <Icon name={current?.icon || 'grid'} size={16} />
          <b>{pageTitle}</b>
        </div>

        <div class="topbar-actions">
          <NotificationBell />
          <span class="badge forest desktop-only">{$profile.university_name || ROLE_LABEL[role]}</span>
          <div class="user-menu">
            <button
              class="user-trigger"
              type="button"
              aria-haspopup="true"
              aria-expanded={menuOpen}
              on:click={() => (menuOpen = !menuOpen)}
            >
              <span class="avatar sm">{initials}</span>
              <span class="who-name">{$profile.full_name || $profile.email}</span>
              <Icon name="chevron-down" size={15} />
            </button>

            {#if menuOpen}
              <button class="menu-scrim" type="button" aria-label="Close account menu" on:click={() => (menuOpen = false)}></button>
              <div class="menu">
                <div class="menu-head">
                  <b>{$profile.full_name || 'Account'}</b>
                  <span>{$profile.email}</span>
                  <span class="badge forest" style="margin-top:.4rem">{$profile.university_name || ROLE_LABEL[role]}</span>
                </div>
                <a href={homeFor($profile)} on:click={() => (menuOpen = false)}>
                  <Icon name="grid" size={16} /> Go to workspace
                </a>
                <a href="/notifications" on:click={() => (menuOpen = false)}>
                  <Icon name="bell" size={16} /> Notifications
                </a>
                {#if $profile.is_platform_admin}
                  <a href="/platform" on:click={() => (menuOpen = false)}>
                    <Icon name="shield" size={16} /> Platform control
                  </a>
                {/if}
                <button type="button" on:click={signOut}>
                  <Icon name="log-out" size={16} /> Sign out
                </button>
              </div>
            {/if}
          </div>
        </div>
      </header>

      <main id="main-content" class="container page">
        <slot />
      </main>
    </div>
  </div>
{/if}
