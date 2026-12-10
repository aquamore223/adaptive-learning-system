<script>
  import { goto } from '$app/navigation';
  import Icon from '$lib/components/Icon.svelte';
  import { relativeTime } from '$lib/logic.js';
  import {
    unread,
    items,
    markRead,
    markAllRead,
    refreshNotifications
  } from '$lib/notifications.js';

  let open = false;
  let busy = false;

  const iconFor = (kind) =>
    ({
      member: 'users',
      university: 'shield',
      assessment: 'clock',
      attempt: 'file-text',
      feedback: 'mail'
    })[kind] || 'bell';

  async function openPanel() {
    open = !open;
    if (open) await refreshNotifications(12);
  }

  async function openItem(n) {
    open = false;
    await markRead(n);
    if (n.link) goto(n.link);
  }

  async function readAll() {
    busy = true;
    await markAllRead();
    busy = false;
  }
</script>

<div class="notif-wrap">
  <button
    class="icon-btn bell-btn"
    type="button"
    aria-label={$unread > 0 ? `Notifications, ${$unread} unread` : 'Notifications'}
    aria-expanded={open}
    on:click={openPanel}
  >
    <Icon name="bell" size={19} />
    {#if $unread > 0}
      <span class="bell-count" aria-hidden="true">{$unread > 9 ? '9+' : $unread}</span>
    {/if}
  </button>

  {#if open}
    <button class="notif-scrim" type="button" aria-label="Close notifications" on:click={() => (open = false)}></button>
    <div class="notif-panel" role="region" aria-label="Notifications">
      <div class="notif-head">
        <b>Notifications</b>
        {#if $unread > 0}
          <button class="link-btn" type="button" disabled={busy} on:click={readAll}>Mark all read</button>
        {/if}
      </div>

      {#if $items.length === 0}
        <div class="notif-empty">
          <Icon name="bell" size={22} />
          <p>Nothing yet. Updates about your university, courses and assessments appear here.</p>
        </div>
      {:else}
        <ul class="notif-list">
          {#each $items as n}
            <li class:unread={!n.read_at}>
              <button type="button" class="notif-row" on:click={() => openItem(n)}>
                <span class="notif-icon"><Icon name={iconFor(n.kind)} size={16} /></span>
                <span class="notif-copy">
                  <b>{n.title}</b>
                  {#if n.body}<span class="notif-body">{n.body}</span>{/if}
                  <span class="notif-time">{relativeTime(n.created_at)}</span>
                </span>
                {#if !n.read_at}<span class="unread-dot" aria-label="Unread"></span>{/if}
              </button>
            </li>
          {/each}
        </ul>
      {/if}

      <a class="notif-foot" href="/notifications" on:click={() => (open = false)}>
        View all notifications <Icon name="arrow-right" size={15} />
      </a>
    </div>
  {/if}
</div>

<style>
  .notif-wrap { position: relative; }
  .bell-btn { position: relative; }
  .bell-count {
    position: absolute;
    top: -5px;
    right: -5px;
    min-width: 17px;
    height: 17px;
    padding: 0 4px;
    border-radius: 999px;
    background: var(--clay);
    color: #fff;
    font-size: 0.62rem;
    font-weight: 800;
    line-height: 17px;
    text-align: center;
    border: 2px solid var(--surface);
  }
  .notif-scrim {
    position: fixed;
    inset: 0;
    z-index: 45;
    padding: 0;
    border: 0;
    background: transparent;
    cursor: default;
  }
  .notif-panel {
    position: absolute;
    right: 0;
    top: calc(100% + 0.5rem);
    width: min(350px, calc(100vw - 1.5rem));
    background: var(--surface);
    border: 1px solid var(--line);
    border-radius: 14px;
    box-shadow: var(--shadow-lift);
    z-index: 50;
    overflow: hidden;
    animation: pop-in var(--dur-2) var(--ease);
  }
  .notif-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.5rem;
    padding: 0.75rem 0.9rem;
    border-bottom: 1px solid var(--line);
  }
  .notif-head b { font-size: 0.86rem; }
  .link-btn {
    border: 0;
    background: none;
    font: inherit;
    font-size: 0.74rem;
    font-weight: 800;
    color: var(--forest);
    cursor: pointer;
    padding: 0.2rem;
    border-radius: 6px;
  }
  .link-btn:hover { text-decoration: underline; }
  .link-btn:disabled { opacity: 0.5; cursor: default; }
  .notif-empty {
    display: grid;
    place-items: center;
    gap: 0.4rem;
    padding: 1.4rem 1.2rem;
    color: var(--muted);
    text-align: center;
  }
  .notif-empty p { margin: 0; font-size: 0.8rem; max-width: 26ch; }
  .notif-list { list-style: none; margin: 0; padding: 0.35rem; max-height: 360px; overflow-y: auto; }
  .notif-list li { border-radius: 9px; }
  .notif-list li.unread { background: color-mix(in srgb, var(--forest-soft) 55%, transparent); }
  .notif-row {
    display: flex;
    align-items: flex-start;
    gap: 0.6rem;
    width: 100%;
    text-align: left;
    padding: 0.6rem 0.55rem;
    border: 0;
    background: none;
    border-radius: 9px;
    font: inherit;
    cursor: pointer;
  }
  .notif-row:hover { background: var(--forest-soft); }
  .notif-icon {
    flex: none;
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 9px;
    background: var(--paper-2);
    color: var(--forest);
  }
  .notif-copy { display: grid; gap: 0.12rem; min-width: 0; }
  .notif-copy b { font-size: 0.79rem; line-height: 1.25; }
  .notif-body {
    font-size: 0.74rem;
    color: var(--ink-soft);
    overflow: hidden;
    display: -webkit-box;
    -webkit-line-clamp: 2;
    -webkit-box-orient: vertical;
  }
  .notif-time { font-size: 0.68rem; color: var(--muted); }
  .unread-dot {
    flex: none;
    width: 7px;
    height: 7px;
    margin-top: 0.45rem;
    border-radius: 999px;
    background: var(--forest);
  }
  .notif-foot {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.35rem;
    padding: 0.65rem;
    border-top: 1px solid var(--line);
    font-size: 0.78rem;
    font-weight: 800;
    color: var(--forest);
  }
</style>
