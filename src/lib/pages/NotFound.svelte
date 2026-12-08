<script>
  import Icon from '$lib/components/Icon.svelte';

  export let role = 'student';
  export let message = '';

  $: admin = ['admin', 'university_admin', 'platform_admin'].includes(role);
  $: home = role === 'platform_admin' ? '/platform' : admin ? '/admin' : role === 'lecturer' ? '/lecturer/courses' : '/';
  $: label = role === 'platform_admin' ? 'Platform control' : admin ? 'Administration' : role === 'lecturer' ? 'Courses & topics' : 'Dashboard';
</script>

<div class="card empty" style="max-width:640px;margin:2rem auto">
  <div class="icon-tile clay"><Icon name="compass" size={24} /></div>
  <h1>Page not found</h1>
  <p>{message || 'The page you asked for does not exist, or your role does not have access to it.'}</p>
  <a class="btn" href={home}><Icon name="arrow-left" size={16} /> Back to {label}</a>
</div>
