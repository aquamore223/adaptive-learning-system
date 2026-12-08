<script>
  import { onMount } from 'svelte';
  import Icon from './Icon.svelte';

  export let scrollTo = () => {};
  export let signedIn = false;

  let solid = false;
  let menuOpen = false;
  let progress = 0;

  const sections = [
    ['features', 'Features'],
    ['how', 'How it works'],
    ['roles', 'For everyone'],
    ['faq', 'FAQ']
  ];

  function onScroll() {
    const y = window.scrollY || 0;
    solid = y > 16;
    const max = document.documentElement.scrollHeight - window.innerHeight;
    progress = max > 0 ? Math.min(100, Math.max(0, (y / max) * 100)) : 0;
  }

  function go(id) {
    menuOpen = false;
    scrollTo(id);
  }

  onMount(() => {
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  });
</script>

<header class="site-nav" class:solid>
  <div class="nav-inner">
    <a class="nav-brand" href="/" aria-label="AdaptiveLearn home">
      <span class="mark"><Icon name="cap" size={20} /></span>
      AdaptiveLearn
    </a>

    <nav class="nav-links" aria-label="Landing page sections">
      {#each sections as [id, label]}
        <button type="button" on:click={() => go(id)}>{label}</button>
      {/each}
    </nav>

    <div class="nav-actions">
      {#if signedIn}
        <a class="btn sm" href="/">Open workspace <Icon name="arrow-right" size={16} /></a>
      {:else}
        <a class="btn ghost sm desktop-only" href="/login">Sign in</a>
        <a class="btn sm" href="/register/student" aria-label="Redeem an invitation">
          <span class="full">Redeem invitation</span>
          <Icon name="arrow-right" size={16} />
        </a>
      {/if}
      <button
        class="icon-btn nav-burger"
        type="button"
        aria-label={menuOpen ? 'Close menu' : 'Open menu'}
        aria-expanded={menuOpen}
        on:click={() => (menuOpen = !menuOpen)}
      >
        <Icon name={menuOpen ? 'x' : 'menu'} size={20} />
      </button>
    </div>

    <span class="nav-progress" style="width:{progress}%" aria-hidden="true"></span>
  </div>

  {#if menuOpen}
    <div class="nav-mobile-panel">
      {#each sections as [id, label]}
        <button type="button" on:click={() => go(id)}>{label}</button>
      {/each}
      <a href="/login" on:click={() => (menuOpen = false)}>Sign in</a>
      <a href="/register/student" on:click={() => (menuOpen = false)}>Redeem invitation</a>
      <a href="/register-university" on:click={() => (menuOpen = false)}>Apply your university</a>
    </div>
  {/if}
</header>
