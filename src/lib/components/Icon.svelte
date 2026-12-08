<script>
  import { icons } from '$lib/icons.js';

  export let name = 'circle';
  export let size = 20;
  export let stroke = 1.7;
  export let label = '';
  export let cls = '';

  $: markup = icons[name] || '';
</script>

<svg
  class="icon {cls}"
  width={size}
  height={size}
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width={stroke}
  stroke-linecap="round"
  stroke-linejoin="round"
  aria-hidden={label ? undefined : 'true'}
  role={label ? 'img' : undefined}
  focusable="false"
>
  {#if label}<title>{label}</title>{/if}
  {@html markup}
</svg>
