<script>
  import { page } from '$app/stores';
  import NotFound from '$lib/pages/NotFound.svelte';
  import { profile } from '$lib/auth.js';
</script>

<NotFound role={$profile?.role || 'student'} message={$page.error?.message} />
