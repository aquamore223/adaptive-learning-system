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
