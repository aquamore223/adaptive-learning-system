<script>
  import Icon from './Icon.svelte';

  export let scrollTo = () => {};
  export let signedIn = false;

  function top() {
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }
</script>

<footer class="site-footer">
  <div class="container">
    <div class="footer-grid">
      <div class="footer-brand">
        <div class="brand">
          <span class="mark"><Icon name="cap" size={19} /></span>
          AdaptiveLearn
        </div>
        <p>Adaptive learning and assessment for universities — built around what each lecturer has actually taught.</p>
        <div class="footer-social">
          <a href="https://github.com" target="_blank" rel="noopener" aria-label="GitHub"><Icon name="github" size={17} /></a>
          <a href="https://www.linkedin.com" target="_blank" rel="noopener" aria-label="LinkedIn"><Icon name="linkedin" size={17} /></a>
          <a href="mailto:hello@adaptivelearn.app" aria-label="Email"><Icon name="mail" size={17} /></a>
        </div>
      </div>

      <div class="footer-col">
        <h3>Product</h3>
        <ul>
          <li><button type="button" on:click={() => scrollTo('features')}>Features</button></li>
          <li><button type="button" on:click={() => scrollTo('how')}>How it works</button></li>
          <li><button type="button" on:click={() => scrollTo('sample')}>Try a question</button></li>
          <li><button type="button" on:click={() => scrollTo('faq')}>FAQ</button></li>
        </ul>
      </div>

      <div class="footer-col">
        <h3>For students</h3>
        <ul>
          <li><a href={signedIn ? '/' : '/register/student'}>Redeem an invitation</a></li>
          <li><a href="/login">Sign in</a></li>
          <li><button type="button" on:click={() => scrollTo('roles')}>Daily challenge</button></li>
          <li><button type="button" on:click={() => scrollTo('roles')}>Performance tracking</button></li>
        </ul>
      </div>

      <div class="footer-col">
        <h3>For lecturers</h3>
        <ul>
          <li><button type="button" on:click={() => scrollTo('roles')}>Topic eligibility</button></li>
          <li><button type="button" on:click={() => scrollTo('roles')}>Question bank</button></li>
          <li><button type="button" on:click={() => scrollTo('roles')}>Cohort analytics</button></li>
          <li><a href="/login">Staff sign in</a></li>
        </ul>
      </div>

      <div class="footer-col contact">
        <h3>Contact</h3>
        <ul>
          <li><a href="mailto:hello@adaptivelearn.app">hello@adaptivelearn.app</a></li>
          <li><button type="button" on:click={() => scrollTo('faq')}>Project information</button></li>
          <li><button type="button" on:click={() => scrollTo('faq')}>Privacy &amp; access</button></li>
          <li><a href="/register-university">Apply your university</a></li>
          <li><a href="/register/lecturer">Staff registration</a></li>
        </ul>
      </div>
    </div>

    <div class="footer-bottom">
      <span>© {new Date().getFullYear()} AdaptiveLearn · Multi-university SaaS · SvelteKit &amp; Supabase</span>
      <button class="to-top" type="button" on:click={top}>
        Back to top <Icon name="arrow-up" size={15} />
      </button>
    </div>
  </div>
</footer>
