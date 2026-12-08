<script>
  export let error = '';
  export let success = '';
  export let info = '';
</script>

{#if error}<div class="alert error" role="alert">{error}</div>{/if}
{#if success}<div class="alert success">{success}</div>{/if}
{#if info}<div class="alert info">{info}</div>{/if}
