<script>
  import Icon from '$lib/components/Icon.svelte';
  import MarketingNav from '$lib/components/MarketingNav.svelte';
  import Footer from '$lib/components/Footer.svelte';
  import Accordion from '$lib/components/Accordion.svelte';
  import { reveal, countUp } from '$lib/motion.js';
  import { profile } from '$lib/auth.js';

  let roleTab = 'student';
  let picked = null;

  const sample = {
    course: 'CSC 305',
    topic: 'Trees & Graphs',
    status: 'Current',
    text: 'In a binary search tree, which traversal returns the keys in ascending order?',
    options: ['Pre-order', 'In-order', 'Post-order', 'Level-order'],
    correct: 1,
    explanation: 'An in-order traversal visits the left subtree, then the node, then the right subtree. In a BST that yields keys in sorted, ascending order.'
  };

  const features = [
    {
      icon: 'target',
      title: 'Adaptive question selection',
      text: 'Every answer informs the next question. Topics you find difficult receive proportionally more practice, while mastered topics step aside.'
    },
    {
      icon: 'lock',
      title: 'Eligibility-gated topics',
      text: 'Only topics your lecturer marks Current or Taught appear in your challenges. You are never assessed on material that has not been covered.'
    },
    {
      icon: 'trending-up',
      title: 'Mastery you can see',
      text: 'Weak, Developing and Mastered bands are calculated from your 20 most recent attempts in each topic, so progress is visible and current.'
    },
    {
      icon: 'flame',
      title: 'A daily practice habit',
      text: 'A short, focused set each day, with streaks and today’s totals in view. Consistency is the single biggest predictor of improvement.'
    },
    {
      icon: 'line-chart',
      title: 'Teaching intelligence',
      text: 'Lecturers see cohort accuracy per topic and per question, including the most commonly chosen wrong answer to address in class.'
    },
    {
      icon: 'shield',
      title: 'Tenant isolation, enforced',
      text: 'Each university has its own departments, staff, students and records. Row level security stops one institution from ever reading another institution’s data.'
    }
  ];

  const steps = [
    {
      title: 'Bring your university aboard',
      text: 'Apply with your institution’s details. The platform administrator reviews the application, activates the tenant, and issues the first administrator invitation.'
    },
    {
      title: 'Join by invitation only',
      text: 'University administrators invite lecturers and students with single-use or group codes that have an expiry, usage limit and optional e-mail binding.'
    },
    {
      title: 'Practise a little, daily',
      text: 'Students enrol only in courses owned by a lecturer, answer a short adaptive set, and watch released topics move towards mastery.'
    }
  ];

  const roleData = {
    student: {
      title: 'Built for the way students actually revise.',
      text: 'No scrolling through everything at once. AdaptiveLearn starts with what you are least secure about, explains every answer, and keeps the sessions short enough to repeat daily.',
      benefits: [
        'A daily set weighted towards your weakest released topics',
        'Immediate explanations after every answer',
        'Mastery bands, streaks and recent-attempt history',
        'Only courses and topics your university has released'
      ],
      head: 'Student dashboard',
      rows: [
        { label: 'Trees & Graphs', value: '64% · Developing', pct: 64 },
        { label: 'Process Scheduling', value: '41% · Weak', pct: 41 },
        { label: 'Normalisation', value: '88% · Mastered', pct: 88 }
      ]
    },
    lecturer: {
      title: 'See exactly where the cohort is struggling.',
      text: 'Your teaching status controls what students can be asked. Analytics then show which released topics and individual questions are causing difficulty, with anonymous cohort totals — never another university’s data.',
      benefits: [
        'Control each topic’s teaching status: Not Taught, Current or Taught',
        'Build a reusable question bank with explanations',
        'Cohort accuracy per topic and per question',
        'Spot the most common wrong answer to address in class'
      ],
      head: 'Cohort analytics',
      rows: [
        { label: 'Hash Tables · 29 attempts', value: '52% accuracy', pct: 52 },
        { label: 'Trees & Graphs · 41 attempts', value: '68% accuracy', pct: 68 },
        { label: 'Deadlock · 17 attempts', value: '79% accuracy', pct: 79 }
      ]
    },
    admin: {
      title: 'Run your university, not just a course.',
      text: 'University administrators own their tenant: invite staff and students, define departments, assign courses to lecturers, and oversee every course — without ever seeing another institution’s records.',
      benefits: [
        'Invitation-only onboarding with expiry, usage limits and revocation',
        'Manage departments, courses and member roles',
        'Tenant-isolated data enforced by row level security',
        'Every course must be owned by a lecturer before students can join'
      ],
      head: 'University administration',
      rows: [
        { label: 'Computer Science', value: '14 courses', pct: 92 },
        { label: 'Software Engineering', value: '9 courses', pct: 74 },
        { label: 'Cyber Security', value: '6 courses', pct: 55 }
      ]
    },
    platform: {
      title: 'Operate the platform without reading tenant data.',
      text: 'The platform administrator reviews university applications, activates or suspends tenants, and issues the first administrator invitation. Day-to-day academic data stays inside each university, and privileged actions run through database functions rather than the browser.',
      benefits: [
        'Approve, reject, suspend or reactivate university tenants',
        'Issue the first one-time administrator invitation on approval',
        'Platform-wide counts without opening another university’s records',
        'A separate capability on top of a normal university membership'
      ],
      head: 'Platform control',
      rows: [
        { label: 'Applications · pending', value: '3 awaiting review', pct: 45 },
        { label: 'Active tenants', value: '12 universities', pct: 82 },
        { label: 'Tenants · suspended', value: '1 under review', pct: 18 }
      ]
    }
  };

  const faqs = [
    {
      q: 'What exactly is AdaptiveLearn?',
      a: 'AdaptiveLearn is an adaptive learning and assessment system for university courses. Students practise multiple-choice questions drawn only from topics their lecturer has released, and the question mix shifts towards the topics each student finds difficult. Lecturers get a question bank and cohort analytics; administrators manage the academic structure.'
    },
    {
      q: 'How do I create an account?',
      a: 'Student and staff accounts are invitation-only. Your university administrator issues a single-use or group invitation code; open <b>Redeem an invitation</b> (students) or <b>Staff registration</b> (lecturers and administrators), enter the code and your details, and your account is linked to the correct university. There is no public lecturer self-signup.'
    },
    {
      q: 'How does a university join the platform?',
      a: 'An institution submits an application with its contact details. The platform administrator reviews it and, when approved, activates the tenant and issues a one-time invitation to the first university administrator. That administrator then creates departments, courses and invitations for staff and students.'
    },
    {
      q: 'Can a student see courses from another university?',
      a: 'No. Every tenant-owned row carries a <b>university_id</b>, and PostgreSQL row level security restricts reads and writes to the signed-in user’s active university membership. Students also only see courses that a lecturer has created or been assigned to; courses without a lecturer are never exposed for enrolment.'
    },
    {
      q: 'Why can’t I see every topic in my course?',
      a: 'Topic visibility is intentional. A topic only becomes eligible for practice when a lecturer marks it <b>Current</b> or <b>Taught / Completed</b>. Topics marked <b>Not Taught</b> are hidden from students, so you are never examined on material that has not been covered in class.'
    },
    {
      q: 'How does the system choose what to ask me?',
      a: 'Each topic carries a weight based on your recent accuracy. Weak and unseen topics receive a larger weight, so they appear more often, while topics you have mastered appear less often. Selection is weighted random sampling without replacement, which keeps sessions varied without losing focus.'
    },
    {
      q: 'What do the mastery levels mean?',
      a: 'Mastery is based on your 20 most recent attempts in a topic. Below <b>60%</b> is <b>Weak</b>, between 60% and 79% is <b>Developing</b>, and <b>80% or above</b> is <b>Mastered</b>. A topic with no attempts yet is shown as <b>Not started</b>. Recent attempts matter more than old ones.'
    },
    {
      q: 'Who can see my performance?',
      a: 'You can always see your own topic accuracy and attempt history. Lecturers and university administrators can see performance inside their own institution, for the courses they manage. Cohort analytics are presented as anonymous totals and question-level statistics, not as a public leaderboard, and other universities are isolated by row level security.'
    },
    {
      q: 'Does it work on a phone or tablet?',
      a: 'Yes. The interface is designed to work from small phones upwards: navigation collapses into a drawer, tables become readable stacked cards, and touch targets are kept comfortably large. You can practise on the same account across devices.'
    },
    {
      q: 'I forgot my password. What should I do?',
      a: 'Ask your university administrator to arrange a password reset through Supabase Authentication. Self-service reset e-mails are not enabled in this project build. An administrator can only reset accounts inside their own university.'
    },
    {
      q: 'Is there a demo account I can try?',
      a: 'Demonstration student, lecturer, university administrator and platform administrator accounts exist for project assessment, but their passwords are not published on this public page. Contact the project owner for a demonstration walkthrough, or ask your university administrator for an invitation.'
    }
  ];

  function scrollToSection(id) {
    const el = document.getElementById(id);
    if (!el) return;
    const reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    el.scrollIntoView({ behavior: reduce ? 'auto' : 'smooth', block: 'start' });
  }

  const roleKeys = ['student', 'lecturer', 'admin', 'platform'];

  function onRoleKey(e) {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(e.key)) return;
    e.preventDefault();
    const i = roleKeys.indexOf(roleTab);
    const next =
      e.key === 'Home'
        ? 0
        : e.key === 'End'
          ? roleKeys.length - 1
          : roleKeys[(i + (e.key === 'ArrowRight' ? 1 : -1) + roleKeys.length) % roleKeys.length];
    roleTab = next;
    document.getElementById('role-tab-' + next)?.focus();
  }

  function answer(i) {
    if (picked !== null) return;
    picked = i;
  }

  $: active = roleData[roleTab];
