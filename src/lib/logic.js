// ---------------------------------------------------------------------------
// logic.js - pure, framework-free business rules (Chapter 3.6).
// These functions mirror the rules enforced inside the database
// (supabase/03_functions.sql) and are unit-tested with Jasmine (npm test).
// ---------------------------------------------------------------------------

export const TOPIC_STATUS = Object.freeze({
  NOT_TAUGHT: 'not_taught',
  CURRENT: 'current',
  TAUGHT: 'taught'
});

export const STATUS_LABEL = Object.freeze({
  not_taught: 'Not Taught',
  current: 'Current',
  taught: 'Taught / Completed'
});

export const WEAK_THRESHOLD = 0.6;     // below 60%  -> weak
export const MASTERED_THRESHOLD = 0.8; // 80% or more -> mastered
export const RECENT_WINDOW = 20;       // most recent attempts per topic

/** A topic is eligible for assessment only when Current or Taught/Completed. */
export function isEligibleStatus(status) {
  return status === TOPIC_STATUS.CURRENT || status === TOPIC_STATUS.TAUGHT;
}

/** Keep only questions whose topic is eligible. */
export function filterEligibleQuestions(questions, topicsById) {
  return questions.filter((q) => {
    const topic = topicsById[q.topicId];
    return topic !== undefined && isEligibleStatus(topic.status);
  });
}

/** Deterministic scoring: 1 for the correct option, otherwise 0. */
export function scoreAnswer(selectedIndex, correctIndex) {
  return selectedIndex === correctIndex ? 1 : 0;
}

/** Plain accuracy (null when there are no attempts). */
export function accuracy(correct, attempts) {
  return attempts === 0 ? null : correct / attempts;
}

/** Laplace-smoothed accuracy so new topics start at 50% rather than 0%/100%. */
export function smoothedAccuracy(correct, attempts) {
  return (correct + 1) / (attempts + 2);
}

/** mastery band: not_started | weak | developing | mastered */
export function classifyMastery(correct, attempts) {
  if (attempts === 0) return 'not_started';
  const acc = correct / attempts;
  if (acc < WEAK_THRESHOLD) return 'weak';
  if (acc < MASTERED_THRESHOLD) return 'developing';
  return 'mastered';
}

/** Selection weight of a topic: weaker (or unseen) topics get larger weights. */
export function topicWeight(correct, attempts) {
  return 1 + 4 * (1 - smoothedAccuracy(correct, attempts));
}

/** Take the most recent `size` attempts (attempts must have createdAt). */
export function recentAttempts(attempts, size = RECENT_WINDOW) {
  return [...attempts]
    .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt))
    .slice(0, size);
}

/**
 * Rank eligible topics for practice. Weak first, then not started, then
 * developing; mastered topics are not recommended.
 * stats: [{ topicId, status, correct, attempts }]
 */
export function rankWeakTopics(stats) {
  const order = { weak: 0, not_started: 1, developing: 2 };
  return stats
    .filter((s) => isEligibleStatus(s.status))
    .map((s) => ({ ...s, mastery: classifyMastery(s.correct, s.attempts) }))
    .filter((s) => s.mastery !== 'mastered')
    .sort((a, b) => {
      if (order[a.mastery] !== order[b.mastery]) return order[a.mastery] - order[b.mastery];
      return smoothedAccuracy(a.correct, a.attempts) - smoothedAccuracy(b.correct, b.attempts);
    });
}

/**
 * Adaptive selection (weighted random sampling without replacement).
 * questions: [{ id, topicId }]  topicsById: { id: { status } }
 * statsByTopic: { topicId: { correct, attempts } }
 * Only eligible questions can ever be returned.
 */
export function selectAdaptive(questions, topicsById, statsByTopic, count, rng = Math.random) {
  const pool = filterEligibleQuestions(questions, topicsById).map((q) => {
    const s = statsByTopic[q.topicId] || { correct: 0, attempts: 0 };
    const w = topicWeight(s.correct, s.attempts);
    const u = Math.max(rng(), 1e-9);
    return { q, key: -Math.log(u) / w };
  });
  pool.sort((a, b) => a.key - b.key);
  return pool.slice(0, count).map((x) => x.q);
}

export const pct = (v) => (v === null || v === undefined ? '-' : `${Math.round(Number(v) * 100)}%`);

// ---------------------------------------------------------------------------
// Timed graded assessments (Phase 3). These mirror the rules enforced in
// supabase/11_assessments.sql so the interface never disagrees with the server.
// ---------------------------------------------------------------------------

/**
 * Where an assessment sits relative to `now`.
 * Returns 'upcoming' before the window opens, 'open' while it is open and
 * 'closed' once closes_at has passed (inclusive of the closing instant).
 */
export function assessmentPhase(assessment, now = new Date()) {
  const t = new Date(now).getTime();
  const opens = new Date(assessment.opens_at).getTime();
  const closes = new Date(assessment.closes_at).getTime();
  if (t < opens) return 'upcoming';
  if (t >= closes) return 'closed';
  return 'open';
}

/** The earlier of the attempt expiry and the assessment closing time. */
export function attemptDeadline(expiresAt, closesAt) {
  const expires = new Date(expiresAt).getTime();
  const closes = new Date(closesAt).getTime();
  return new Date(Math.min(expires, closes));
}

/** Whole seconds left before a deadline, never negative. */
export function remainingSeconds(deadline, now = new Date()) {
  const left = new Date(deadline).getTime() - new Date(now).getTime();
  return left <= 0 ? 0 : Math.floor(left / 1000);
}

/** mm:ss (or h:mm:ss past an hour) countdown display. */
export function formatCountdown(totalSeconds) {
  const s = Math.max(0, Math.floor(Number(totalSeconds) || 0));
  const hours = Math.floor(s / 3600);
  const minutes = Math.floor((s % 3600) / 60);
  const seconds = s % 60;
  const pad = (n) => String(n).padStart(2, '0');
  return hours > 0 ? `${hours}:${pad(minutes)}:${pad(seconds)}` : `${pad(minutes)}:${pad(seconds)}`;
}

/** Score as a 0-100 percentage, or null when nothing has been scored. */
export function scorePercent(score, total) {
  if (score === null || score === undefined || !total) return null;
  return (Number(score) / Number(total)) * 100;
}

/** Did the attempt meet the pass mark? Null when unscored or total is 0. */
export function passed(score, total, passMark) {
  const percent = scorePercent(score, total);
  if (percent === null) return null;
  return percent >= Number(passMark);
}

/** Short, human-friendly age for a timestamp ("just now", "4m", "2h", "3d"). */
export function relativeTime(value, now = new Date()) {
  const then = new Date(value).getTime();
  if (!Number.isFinite(then)) return '';
  const seconds = Math.max(0, Math.floor((new Date(now).getTime() - then) / 1000));
  if (seconds < 45) return 'just now';
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return minutes + 'm ago';
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return hours + 'h ago';
  const days = Math.floor(hours / 24);
  if (days < 7) return days + 'd ago';
  return new Date(then).toLocaleDateString();
}
