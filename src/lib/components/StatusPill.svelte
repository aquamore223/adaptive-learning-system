<script>
  import { STATUS_LABEL } from '$lib/logic.js';
  export let status;
</script>

<span class="pill {status}">{STATUS_LABEL[status] || status}</span>
