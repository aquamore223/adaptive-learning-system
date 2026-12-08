-- =====================================================================
-- 08_fix_invite_functions.sql
-- Hotfix for projects that already ran the original 07 migration.
--
-- Symptom:
--   function gen_random_bytes(integer) does not exist
--   (and, next, function digest(text, unknown) does not exist)
--
-- Why: pgcrypto is normally installed in Supabase's `extensions` schema,
-- while these functions run with `set search_path = public`. The functions
-- below use core PostgreSQL gen_random_uuid() and sha256() instead, so they
-- work regardless of where (or whether) pgcrypto is installed.
--
-- Run this once in the Supabase SQL Editor. It only replaces four functions
-- and does not touch your data, tables or policies.
-- Fresh installs can ignore this file: 07_saas_migration.sql already
-- contains the fixed versions.
-- =====================================================================

create or replace function public.generate_invite_code(p_role public.membership_role)
returns text language plpgsql volatile set search_path = public as
$$
declare
  v_prefix text;
  v_body text;
begin
  v_prefix := case p_role
    when 'university_admin' then 'ADM'
    when 'lecturer' then 'LEC'
    else 'STU'
  end;
  v_body := upper(substr(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 1, 12));
  return v_prefix || '-' || substr(v_body, 1, 4) || '-' || substr(v_body, 5, 4) || '-' || substr(v_body, 9, 4);
end $$;

create or replace function public.approve_university(p_university_id uuid, p_admin_email text default null)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni public.universities;
  v_email text;
  v_code text;
begin
  if not public.is_platform_admin() then
    raise exception 'Only a platform administrator can approve universities.';
  end if;

  select * into v_uni from public.universities where id = p_university_id for update;
  if not found then
    raise exception 'University not found.';
  end if;

  update public.universities
     set status = 'active', approved_at = coalesce(approved_at, now()), rejection_reason = null
   where id = p_university_id;

  v_email := lower(trim(coalesce(nullif(trim(p_admin_email), ''), v_uni.contact_email, v_uni.official_email)));
  if v_email is null or v_email = '' then
    raise exception 'An administrator e-mail address is required.';
  end if;

  v_code := public.generate_invite_code('university_admin');

  insert into public.invitations
    (university_id, email, role, code_hash, code_prefix, label, max_uses, expires_at, created_by)
  values
    (v_uni.id, v_email, 'university_admin',
     encode(sha256(convert_to(lower(v_code), 'UTF8')), 'hex'), substr(v_code, 1, 7),
     'University administrator invitation', 1, now() + interval '14 days', auth.uid());

  return jsonb_build_object(
    'university_id', v_uni.id,
    'name', v_uni.name,
    'email', v_email,
    'role', 'university_admin',
    'code', v_code,
    'expires_at', now() + interval '14 days'
  );
end $$;

create or replace function public.create_invitation(p_payload jsonb)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_uni uuid := public.current_university_id();
  v_role_text text := coalesce(p_payload->>'role', 'student');
  v_role public.membership_role;
  v_email text := nullif(lower(trim(p_payload->>'email')), '');
  v_department uuid := nullif(p_payload->>'department_id', '')::uuid;
  v_course uuid := nullif(p_payload->>'course_id', '')::uuid;
  v_max int := coalesce((p_payload->>'max_uses')::int, 1);
  v_days int := coalesce((p_payload->>'expires_in_days')::int, 7);
  v_label text := nullif(trim(p_payload->>'label'), '');
  v_code text;
  v_id uuid;
begin
  if not (public.is_university_admin() or public.is_platform_admin()) then
    raise exception 'Only a university administrator can create invitations.';
  end if;

  if v_role_text not in ('student', 'lecturer', 'university_admin') then
    raise exception 'Invalid invitation role.';
  end if;
  
  v_role := v_role_text::public.membership_role;

  if v_uni is null then
    raise exception 'Your account is not linked to an active university.';
  end if;
  if v_max < 1 or v_max > 1000 then
    raise exception 'Usage limit must be between 1 and 1000.';
  end if;
  if v_days < 1 or v_days > 365 then
    raise exception 'Expiry must be between 1 and 365 days.';
  end if;

  if v_department is not null and not exists (
    select 1 from public.departments where id = v_department and university_id = v_uni
  ) then
    raise exception 'That department does not belong to your university.';
  end if;
  if v_course is not null and not exists (
    select 1 from public.courses where id = v_course and university_id = v_uni
  ) then
    raise exception 'That course does not belong to your university.';
  end if;

  v_code := public.generate_invite_code(v_role);

  insert into public.invitations
    (university_id, email, role, code_hash, code_prefix, label, department_id, course_id,
     max_uses, expires_at, created_by)
  values
    (v_uni, v_email, v_role, encode(sha256(convert_to(lower(v_code), 'UTF8')), 'hex'), substr(v_code, 1, 7),
     v_label, v_department, v_course, v_max, now() + make_interval(days => v_days), auth.uid())
  returning id into v_id;

  return jsonb_build_object(
    'id', v_id,
    'code', v_code,
    'email', v_email,
    'role', v_role,
    'label', v_label,
    'max_uses', v_max,
    'expires_at', now() + make_interval(days => v_days)
  );
