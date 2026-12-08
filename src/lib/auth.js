import { writable, get } from 'svelte/store';
import { supabase } from './supabase.js';
import { setApiContext } from './api.js';

export const session = writable(null);
export const profile = writable(null);
export const membership = writable(null);
export const memberships = writable([]);
export const university = writable(null);
export const authReady = writable(false);

let started = false;

function clearContext() {
  session.set(null);
  profile.set(null);
  membership.set(null);
  memberships.set([]);
  university.set(null);
  setApiContext({ userId: null, universityId: null, role: null, programmeId: null, level: null });
}

async function loadProfile(sess) {
  if (!sess) {
    clearContext();
    return;
  }

  const { data: identity, error } = await supabase
    .from('profiles')
    .select('*')
    .eq('id', sess.user.id)
    .maybeSingle();
  if (error) console.error('Profile load failed:', error.message);

  const { data: rows, error: membershipError } = await supabase
    .from('university_memberships')
    .select('*, universities(id, name, slug, status), departments(name), programmes(name)')
    .eq('user_id', sess.user.id)
    .eq('status', 'active');
  if (membershipError && membershipError.code !== '42P01') {
    console.error('Membership load failed:', membershipError.message);
  }

  // A suspended or rejected university must not grant workspace access, even
  // if the membership row itself is still marked active.
  const active = (rows || []).find((m) => m.universities?.status === 'active') || null;

  // A platform administrator is a capability on top of a normal membership, so
  // an owner account can still administer its own university workspace.
  const role = active?.role || (identity?.is_platform_admin ? 'platform_admin' : 'none');
  const enriched = identity
    ? {
        ...identity,
        role,
        is_platform_admin: !!identity.is_platform_admin,
        department_id: active?.department_id || identity.department_id || null,
        department_name: active?.departments?.name || null,
        programme_id: active?.programme_id || identity.programme_id || null,
        programme_name: active?.programmes?.name || null,
        level: active?.level != null ? active.level : identity.level ?? null,
        staff_id: active?.staff_id || identity.staff_id || null,
        matric_no: active?.matric_no || identity.matric_no || null,
        university_id: active?.university_id || null,
        university_name: active?.universities?.name || null,
        university_slug: active?.universities?.slug || null,
        membership_id: active?.id || null
      }
    : null;

  session.set(sess);
  profile.set(enriched);
  membership.set(active);
  memberships.set(rows || []);
  university.set(active?.universities || null);
  setApiContext({
    userId: sess.user.id,
    universityId: active?.university_id || null,
    role,
    programmeId: enriched?.programme_id || null,
    level: enriched?.level ?? null
  });
}

export async function initAuth() {
  if (started || !supabase) return;
  started = true;
  const { data } = await supabase.auth.getSession();
  await loadProfile(data.session);
  authReady.set(true);
  supabase.auth.onAuthStateChange((_event, sess) => {
    // defer: calling supabase inside this callback can deadlock
    setTimeout(async () => {
      await loadProfile(sess);
      authReady.set(true);
    }, 0);
  });
}

export async function refreshProfile() {
  const { data } = await supabase.auth.getSession();
  await loadProfile(data.session);
}

export async function signIn(email, password) {
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw new Error(error.message);
}

export async function signUp({
  email,
  password,
  full_name,
  matric_no,
  level,
  department_id,
  programme_id,
  staff_id
}) {
  const { data, error } = await supabase.auth.signUp({
    email,
    password,
    options: {
      data: {
        full_name,
        matric_no: matric_no || '',
        level: level || '',
        department_id: department_id || '',
        programme_id: programme_id || '',
        staff_id: staff_id || ''
      }
    }
  });
  if (error) throw new Error(error.message);
  return data; // data.session is null when e-mail confirmation is switched on
}

/**
 * Redeem a university invitation for the currently signed-in account.
 * The database function validates the code, e-mail binding, expiry, usage
 * limit, university status, invited role and registration details before
 * creating or reviving the membership.
 */
export async function redeemInvitation(code, details = {}) {
  const { data, error } = await supabase.rpc('redeem_invitation', {
    p_code: code.trim(),
    p_details: details
  });
  if (error) throw new Error(error.message);
  await refreshProfile();
  return data;
}

export async function logout() {
  await supabase.auth.signOut();
  clearContext();
}

export function currentRole() {
  return get(profile)?.role || 'none';
}
