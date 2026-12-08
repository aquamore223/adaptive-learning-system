<script>
  export let mastery;
  const labels = { weak: 'Weak', developing: 'Developing', mastered: 'Mastered', not_started: 'Not started' };
</script>

<span class="pill {mastery}">{labels[mastery] || mastery}</span>
