<script>
  import Icon from './Icon.svelte';

  export let items = [];
  let open = 0;

  function toggle(i) {
    open = open === i ? -1 : i;
  }
</script>

<div class="faq-list">
  {#each items as item, i}
    <div class="acc" class:open={open === i}>
      <button
        class="acc-btn"
        type="button"
        aria-expanded={open === i}
        aria-controls={'faq-panel-' + i}
        on:click={() => toggle(i)}
      >
        <span>{item.q}</span>
        <Icon name="chevron-down" size={18} />
      </button>
      <div class="acc-body" id={'faq-panel-' + i}>
        <div><p>{@html item.a}</p></div>
      </div>
    </div>
  {/each}
</div>
