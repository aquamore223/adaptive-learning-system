<script>
  import { profile } from '$lib/auth.js';
  import Landing from '$lib/pages/Landing.svelte';
  import StudentDashboard from '$lib/pages/StudentDashboard.svelte';
</script>

{#if $profile?.role === 'student'}
  <StudentDashboard />
{:else}
  <Landing />
{/if}
