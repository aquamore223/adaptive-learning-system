<script>
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import Alert from '$lib/components/Alert.svelte';
  import Icon from '$lib/components/Icon.svelte';
  import { relativeTime } from '$lib/logic.js';
  import {
    items,
    unread,
    loading,
    refreshNotifications,
    markRead,
    markAllRead
  } from '$lib/notifications.js';

  let filter = 'all';
  let error = '', success = '', busy = false;

  onMount(async () => {
    try {
      await refreshNotifications(100);
    } catch (e) {
      error = e.message;
    }
  });

  $: visible = filter === 'unread' ? $items.filter((n) => !n.read_at) : $items;

  const iconFor = (kind) =>
    ({
      member: 'users',
      university: 'shield',
      assessment: 'clock',
      attempt: 'file-text',
      feedback: 'mail'
    })[kind] || 'bell';

  async function readAll() {
    error = ''; success = ''; busy = true;
    try {
      await markAllRead();
      await refreshNotifications(100);
      success = 'All notifications marked as read.';
    } catch (e) {
      error = e.message;
    }
    busy = false;
  }

  async function openItem(n) {
    await markRead(n);
    if (n.link) goto(n.link);
  }
</script>

<div class="page-head">
  <div>
    <span class="eyebrow">Inbox</span>
    <h1>Notifications</h1>
    <p class="muted">Updates about your university, courses, assessments and feedback.</p>
  </div>
  {#if $unread > 0}
    <button class="btn ghost" type="button" disabled={busy} on:click={readAll}>
      <Icon name="check" size={16} /> Mark all read
    </button>
  {/if}
</div>

<Alert {error} {success} />

<div class="seg" style="margin-bottom:1rem">
  <button type="button" class:on={filter === 'all'} on:click={() => (filter = 'all')}>
    All <span class="badge">{$items.length}</span>
  </button>
  <button type="button" class:on={filter === 'unread'} on:click={() => (filter = 'unread')}>
    Unread <span class="badge">{$unread}</span>
  </button>
</div>

{#if $loading && $items.length === 0}
  <div class="card">
    <div class="skeleton title"></div>
    <div class="skeleton line"></div>
    <div class="skeleton line" style="width:70%"></div>
  </div>
{:else if visible.length === 0}
  <div class="card empty">
    <div class="icon-tile brass"><Icon name="bell" size={23} /></div>
    <h2>{filter === 'unread' ? 'You are all caught up' : 'No notifications yet'}</h2>
    <p>
      {filter === 'unread'
        ? 'New invitations, assessments and feedback will appear here.'
        : 'When your university or courses have updates, they will be listed here.'}
    </p>
  </div>
{:else}
  <div class="card">
    <div class="card-head">
      <div>
        <h2>{filter === 'unread' ? 'Unread' : 'All notifications'} <span class="badge">{visible.length}</span></h2>
        <p class="muted small" style="margin:0">Only you can see these. Opening one marks it as read.</p>
      </div>
      <span class="icon-tile"><Icon name="bell" size={21} /></span>
    </div>

    <ul class="inbox">
      {#each visible as n}
        <li class:unread={!n.read_at}>
          <button type="button" class="inbox-row" on:click={() => openItem(n)}>
            <span class="inbox-icon"><Icon name={iconFor(n.kind)} size={18} /></span>
            <span class="inbox-copy">
              <b>{n.title}</b>
              {#if n.body}<span class="inbox-body">{n.body}</span>{/if}
              <span class="inbox-time">{relativeTime(n.created_at)}</span>
            </span>
            <span class="inbox-side">
              {#if !n.read_at}<span class="badge forest">New</span>{/if}
              {#if n.link}<Icon name="chevron-right" size={16} />{/if}
            </span>
          </button>
        </li>
      {/each}
    </ul>
  </div>
{/if}

<style>
  .inbox { list-style: none; margin: 0; padding: 0; }
  .inbox li { border-top: 1px solid var(--line); }
  .inbox li:first-child { border-top: 0; }
  .inbox li.unread { background: color-mix(in srgb, var(--forest-soft) 45%, transparent); }
  .inbox-row {
    display: flex;
    align-items: flex-start;
    gap: 0.8rem;
    width: 100%;
    text-align: left;
    padding: 0.85rem 0.6rem;
    border: 0;
    background: none;
    font: inherit;
    cursor: pointer;
  }
  .inbox-row:hover { background: var(--forest-soft); }
  .inbox-icon {
    flex: none;
    display: grid;
    place-items: center;
    width: 36px;
    height: 36px;
    border-radius: 10px;
    background: var(--paper-2);
    color: var(--forest);
  }
  .inbox-copy { display: grid; gap: 0.2rem; min-width: 0; flex: 1; }
  .inbox-copy b { font-size: 0.88rem; }
  .inbox-body { font-size: 0.82rem; color: var(--ink-soft); }
  .inbox-time { font-size: 0.72rem; color: var(--muted); }
  .inbox-side { display: flex; align-items: center; gap: 0.4rem; color: var(--muted); }
</style>