end $$;

create or replace function public.redeem_invitation(p_code text)
returns jsonb
language plpgsql security definer volatile set search_path = public as
$$
declare
  v_hash text;
  v_inv public.invitations;
  v_uni public.universities;
  v_uid uuid := auth.uid();
  v_email text;
  v_existing public.university_memberships;
  v_membership public.university_memberships;
begin
  if v_uid is null then
    raise exception 'Sign in before redeeming an invitation.';
  end if;
  if coalesce(trim(p_code), '') = '' then
    raise exception 'Enter your invitation code.';
  end if;

  v_hash := encode(sha256(convert_to(lower(trim(p_code)), 'UTF8')), 'hex');

  select * into v_inv from public.invitations where code_hash = v_hash for update;
  if not found then
    raise exception 'That invitation code is not valid.';
  end if;
  if v_inv.revoked_at is not null then
    raise exception 'That invitation has been revoked.';
  end if;
  if v_inv.expires_at is not null and v_inv.expires_at < now() then
    raise exception 'That invitation has expired.';
  end if;
  if v_inv.uses >= v_inv.max_uses then
    raise exception 'That invitation has already been used.';
  end if;

  select * into v_uni from public.universities where id = v_inv.university_id;
  if v_uni.status <> 'active' then
    raise exception 'That university is not active on the platform yet.';
  end if;

  select lower(email) into v_email from public.profiles where id = v_uid;
  v_email := coalesce(v_email, lower(auth.jwt() ->> 'email'));
  if v_inv.email is not null and lower(v_inv.email) <> v_email then
    raise exception 'This invitation was issued to a different e-mail address.';
  end if;

  -- v1 allows one active membership per user, but a removed membership row
  -- still exists. Find any active membership in another tenant (must be
  -- blocked) and any membership in this tenant (can be revived).
  if exists (
    select 1 from public.university_memberships
     where user_id = v_uid and status = 'active'
       and university_id <> v_inv.university_id
  ) then
    raise exception 'Your account is already linked to another university.';
  end if;

  select * into v_existing
    from public.university_memberships
   where user_id = v_uid and university_id = v_inv.university_id
   limit 1;

  if v_existing.id is not null then
    -- Reviving a removed/suspended member takes the invited role. An active
    -- member is never demoted by a lower-privilege code.
    update public.university_memberships
       set role = case
             when v_existing.status <> 'active' then v_inv.role
             when v_existing.role = 'university_admin' then 'university_admin'::public.membership_role
             when v_inv.role = 'university_admin' then 'university_admin'::public.membership_role
             when v_existing.role = 'lecturer' then 'lecturer'::public.membership_role
             else v_inv.role
           end,
           status = 'active',
           department_id = coalesce(v_inv.department_id, department_id)
     where id = v_existing.id
     returning * into v_membership;
  else
    insert into public.university_memberships
      (user_id, university_id, role, status, department_id, matric_no)
    values
      (v_uid, v_inv.university_id, v_inv.role, 'active', v_inv.department_id,
       (select nullif(matric_no, '') from public.profiles where id = v_uid))
    returning * into v_membership;
  end if;

  -- A course-restricted invitation also links the member to that course:
  -- students are enrolled, and a lecturer is assigned as the course owner.
  if v_inv.course_id is not null then
    if v_membership.role = 'student' then
      insert into public.enrolments (student_id, course_id, university_id)
      values (v_uid, v_inv.course_id, v_inv.university_id)
      on conflict (student_id, course_id) do nothing;
    elsif v_membership.role = 'lecturer' then
      update public.courses
         set lecturer_id = v_uid
       where id = v_inv.course_id
         and university_id = v_inv.university_id
         and (lecturer_id is null or lecturer_id = v_uid);
    end if;
  end if;

  if v_inv.department_id is not null then
    update public.profiles set department_id = v_inv.department_id where id = v_uid;
  end if;

  update public.invitations set uses = uses + 1 where id = v_inv.id;

  return jsonb_build_object(
    'university_id', v_uni.id,
    'university_name', v_uni.name,
    'role', v_membership.role,
    'membership_id', v_membership.id
  );
end $$;

-- Smoke test: these must return without a "does not exist" error.
select public.generate_invite_code('student') as sample_student_code,
       public.generate_invite_code('lecturer') as sample_lecturer_code;
