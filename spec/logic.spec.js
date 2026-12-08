import {
  isEligibleStatus, filterEligibleQuestions, scoreAnswer, accuracy, smoothedAccuracy,
  classifyMastery, topicWeight, recentAttempts, rankWeakTopics, selectAdaptive
} from '../src/lib/logic.js';

// small deterministic random generator so tests are repeatable
function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

describe('Topic eligibility gate', () => {
  it('allows Current and Taught topics only', () => {
    expect(isEligibleStatus('current')).toBeTrue();
    expect(isEligibleStatus('taught')).toBeTrue();
    expect(isEligibleStatus('not_taught')).toBeFalse();
    expect(isEligibleStatus(undefined)).toBeFalse();
  });

  it('filters out questions belonging to Not Taught topics', () => {
    const topics = { a: { status: 'taught' }, b: { status: 'not_taught' }, c: { status: 'current' } };
    const qs = [{ id: 1, topicId: 'a' }, { id: 2, topicId: 'b' }, { id: 3, topicId: 'c' }, { id: 4, topicId: 'zzz' }];
    expect(filterEligibleQuestions(qs, topics).map((q) => q.id)).toEqual([1, 3]);
  });

  it('never selects a Not Taught question over 500 random trials', () => {
    const topics = { a: { status: 'taught' }, b: { status: 'not_taught' } };
    const qs = Array.from({ length: 20 }, (_, i) => ({ id: i, topicId: i % 2 ? 'b' : 'a' }));
    const rng = mulberry32(42);
    for (let i = 0; i < 500; i++) {
      const picked = selectAdaptive(qs, topics, {}, 10, rng);
      expect(picked.every((q) => q.topicId === 'a')).toBeTrue();
    }
  });
});

describe('Scoring', () => {
  it('awards 1 for the correct option and 0 otherwise', () => {
    expect(scoreAnswer(2, 2)).toBe(1);
    expect(scoreAnswer(1, 2)).toBe(0);
    expect(scoreAnswer(0, 3)).toBe(0);
  });
  it('computes accuracy, with null for no attempts', () => {
    expect(accuracy(0, 0)).toBeNull();
    expect(accuracy(3, 4)).toBe(0.75);
  });
});

describe('Mastery classification', () => {
  it('classifies by the 60% and 80% thresholds', () => {
    expect(classifyMastery(0, 0)).toBe('not_started');
    expect(classifyMastery(5, 10)).toBe('weak');
    expect(classifyMastery(6, 10)).toBe('developing');
    expect(classifyMastery(7, 10)).toBe('developing');
    expect(classifyMastery(8, 10)).toBe('mastered');
    expect(classifyMastery(10, 10)).toBe('mastered');
  });
});

describe('Adaptive weighting', () => {
  it('gives unseen topics a smoothed accuracy of 50%', () => {
    expect(smoothedAccuracy(0, 0)).toBe(0.5);
  });
  it('gives weaker topics a larger weight than stronger topics', () => {
    expect(topicWeight(1, 10)).toBeGreaterThan(topicWeight(5, 10));
    expect(topicWeight(5, 10)).toBeGreaterThan(topicWeight(9, 10));
  });
  it('keeps weights between 1 and 5', () => {
    for (const [c, n] of [[0, 0], [0, 50], [50, 50], [3, 7]]) {
      const w = topicWeight(c, n);
      expect(w).toBeGreaterThanOrEqual(1);
      expect(w).toBeLessThanOrEqual(5);
    }
  });
  it('selects weak-topic questions more often than strong-topic questions', () => {
    const topics = { weak: { status: 'current' }, strong: { status: 'taught' } };
    const qs = [];
    for (let i = 0; i < 10; i++) qs.push({ id: 'w' + i, topicId: 'weak' }, { id: 's' + i, topicId: 'strong' });
    const stats = { weak: { correct: 2, attempts: 10 }, strong: { correct: 10, attempts: 10 } };
    const rng = mulberry32(7);
    let weak = 0, strong = 0;
    for (let i = 0; i < 400; i++) {
      for (const q of selectAdaptive(qs, topics, stats, 5, rng)) q.topicId === 'weak' ? weak++ : strong++;
    }
    expect(weak).toBeGreaterThan(strong);
  });
  it('returns no duplicates and at most the requested count', () => {
    const topics = { a: { status: 'taught' } };
    const qs = Array.from({ length: 6 }, (_, i) => ({ id: i, topicId: 'a' }));
    const picked = selectAdaptive(qs, topics, {}, 10, mulberry32(1));
    expect(picked.length).toBe(6);
    expect(new Set(picked.map((q) => q.id)).size).toBe(6);
  });
});

describe('Recommendations', () => {
  it('ranks weak topics first, skips mastered and ineligible topics', () => {
    const ranked = rankWeakTopics([
      { topicId: 'm', status: 'taught', correct: 9, attempts: 10 },
      { topicId: 'w', status: 'current', correct: 2, attempts: 10 },
      { topicId: 'n', status: 'taught', correct: 0, attempts: 0 },
      { topicId: 'x', status: 'not_taught', correct: 0, attempts: 10 },
      { topicId: 'd', status: 'taught', correct: 7, attempts: 10 }
    ]);
    expect(ranked.map((r) => r.topicId)).toEqual(['w', 'n', 'd']);
  });
  it('keeps only the most recent attempts', () => {
    const attempts = Array.from({ length: 30 }, (_, i) => ({ id: i, createdAt: new Date(2026, 0, i + 1).toISOString() }));
    const recent = recentAttempts(attempts, 20);
    expect(recent.length).toBe(20);
    expect(recent[0].id).toBe(29);
  });
});
