import { writable } from 'svelte/store';
import { api } from './api.js';

// Shared notification state for the topbar bell and the notifications page.
export const unread = writable(0);
export const items = writable([]);
export const loading = writable(false);

let timer = null;
let started = false;

export async function refreshNotifications(limit = 12) {
  loading.set(true);
  try {
    const [list, count] = await Promise.all([
      api.myNotifications(limit),
      api.notificationCount()
    ]);
    items.set(list || []);
    unread.set(Number(count) || 0);
  } catch {
    // Notifications are non-critical: keep the last good state if a refresh fails.
  }
  loading.set(false);
}

export function startNotificationPolling() {
  if (started) return;
  started = true;
  refreshNotifications();
  timer = setInterval(() => refreshNotifications(), 60000);
}

export function stopNotificationPolling() {
  started = false;
  if (timer) clearInterval(timer);
  timer = null;
  items.set([]);
  unread.set(0);
  loading.set(false);
}

export async function markRead(notification) {
  if (!notification || notification.read_at) return;
  try {
    await api.markNotificationRead(notification.id);
    items.update((list) =>
      list.map((n) =>
        n.id === notification.id ? { ...n, read_at: new Date().toISOString() } : n
      )
    );
    unread.update((n) => Math.max(0, n - 1));
  } catch {
    // Leave the badge as-is so the user can retry.
  }
}

export async function markAllRead() {
  try {
    await api.markAllNotificationsRead();
    items.update((list) =>
      list.map((n) => ({ ...n, read_at: n.read_at || new Date().toISOString() }))
    );
    unread.set(0);
  } catch {
    // Ignore: the next refresh will reconcile.
  }
}
