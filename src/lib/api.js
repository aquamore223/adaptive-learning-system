import { supabase } from './supabase.js';

const ok = ({ data, error }) => {
  if (error) throw new Error(error.message);
  return data;
};
const rpc = (fn, args) => supabase.rpc(fn, args).then(ok);

// The signed-in user's tenant context. Reads are scoped by RLS; this context
// is used only to stamp inserts with the correct university/user ids.
let ctx = { userId: null, universityId: null, role: null };
export function setApiContext(next) {
  ctx = { ...ctx, ...next };
}
export function getApiContext() {
  return { ...ctx };
}

export const api = {
  // ---- universities (platform) ----
  universities: () =>
    supabase.from('universities').select('*').order('created_at', { ascending: false }).then(ok),
  registerUniversity: (payload) => rpc('register_university', payload),
  approveUniversity: (id, adminEmail) =>
    rpc('approve_university', { p_university_id: id, p_admin_email: adminEmail || null }),
  rejectUniversity: (id, reason) =>
    rpc('reject_university', { p_university_id: id, p_reason: reason || null }),
  suspendUniversity: (id) => rpc('suspend_university', { p_university_id: id }),
  reactivateUniversity: (id) => rpc('reactivate_university', { p_university_id: id }),
  platformStats: () => rpc('platform_stats'),

  // ---- invitations (university admin) ----
  invitations: () =>
    supabase
      .from('invitations')
      .select('*, universities(name), departments(name), courses(code)')
      .order('created_at', { ascending: false })
      .then(ok),
  createInvitation: (payload) => rpc('create_invitation', { p_payload: payload }),
  revokeInvitation: (id) => rpc('revoke_invitation', { p_invitation_id: id }),

  // ---- memberships (university admin) ----
  members: () => rpc('university_members'),
  setMemberRole: (userId, role) =>
    rpc('set_member_role', { p_user_id: userId, p_role: role }),
  removeMember: (userId) => rpc('remove_member', { p_user_id: userId }),

  // ---- departments ----
  departments: () => supabase.from('departments').select('*').order('name').then(ok),
  createDepartment: (name) =>
    supabase
      .from('departments')
      .insert({ name, university_id: ctx.universityId })
      .select()
      .single()
      .then(ok),
  deleteDepartment: (id) => supabase.from('departments').delete().eq('id', id).then(ok),

  // ---- profiles ----
  profiles: () =>
    supabase.from('profiles').select('*').order('full_name').then(ok),
  updateProfile: (id, patch) => supabase.from('profiles').update(patch).eq('id', id).then(ok),

  // ---- courses ----
  courses: () =>
    supabase
      .from('courses')
      .select('*, departments(name), lecturer:profiles!courses_lecturer_id_fkey(full_name)')
      .order('code')
      .then(ok),
  createCourse: (c) =>
    supabase
      .from('courses')
      .insert({
        ...c,
        university_id: c.university_id || ctx.universityId,
        created_by: c.created_by || ctx.userId
      })
      .select()
      .single()
      .then(ok),
  updateCourse: (id, patch) => supabase.from('courses').update(patch).eq('id', id).then(ok),
  deleteCourse: (id) => supabase.from('courses').delete().eq('id', id).then(ok),

  // ---- enrolments ----
  myEnrolments: () =>
    supabase.from('enrolments').select('course_id, courses(*)').then(ok),
  enrol: (studentId, courseId) =>
    supabase
      .from('enrolments')
      .insert({ student_id: studentId, course_id: courseId, university_id: ctx.universityId })
      .then(ok),
  unenrol: (studentId, courseId) =>
    supabase.from('enrolments').delete().eq('student_id', studentId).eq('course_id', courseId).then(ok),

  // ---- topics ----
  topics: (courseId) =>
    supabase.from('topics').select('*').eq('course_id', courseId)
      .order('position').order('title').then(ok),
  createTopic: (t) =>
    supabase.from('topics').insert({ ...t, university_id: t.university_id || ctx.universityId }).then(ok),
  updateTopic: (id, patch) => supabase.from('topics').update(patch).eq('id', id).then(ok),
  deleteTopic: (id) => supabase.from('topics').delete().eq('id', id).then(ok),

  // ---- questions (lecturer / university admin only) ----
  questions: (courseId) =>
    supabase.from('questions')
      .select('*, topics!inner(id, title, status, course_id)')
      .eq('topics.course_id', courseId)
      .order('created_at').then(ok),
  createQuestion: (q) =>
    supabase.from('questions').insert({ ...q, university_id: q.university_id || ctx.universityId }).then(ok),
  updateQuestion: (id, patch) => supabase.from('questions').update(patch).eq('id', id).then(ok),
  deleteQuestion: (id) => supabase.from('questions').delete().eq('id', id).then(ok),

  // ---- student engine ----
  dailyChallenge: (courseId, count) =>
    rpc('get_daily_challenge', { p_course_id: courseId || null, p_count: count }),
  submitAnswer: (questionId, selected) =>
    rpc('submit_answer', { p_question_id: questionId, p_selected: selected }),
  myPerformance: (courseId) => rpc('my_topic_performance', { p_course_id: courseId || null }),
  myRecommendations: (limit = 5) => rpc('my_recommendations', { p_limit: limit }),
  myStats: () => rpc('my_stats'),
  myHistory: (limit = 15) =>
    supabase.from('attempts')
      .select('id, is_correct, created_at, topics(title), courses(code)')
      .order('created_at', { ascending: false }).limit(limit).then(ok),

  // ---- lecturer analytics ----
  topicAnalytics: (courseId) => rpc('lecturer_topic_analytics', { p_course_id: courseId }),
  questionAnalytics: (courseId) => rpc('lecturer_question_analytics', { p_course_id: courseId }),
  courseOverview: (courseId) => rpc('lecturer_course_overview', { p_course_id: courseId })
};