</script>

<div class="landing">
  <a
    class="skip-link"
    href="#main"
    on:click|preventDefault={() => {
      const m = document.getElementById('main');
      m?.focus();
      m?.scrollIntoView();
    }}>Skip to content</a
  >
  <MarketingNav scrollTo={scrollToSection} signedIn={!!$profile} />

  <main id="main" tabindex="-1">
  <!-- ============================ hero ============================ -->
  <section class="hero">
    <div class="container hero-grid">
      <div>
        <span class="eyebrow">Multi-university adaptive learning</span>
        <h1>One platform. <em>Every</em> university.</h1>
        <p class="lede">
          AdaptiveLearn is an adaptive learning and assessment platform for universities. Each institution gets its
          own isolated workspace; students practise only the topics their lecturers have actually taught, weighted
          towards the areas they find hardest, with a clear explanation after every answer.
        </p>
        <div class="hero-actions">
          <a class="btn lg" href="/register-university">
            Apply your university <Icon name="arrow-right" size={18} />
          </a>
          <a class="btn ghost lg" href="/login">
            <Icon name="log-in" size={18} /> Sign in
          </a>
        </div>
        <p class="small muted" style="margin:-.4rem 0 1rem">
          Student or staff member with an invitation? <a class="inline-link" href="/register/student">Redeem it here</a>.
        </p>
        <div class="trust">
          <span><Icon name="check-circle" size={16} /> Tenant-isolated university data</span>
          <span><Icon name="check-circle" size={16} /> Invitation-only onboarding</span>
          <span><Icon name="check-circle" size={16} /> No questions from unreleased topics</span>
        </div>
      </div>

      <div class="hero-art" use:reveal={{ delay: 120 }}>
        <div class="mock" aria-hidden="true">
          <div class="mock-bar">
            <span class="mock-dot r"></span><span class="mock-dot y"></span><span class="mock-dot g"></span>
            <span class="small muted" style="margin-left:auto">adaptivelearn.app</span>
          </div>
          <div class="mock-body">
            <div class="mock-side">
              <span></span><span></span><span></span><span></span><span></span>
            </div>
            <div class="mock-main">
              <div class="mock-head">
                <b>Good evening, Ada</b>
                <span class="mock-pill">Student</span>
              </div>
              <div class="mock-stats">
                <div class="mock-stat"><b>82%</b><span>Accuracy</span></div>
                <div class="mock-stat"><b>7</b><span>Day streak</span></div>
                <div class="mock-stat"><b>24</b><span>Answered</span></div>
              </div>
              <div class="mock-card">
                <div class="mock-row"><span>Trees &amp; Graphs</span><span class="mock-pill">Developing</span></div>
                <div class="mock-line"><i style="width:64%"></i></div>
              </div>
              <div class="mock-card">
                <div class="mock-row"><span>Process Scheduling</span><span class="mock-pill" style="background:#f7e4de;color:#a9503f">Weak</span></div>
                <div class="mock-line"><i class="clay" style="width:41%"></i></div>
              </div>
              <div class="mock-card">
                <div class="mock-row"><span>Normalisation</span><span class="mock-pill">Mastered</span></div>
                <div class="mock-line"><i class="brass" style="width:88%"></i></div>
              </div>
            </div>
          </div>
        </div>
        <div class="mock-floating"><Icon name="zap" size={16} /> Adaptive weighting on</div>
      </div>
    </div>

    <div class="container">
      <div class="metric-strip" use:reveal={{ delay: 160 }}>
        <div class="metric"><b use:countUp={{ to: 4, duration: 800 }}>0</b><span>Distinct role types</span></div>
        <div class="metric"><b use:countUp={{ to: 20, duration: 900 }}>0</b><span>Recent attempts per mastery estimate</span></div>
        <div class="metric"><b use:countUp={{ to: 4, duration: 1000 }}>0</b><span>Mastery bands tracked per topic</span></div>
        <div class="metric"><b use:countUp={{ to: 100, duration: 1100, suffix: '%' }}>0</b><span>Eligibility-gated question pool</span></div>
      </div>
    </div>
  </section>

  <!-- ====================== problem / solution ====================== -->
  <section class="section tint">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">The problem with revision</span>
        <h2>Reading notes again is not practice.</h2>
        <p>Most students revise by re-reading. It feels productive, but it does not reveal what they can actually answer under exam conditions — or which topics need attention first.</p>
      </div>
      <div class="compare">
        <div class="compare-col bad" use:reveal={{ delay: 80 }}>
          <div class="icon-tile clay"><Icon name="x-circle" size={22} /></div>
          <h3>Last-minute cramming</h3>
          <ul>
            <li>Everything revised at the same intensity</li>
            <li>No feedback until the exam</li>
            <li>Weak topics discovered too late</li>
            <li>Long, demotivating study sessions</li>
          </ul>
        </div>
        <div class="compare-arrow" aria-hidden="true"><Icon name="arrow-right" size={22} /></div>
        <div class="compare-col good" use:reveal={{ delay: 140 }}>
          <div class="icon-tile"><Icon name="check-circle" size={22} /></div>
          <h3>Adaptive daily practice</h3>
          <ul>
            <li>Effort focused on the weakest topics</li>
            <li>An explanation immediately after each answer</li>
            <li>Mastery visible after every session</li>
            <li>Short enough to repeat every day</li>
          </ul>
        </div>
      </div>
    </div>
  </section>

  <!-- ============================ features ============================ -->
  <section class="section" id="features">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">What is inside</span>
        <h2>Everything needed for deliberate practice.</h2>
        <p>Six connected pieces that keep practice honest, relevant and useful — for students, lecturers and administrators.</p>
      </div>
      <div class="feature-grid">
        {#each features as f, i}
          <article class="feature" use:reveal={{ delay: i * 60 }}>
            <div class="icon-tile {i % 3 === 0 ? 'brass' : i % 3 === 1 ? '' : 'slate'}">
              <Icon name={f.icon} size={21} />
            </div>
            <h3>{f.title}</h3>
            <p>{f.text}</p>
          </article>
        {/each}
      </div>
    </div>
  </section>

  <!-- ============================ how it works ============================ -->
  <section class="section tint" id="how">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">How to get started</span>
        <h2>Three steps from application to practice.</h2>
        <p>Universities apply, administrators invite, and students start practising in minutes.</p>
      </div>
      <div class="steps">
        {#each steps as s, i}
          <article class="step" use:reveal={{ delay: i * 90 }}>
            <h3>{s.title}</h3>
            <p>{s.text}</p>
          </article>
        {/each}
      </div>
      <div class="row" style="justify-content:center;margin-top:1.6rem">
        <a class="btn" href="/register-university">Apply your university <Icon name="arrow-right" size={17} /></a>
        <button class="btn ghost" type="button" on:click={() => scrollToSection('sample')}>Try a sample question</button>
      </div>
    </div>
  </section>

  <!-- ============================ roles ============================ -->
  <section class="section" id="roles">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">Built for everyone involved</span>
        <h2>One platform, four focused workspaces.</h2>
        <p>Students, lecturers, university administrators and the platform operator each get a focused workspace. Access is enforced in the database, not just hidden in the interface.</p>
      </div>

      <div class="role-tabs" role="tablist" aria-label="Choose a role" tabindex="-1" on:keydown={onRoleKey}>
        {#each [['student', 'For students'], ['lecturer', 'For lecturers'], ['admin', 'For university admins'], ['platform', 'For platform admins']] as [key, label]}
          <button
            type="button"
            role="tab"
            id={'role-tab-' + key}
            aria-selected={roleTab === key}
            aria-controls="role-panel"
            tabindex={roleTab === key ? 0 : -1}
            class:on={roleTab === key}
            on:click={() => (roleTab = key)}
          >
            {label}
          </button>
        {/each}
      </div>

      <div class="role-panel" id="role-panel" role="tabpanel" aria-labelledby={'role-tab-' + roleTab} use:reveal>
        <div>
          <h3>{active.title}</h3>
          <p class="muted">{active.text}</p>
          <ul class="checklist">
            {#each active.benefits as benefit}
              <li><Icon name="check" size={17} /> {benefit}</li>
            {/each}
          </ul>
          {#if roleTab === 'platform'}
            <a class="btn ghost sm" href="/login" style="margin-top:1.2rem">
              Platform sign in <Icon name="arrow-right" size={15} />
            </a>
          {:else}
            <a class="btn ghost sm" href={roleTab === 'student' ? '/register/student' : '/register/lecturer'} style="margin-top:1.2rem">
              {roleTab === 'student' ? 'Redeem a student invitation' : 'Redeem a staff invitation'}
              <Icon name="arrow-right" size={15} />
            </a>
          {/if}
        </div>

        <div class="role-visual" aria-hidden="true">
          <div class="rv-head"><span>{active.head}</span><span>AdaptiveLearn</span></div>
          {#each active.rows as row}
            <div class="rv-card">
              <div class="row between small" style="margin-bottom:.4rem">
                <b>{row.label}</b><span>{row.value}</span>
              </div>
              <div class="bar"><span style="width:{row.pct}%"></span></div>
            </div>
          {/each}
          <div class="rv-card" style="margin-bottom:0">
            <div class="row small"><Icon name="info" size={15} /> Data shown is illustrative.</div>
          </div>
        </div>
      </div>
    </div>
  </section>

  <!-- ============================ sample question ============================ -->
  <section class="section tint" id="sample">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">Try it without signing up</span>
        <h2>Answer one question.</h2>
        <p>This is the format you will see in every daily challenge: four options, immediate feedback, and a short explanation.</p>
      </div>

      <div class="sample" use:reveal>
        <div class="sample-top">
          <div class="row">
            <span class="badge forest">{sample.course}</span>
            <span class="badge brass">{sample.topic}</span>
            <span class="badge">{sample.status}</span>
          </div>
          <span class="small muted">Sample question · 1 of 1</span>
        </div>

        <div class="q-text">{sample.text}</div>

        {#each sample.options as opt, i}
          <button
            type="button"
            class="opt"
            class:correct={picked !== null && i === sample.correct}
            class:wrong={picked === i && i !== sample.correct}
            class:selected={picked === i && i === sample.correct}
            disabled={picked !== null}
            on:click={() => answer(i)}
          >
            <span class="letter">{String.fromCharCode(65 + i)}</span>
            <span>{opt}</span>
          </button>
        {/each}

        {#if picked !== null}
          <div class="feedback {picked === sample.correct ? 'good' : 'bad'}" role="status">
            <b class="row" style="gap:.4rem">
              <Icon name={picked === sample.correct ? 'check-circle' : 'x-circle'} size={18} />
              {picked === sample.correct ? 'Correct — well reasoned.' : 'Not quite.'}
            </b>
            {#if picked !== sample.correct}
              <p style="margin:.45rem 0 0">
                The correct answer is <b>{String.fromCharCode(65 + sample.correct)}. {sample.options[sample.correct]}</b>.
              </p>
            {/if}
            <p style="margin:.45rem 0 0">{sample.explanation}</p>
          </div>
          <div class="row">
            <button class="btn ghost sm" type="button" on:click={() => (picked = null)}>
              <Icon name="refresh" size={15} /> Try again
            </button>
            <a class="btn sm" href="/register/student">Redeem an invitation <Icon name="arrow-right" size={15} /></a>
          </div>
        {:else}
          <p class="small muted" style="margin:.4rem 0 0">Choose an option to reveal the answer and explanation.</p>
        {/if}
      </div>
    </div>
  </section>

  <!-- ============================ adaptivity ============================ -->
  <section class="section">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">Under the hood</span>
        <h2>How the next question is chosen.</h2>
        <p>A transparent loop: your answer updates a mastery estimate, and that estimate changes the weight of each topic in the next set.</p>
      </div>
      <div class="adapt-flow">
        <div class="adapt-node" use:reveal={{ delay: 40 }}>
          <span class="badge">01</span>
          <h3>You answer</h3>
          <p class="muted small">Every attempt is recorded against its topic, with the selected option and whether it was correct.</p>
        </div>
        <div class="adapt-arrow" aria-hidden="true"><Icon name="arrow-right" size={20} /></div>
        <div class="adapt-node" use:reveal={{ delay: 110 }}>
          <span class="badge">02</span>
          <h3>Mastery updates</h3>
          <p class="muted small">Recent attempts in that topic are re-scored into Weak, Developing or Mastered, using a 20-attempt window.</p>
        </div>
        <div class="adapt-arrow" aria-hidden="true"><Icon name="arrow-right" size={20} /></div>
        <div class="adapt-node" use:reveal={{ delay: 180 }}>
          <span class="badge">03</span>
          <h3>The mix shifts</h3>
          <p class="muted small">Weaker and unseen topics receive a higher selection weight, so the next set spends more time where it helps.</p>
        </div>
      </div>
    </div>
  </section>

  <!-- ============================ faq ============================ -->
  <section class="section tint" id="faq">
    <div class="container">
      <div class="section-head center" use:reveal>
        <span class="eyebrow">Questions, answered</span>
        <h2>Frequently asked questions.</h2>
        <p>Everything about accounts, eligibility, mastery and access — in detail.</p>
      </div>
      <Accordion items={faqs} />
    </div>
  </section>

  <!-- ============================ final CTA ============================ -->
  <section class="section">
    <div class="container">
      <div class="cta-band" use:reveal>
        <div>
          <h2>Bring your university aboard.</h2>
          <p>Apply once, get approved, and give your staff and students an invitation-only workspace with their own courses, data and analytics.</p>
        </div>
        <div class="row">
          <a class="btn brass lg" href="/register-university">Apply your university <Icon name="arrow-right" size={17} /></a>
          <a class="btn ghost lg" href="/login" style="color:#f2eee2;border-color:rgba(255,255,255,.25)">Sign in</a>
        </div>
      </div>
    </div>
  </section>

  </main>

  <Footer scrollTo={scrollToSection} signedIn={!!$profile} />
</div>
