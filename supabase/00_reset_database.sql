-- =====================================================================
-- 00_reset_database.sql   (OPTIONAL - only use to start again from zero)
-- Deletes every table, function and type created by this project.
-- It does NOT delete user accounts (Authentication -> Users).
-- =====================================================================
drop trigger if exists on_auth_user_created on auth.users;
drop function if exists public.handle_new_user() cascade;

drop table if exists public.invitations            cascade;
drop table if exists public.university_memberships  cascade;
drop table if exists public.universities            cascade;
drop table if exists public.attempts    cascade;
drop table if exists public.questions   cascade;
drop table if exists public.enrolments  cascade;
drop table if exists public.topics      cascade;
drop table if exists public.courses     cascade;
drop table if exists public.profiles    cascade;
drop table if exists public.departments cascade;

drop function if exists public.register_university(text, text, text, text, text, text, text) cascade;
drop function if exists public.approve_university(uuid, text) cascade;
drop function if exists public.reject_university(uuid, text) cascade;
drop function if exists public.suspend_university(uuid) cascade;
drop function if exists public.reactivate_university(uuid) cascade;
drop function if exists public.platform_stats() cascade;
drop function if exists public.create_invitation(jsonb) cascade;
drop function if exists public.revoke_invitation(uuid) cascade;
drop function if exists public.redeem_invitation(text) cascade;
drop function if exists public.university_members() cascade;
drop function if exists public.set_member_role(uuid, public.membership_role) cascade;
drop function if exists public.remove_member(uuid) cascade;
drop function if exists public.generate_invite_code(public.membership_role) cascade;
drop function if exists public.is_platform_admin() cascade;
drop function if exists public.current_membership() cascade;
drop function if exists public.current_university_id() cascade;
drop function if exists public.current_membership_role() cascade;
drop function if exists public.has_university_access() cascade;
drop function if exists public.is_university_admin() cascade;
drop function if exists public.shares_university(uuid) cascade;
drop function if exists public.set_course_university() cascade;
drop function if exists public.set_topic_university() cascade;
drop function if exists public.set_question_university() cascade;
drop function if exists public.set_enrolment_university() cascade;
drop function if exists public.set_attempt_university() cascade;

drop function if exists public.get_daily_challenge(uuid, int) cascade;
drop function if exists public.submit_answer(uuid, int) cascade;
drop function if exists public.my_topic_performance(uuid) cascade;
drop function if exists public.my_recommendations(int) cascade;
drop function if exists public.my_stats() cascade;
drop function if exists public.recent_topic_stats(uuid) cascade;
drop function if exists public.lecturer_topic_analytics(uuid) cascade;
drop function if exists public.lecturer_question_analytics(uuid) cascade;
drop function if exists public.lecturer_course_overview(uuid) cascade;
drop function if exists public.is_admin() cascade;
drop function if exists public.is_lecturer() cascade;
drop function if exists public.owns_course(uuid) cascade;
drop function if exists public.owns_topic(uuid) cascade;
drop function if exists public.is_enrolled(uuid) cascade;
drop function if exists public.app_today() cascade;
drop function if exists public.touch_updated_at() cascade;
drop function if exists public.protect_profile_columns() cascade;

drop type if exists public.membership_status cascade;
drop type if exists public.membership_role cascade;
drop type if exists public.university_status cascade;
drop type if exists public.topic_status cascade;
drop type if exists public.user_role cascade;
