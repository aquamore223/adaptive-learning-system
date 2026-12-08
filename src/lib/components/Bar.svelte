<script>
  export let value = null;      // 0..1 or null
  export let tone = '';         // weak | developing | mastered | not_started
  export let label = 'Progress'; // accessible name
  $: width = value === null || value === undefined ? 0 : Math.round(Number(value) * 100);
</script>

<div
  class="bar {tone}"
  role="progressbar"
  aria-label={label}
  aria-valuenow={width}
  aria-valuemin="0"
  aria-valuemax="100"
>
  <span style="width:{width}%"></span>
</div>
