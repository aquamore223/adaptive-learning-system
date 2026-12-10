import { supabase } from './supabase.js';

const ok = ({ data, error }) => {
  if (error) throw new Error(error.message);
  return data;
};
const rpc = (fn, args) => supabase.rpc(fn, args).then(ok);

// The signed-in user's tenant context. Reads are scoped by RLS; this context
// is used only to stamp inserts with the correct university/user ids.
let ctx = { userId: null, universityId: null, role: null, programmeId: null, level: null };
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
  updateSubscription: (id, plan, status, seatLimit) =>
    rpc('update_university_subscription', {
      p_university_id: id,
      p_plan: plan,
      p_subscription_status: status,
      p_seat_limit: seatLimit === '' || seatLimit === null ? null : Number(seatLimit)
    }),

  // ---- invitations ----
  previewInvitation: (code, email) =>
    rpc('preview_invitation', { p_code: code, p_email: email || null }),
  invitations: () =>
    supabase
      .from('invitations')
      .select('*, universities(name), departments(name), programmes(name), courses(code)')
      .order('created_at', { ascending: false })
      .then(ok),
  createInvitation: (payload) => rpc('create_invitation', { p_payload: payload }),
  revokeInvitation: (id) => rpc('revoke_invitation', { p_invitation_id: id }),

  // ---- memberships (university admin) ----
  members: () => rpc('university_members'),
  setMemberRole: (userId, role) =>
    rpc('set_member_role', { p_user_id: userId, p_role: role }),
  removeMember: (userId) => rpc('remove_member', { p_user_id: userId }),
  updateMemberDetails: (userId, details = {}) =>
    rpc('update_member_details', {
      p_user_id: userId,
      p_full_name: details.full_name || null,
      p_department_id: details.department_id || null,
      p_programme_id: details.programme_id || null,
      p_level: details.level === '' || details.level === null ? null : Number(details.level),
      p_matric_no: details.matric_no || null,
      p_staff_id: details.staff_id || null
    }),

  // ---- academic structure ----
  faculties: () => supabase.from('faculties').select('*').order('name').then(ok),
  createFaculty: (name) =>
    supabase
      .from('faculties')
      .insert({ name, university_id: ctx.universityId })
      .select()
      .single()
      .then(ok),
  deleteFaculty: (id) => supabase.from('faculties').delete().eq('id', id).then(ok),

  programmes: () =>
    supabase.from('programmes').select('*, faculties(name)').order('name').then(ok),
  createProgramme: ({ name, faculty_id }) =>
    supabase
      .from('programmes')
      .insert({ name, faculty_id: faculty_id || null, university_id: ctx.universityId })
      .select()
      .single()
      .then(ok),
  deleteProgramme: (id) => supabase.from('programmes').delete().eq('id', id).then(ok),

  sessions: () =>
    supabase.from('academic_sessions').select('*').order('starts_on', { ascending: false }).then(ok),
  createSession: ({ name, starts_on, ends_on, is_current }) =>
    supabase
      .from('academic_sessions')
      .insert({
        name,
        starts_on: starts_on || null,
        ends_on: ends_on || null,
        is_current: !!is_current,
        university_id: ctx.universityId
      })
      .select()
      .single()
      .then(ok),
  updateSession: (id, patch) => supabase.from('academic_sessions').update(patch).eq('id', id).then(ok),
  deleteSession: (id) => supabase.from('academic_sessions').delete().eq('id', id).then(ok),
  setCurrentSession: async (id) => {
    // Clear the old current session first: a partial unique index allows only
    // one current session per university.
    await supabase
      .from('academic_sessions')
      .update({ is_current: false })
      .eq('university_id', ctx.universityId)
      .eq('is_current', true)
      .then(ok);
    return supabase.from('academic_sessions').update({ is_current: true }).eq('id', id).then(ok);
  },

  // ---- departments ----
  departments: () => supabase.from('departments').select('*').order('name').then(ok),
  createDepartment: (name, facultyId) =>
    supabase
      .from('departments')
      .insert({ name, faculty_id: facultyId || null, university_id: ctx.universityId })
      .select()
      .single()
      .then(ok),
  deleteDepartment: (id) => supabase.from('departments').delete().eq('id', id).then(ok),

  // ---- profiles ----
  profiles: () => supabase.from('profiles').select('*').order('full_name').then(ok),
  updateProfile: (id, patch) => supabase.from('profiles').update(patch).eq('id', id).then(ok),

  // ---- courses ----
  courses: () =>
    supabase
      .from('courses')
      .select(
        '*, departments(name), programmes(name), academic_sessions(name), ' +
          'lecturer:profiles!courses_lecturer_id_fkey(full_name)'
      )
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
    supabase
      .from('enrolments')
      .select('course_id, courses(*, programmes(name), academic_sessions(name))')
      .then(ok),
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

  // ---- lessons and materials ----
  lessons: (courseId) =>
    supabase
      .from('lessons')
      .select('*, topics(title)')
      .eq('course_id', courseId)
      .order('position')
      .order('created_at')
      .then(ok),
  myLessons: () =>
    supabase
      .from('lessons')
      .select('*, courses(code, title), topics(title)')
      .order('position')
      .order('created_at')
      .then(ok),
  createLesson: (lesson) =>
    supabase
      .from('lessons')
      .insert({ ...lesson, created_by: ctx.userId })
      .select()
      .single()
      .then(ok),
  updateLesson: (id, patch) => supabase.from('lessons').update(patch).eq('id', id).then(ok),
  deleteLesson: (id) => supabase.from('lessons').delete().eq('id', id).then(ok),

  // ---- feedback ----
  courseRoster: (courseId) => rpc('course_roster', { p_course_id: courseId }),
  courseFeedback: (courseId) =>
    supabase
      .from('student_feedback')
      .select('*, student:profiles!student_feedback_student_id_fkey(full_name, email)')
      .eq('course_id', courseId)
      .order('created_at', { ascending: false })
      .then(ok),
  createFeedback: ({ course_id, student_id, body }) =>
    supabase
      .from('student_feedback')
      .insert({ course_id, student_id, body, lecturer_id: ctx.userId })
      .select()
      .single()
      .then(ok),
  deleteFeedback: (id) => supabase.from('student_feedback').delete().eq('id', id).then(ok),
  myFeedback: (limit = 10) =>
    supabase
      .from('student_feedback')
      .select(
        '*, courses(code, title), lecturer:profiles!student_feedback_lecturer_id_fkey(full_name)'
      )
      .order('created_at', { ascending: false })
      .limit(limit)
      .then(ok),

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
  courseOverview: (courseId) => rpc('lecturer_course_overview', { p_course_id: courseId }),

  // ---- assessments (Phase 3: timed graded assessments) ----
  courseAssessments: (courseId) => rpc('course_assessments', { p_course_id: courseId }),
  createAssessment: (a) =>
    supabase
      .from('assessments')
      .insert({
        course_id: a.course_id,
        title: a.title,
        instructions: a.instructions || '',
        opens_at: a.opens_at,
        closes_at: a.closes_at,
        duration_minutes: Number(a.duration_minutes),
        pass_mark: Number(a.pass_mark ?? 50),
        show_answers: a.show_answers !== false,
        is_published: !!a.is_published,
        created_by: ctx.userId
      })
      .select()
      .single()
      .then(ok),
  updateAssessment: (id, patch) => supabase.from('assessments').update(patch).eq('id', id).then(ok),
  deleteAssessment: (id) => supabase.from('assessments').delete().eq('id', id).then(ok),
  assessmentQuestions: (assessmentId) =>
    supabase
      .from('assessment_questions')
      .select('question_id, position, questions(id, text, options, topics(title))')
      .eq('assessment_id', assessmentId)
      .order('position')
      .then(ok),
  setAssessmentQuestions: async (assessmentId, questionIds) => {
    // Replace the paper in one pass. The database rejects questions from
    // another course and refuses new questions once attempts exist.
    await supabase.from('assessment_questions').delete().eq('assessment_id', assessmentId).then(ok);
    if (!questionIds.length) return [];
    return supabase
      .from('assessment_questions')
      .insert(questionIds.map((questionId, i) => ({ assessment_id: assessmentId, question_id: questionId, position: i + 1 })))
      .then(ok);
  },
  studentAssessments: () => rpc('student_assessments'),
  startAssessment: (assessmentId) => rpc('start_assessment', { p_assessment_id: assessmentId }),
  saveAssessmentAnswer: (attemptId, questionId, selected) =>
    rpc('save_assessment_answer', {
      p_attempt_id: attemptId,
      p_question_id: questionId,
      p_selected: Number(selected)
    }),
  submitAssessment: (attemptId) => rpc('submit_assessment', { p_attempt_id: attemptId }),
  assessmentResult: (attemptId) => rpc('assessment_result', { p_attempt_id: attemptId }),
  assessmentResults: (assessmentId) => rpc('assessment_results', { p_assessment_id: assessmentId }),

  // ---- notifications (Phase 4) ----
  myNotifications: (limit = 20) => rpc('my_notifications', { p_limit: limit }),
  notificationCount: () => rpc('notification_count'),
  markNotificationRead: (id) => rpc('mark_notification_read', { p_id: id }),
  markAllNotificationsRead: () => rpc('mark_all_notifications_read'),

  // ---- reporting and platform usage ----
  universityStats: () => rpc('university_stats'),
  platformUsage: () => rpc('platform_university_usage')
};
