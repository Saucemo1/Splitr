// firestore.rules against the Firestore emulator. Run with
// `npm run test:emulator` (needs Java 25+).

import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-splitr',
    firestore: {
      rules: readFileSync(
        resolve(import.meta.dirname, '../../../firestore.rules'),
        'utf8',
      ),
    },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users/alice'), { aiCredits: 5 });
    await setDoc(doc(db, 'users/alice/scans/s1'), { status: 'succeeded' });
    await setDoc(doc(db, 'config/scanning'), { requireCredits: true });
  });
});

after(async () => {
  await env.cleanup();
});

describe('firestore.rules', () => {
  it('lets users read their own balance and scans', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
    await assertSucceeds(getDoc(doc(db, 'users/alice/scans/s1')));
  });

  it("hides other users' data", async () => {
    const db = env.authenticatedContext('bob').firestore();
    await assertFails(getDoc(doc(db, 'users/alice')));
    await assertFails(getDoc(doc(db, 'users/alice/scans/s1')));
  });

  it('hides everything from signed-out callers', async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, 'users/alice')));
  });

  it('never lets the app change credits or scan records', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertFails(updateDoc(doc(db, 'users/alice'), { aiCredits: 1000 }));
    await assertFails(setDoc(doc(db, 'users/alice/scans/s2'), { status: 'succeeded' }));
    await assertFails(setDoc(doc(db, 'users/newbie'), { aiCredits: 1000 }));
  });

  it('keeps settings private', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertFails(getDoc(doc(db, 'config/scanning')));
    await assertFails(setDoc(doc(db, 'config/scanning'), { enabled: true }));
  });
});
