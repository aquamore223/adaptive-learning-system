-- =====================================================================
-- 04_promote_demo_users.sql
-- Run this AFTER the demo accounts exist and AFTER 07_saas_migration.sql.
-- Edit the e-mail addresses below to match the accounts you created.
--
-- In the SaaS model roles live in university_memberships. The first
-- university administrator is normally created by approving the university
-- and redeeming the administrator invitation; this file is the shortcut for
-- a demo tenant.
-- =====================================================================

-- The demo tenant created by 07_saas_migration.sql.
do $$ begin
  if not exists (select 1 from public.universities where slug = 'adaptivelearn-demo') then
    raise exception 'Demo university not found. Run 07_saas_migration.sql before this file.';
  end if;
end $$;

create temporary table if not exists _demo_university as
  select id from public.universities where slug = 'adaptivelearn-demo';

-- Platform administrator (can approve universities and see all tenants).
update public.profiles
   set is_platform_admin = true,
       full_name = coalesce(nullif(full_name, ''), 'System Administrator')
 where email = 'admin@demo.com';

-- University memberships for the three demo accounts.
insert into public.university_memberships (user_id, university_id, role, status)
select p.id, u.id,
       case p.email
         when 'admin@demo.com' then 'university_admin'::public.membership_role
         when 'lecturer@demo.com' then 'lecturer'::public.membership_role
         else 'student'::public.membership_role
       end,
       'active'
  from public.profiles p
  cross join _demo_university u
 where p.email in ('admin@demo.com', 'lecturer@demo.com', 'student@demo.com')
on conflict (user_id, university_id)
  do update set role = excluded.role, status = 'active';

update public.profiles set full_name = 'Mr S. O. Titiloye' where email = 'lecturer@demo.com';

-- Check the result (you should see the demo tenant memberships).
select u.name as university, p.email, p.full_name, m.role, m.status, p.is_platform_admin
  from public.university_memberships m
  join public.profiles p on p.id = m.user_id
  join public.universities u on u.id = m.university_id
 where u.slug = 'adaptivelearn-demo'
 order by m.role, p.email;
