import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  DEFAULT_CONFIG,
  dayKey,
  planReservation,
  readConfig,
  readUserState,
  type ScanConfig,
} from '../../src/limits.ts';

const NOW = Date.UTC(2026, 11, 19, 12, 0, 0);
const fresh = readUserState(undefined);
const paid: ScanConfig = { ...DEFAULT_CONFIG, requireCredits: true };

describe('readConfig', () => {
  it('uses defaults when the settings document is missing', () => {
    assert.deepEqual(readConfig(undefined), DEFAULT_CONFIG);
  });

  it('keeps valid values and ignores bad ones', () => {
    assert.deepEqual(
      readConfig({
        enabled: false,
        requireCredits: true,
        burstPerMinute: 3,
        perDayLimit: 'lots',
      }),
      { ...DEFAULT_CONFIG, enabled: false, requireCredits: true, burstPerMinute: 3 },
    );
  });
});

describe('readUserState', () => {
  it('treats a new user as zero credits and no history', () => {
    assert.deepEqual(fresh, {
      aiCredits: 0,
      blocked: false,
      minuteWindowStart: 0,
      minuteCount: 0,
      day: '',
      dayCount: 0,
      totalScans: 0,
    });
  });

  it('rejects negative or fractional credits', () => {
    assert.equal(readUserState({ aiCredits: -5 }).aiCredits, 0);
    assert.equal(readUserState({ aiCredits: 7.9 }).aiCredits, 7);
  });
});

describe('planReservation', () => {
  it('lets anyone scan for free while credits are not required', () => {
    const result = planReservation(fresh, DEFAULT_CONFIG, NOW);
    assert.ok(result.ok);
    assert.equal(result.charged, false);
    assert.equal(result.next.aiCredits, 0);
    assert.equal(result.next.totalScans, 1);
    assert.equal(result.next.day, '2026-12-19');
  });

  it('spends one credit when credits are required', () => {
    const result = planReservation({ ...fresh, aiCredits: 50 }, paid, NOW);
    assert.ok(result.ok);
    assert.equal(result.charged, true);
    assert.equal(result.next.aiCredits, 49);
  });

  it('refuses with no credits left', () => {
    assert.deepEqual(planReservation(fresh, paid, NOW), {
      ok: false,
      reason: 'no-credits',
    });
  });

  it('refuses everyone when scanning is switched off', () => {
    const off = { ...DEFAULT_CONFIG, enabled: false };
    assert.deepEqual(planReservation(fresh, off, NOW), {
      ok: false,
      reason: 'disabled',
    });
  });

  it('refuses blocked users, even with credits', () => {
    const blocked = { ...fresh, blocked: true, aiCredits: 100 };
    assert.deepEqual(planReservation(blocked, paid, NOW), {
      ok: false,
      reason: 'blocked',
    });
  });

  it('stops bursts within a minute, then allows again', () => {
    let state = fresh;
    for (let i = 0; i < DEFAULT_CONFIG.burstPerMinute; i++) {
      const result = planReservation(state, DEFAULT_CONFIG, NOW + i * 1000);
      assert.ok(result.ok, `scan ${i + 1} should pass`);
      state = result.next;
    }
    assert.deepEqual(planReservation(state, DEFAULT_CONFIG, NOW + 30_000), {
      ok: false,
      reason: 'burst-limit',
    });
    assert.ok(planReservation(state, DEFAULT_CONFIG, NOW + 61_000).ok);
  });

  it('stops at the daily limit and resets the next UTC day', () => {
    const config = { ...DEFAULT_CONFIG, perDayLimit: 2 };
    const used = { ...fresh, day: dayKey(NOW), dayCount: 2 };
    assert.deepEqual(planReservation(used, config, NOW), {
      ok: false,
      reason: 'daily-limit',
    });
    const tomorrow = Date.UTC(2026, 11, 20, 0, 0, 1);
    const result = planReservation(used, config, tomorrow);
    assert.ok(result.ok);
    assert.equal(result.next.dayCount, 1);
  });

  it('checks limits before credits, so a refused scan costs nothing', () => {
    const config = { ...paid, perDayLimit: 0 };
    const result = planReservation({ ...fresh, aiCredits: 5 }, config, NOW);
    assert.deepEqual(result, { ok: false, reason: 'daily-limit' });
  });
});
