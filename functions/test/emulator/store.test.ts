// FirestoreCreditStore against the Firestore emulator. Run with
// `npm run test:emulator` (needs Java 21+).

import assert from 'node:assert/strict';
import { after, beforeEach, describe, it } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { FirestoreCreditStore } from '../../src/store.ts';

const PROJECT = 'demo-splitr';
const NOW = Date.UTC(2026, 11, 19, 12);

assert.ok(
  process.env.FIRESTORE_EMULATOR_HOST,
  'Run through `npm run test:emulator` so the Firestore emulator is up',
);

const app = initializeApp({ projectId: PROJECT }, 'store-test');
const db = getFirestore(app);

async function clearDatabase() {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

async function setRequireCredits(value: boolean) {
  await db.doc('config/scanning').set({ requireCredits: value });
}

let store: FirestoreCreditStore;

beforeEach(async () => {
  await clearDatabase();
  store = new FirestoreCreditStore(db, 0);
});

after(async () => {
  await deleteApp(app);
});

describe('FirestoreCreditStore', () => {
  it('records a free scan and counts it', async () => {
    const result = await store.reserve('u1', 's1', NOW);
    assert.ok(result.ok);
    assert.equal(result.charged, false);

    const user = (await db.doc('users/u1').get()).data();
    assert.equal(user?.totalScans, 1);
    assert.equal(user?.dayCount, 1);
    const scan = (await db.doc('users/u1/scans/s1').get()).data();
    assert.equal(scan?.status, 'pending');
    assert.equal(scan?.charged, false);
  });

  it('spends a credit and marks the scan done', async () => {
    await setRequireCredits(true);
    await db.doc('users/u1').set({ aiCredits: 2 });

    const result = await store.reserve('u1', 's1', NOW);
    assert.ok(result.ok);
    await store.complete('u1', 's1', 4);

    assert.equal((await db.doc('users/u1').get()).get('aiCredits'), 1);
    const scan = (await db.doc('users/u1/scans/s1').get()).data();
    assert.equal(scan?.status, 'succeeded');
    assert.equal(scan?.itemCount, 4);
  });

  it('refuses with no credits and writes nothing', async () => {
    await setRequireCredits(true);
    const result = await store.reserve('u1', 's1', NOW);
    assert.deepEqual(result, { ok: false, reason: 'no-credits' });
    assert.equal((await db.doc('users/u1/scans/s1').get()).exists, false);
  });

  it('refunds a failed scan exactly once', async () => {
    await setRequireCredits(true);
    await db.doc('users/u1').set({ aiCredits: 1 });
    await store.reserve('u1', 's1', NOW);

    await store.refund('u1', 's1', 'timeout');
    await store.refund('u1', 's1', 'timeout');

    assert.equal((await db.doc('users/u1').get()).get('aiCredits'), 1);
    const scan = (await db.doc('users/u1/scans/s1').get()).data();
    assert.equal(scan?.status, 'refunded');
    assert.equal(scan?.error, 'timeout');
  });

  it('never spends the same credit twice when scans start together', async () => {
    await setRequireCredits(true);
    await db.doc('users/u1').set({ aiCredits: 3 });

    const results = await Promise.all(
      Array.from({ length: 6 }, (_, i) => store.reserve('u1', `s${i}`, NOW)),
    );

    assert.equal(results.filter((r) => r.ok).length, 3);
    assert.equal(results.filter((r) => !r.ok).length, 3);
    assert.equal((await db.doc('users/u1').get()).get('aiCredits'), 0);
  });

  it('keeps a block set by hand in the console', async () => {
    await db.doc('users/u1').set({ blocked: true, aiCredits: 9 });
    const result = await store.reserve('u1', 's1', NOW);
    assert.deepEqual(result, { ok: false, reason: 'blocked' });
    assert.equal((await db.doc('users/u1').get()).get('blocked'), true);
  });

  it('reads settings changed in the console', async () => {
    await db.doc('config/scanning').set({ enabled: false });
    assert.deepEqual(await store.reserve('u1', 's1', NOW), {
      ok: false,
      reason: 'disabled',
    });
  });
});
