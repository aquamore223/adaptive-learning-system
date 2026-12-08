<script>
  // Dropdown of courses. bind:value to read the chosen course id.
  export let courses = [];
  export let value = '';
  export let allowAll = false;
  export let label = 'Course';
</script>

<div class="field" style="min-width:240px;margin:0">
  <label for="course-select">{label}</label>
  <select id="course-select" bind:value on:change>
    {#if allowAll}<option value="">All my courses</option>{/if}
    {#each courses as c}
      <option value={c.id}>{c.code} - {c.title}</option>
    {/each}
  </select>
</div>
