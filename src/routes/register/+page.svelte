<script>
  import { goto } from '$app/navigation';
  import { onMount } from 'svelte';
  onMount(() => goto('/register/student', { replaceState: true }));
</script>

<p class="muted">Taking you to student registration…</p>
