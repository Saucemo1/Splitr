// Keeps scan limits and credits in Firestore:
//   config/scanning           settings (see ScanConfig), editable in the console
//   users/{uid}               aiCredits, blocked, counters
//   users/{uid}/scans/{id}    one record per AI scan
// Every change runs in a transaction, so two scans at once can't spend the
// same credit.

import {
  FieldValue,
  Timestamp,
  type Firestore,
} from 'firebase-admin/firestore';
import {
  planReservation,
  readConfig,
  readUserState,
  type Reservation,
  type ScanConfig,
} from './limits.ts';
import type { CreditStore } from './scan.ts';

const CONFIG_TTL_MS = 60_000;

export class FirestoreCreditStore implements CreditStore {
  private readonly db: Firestore;
  private readonly configTtlMs: number;
  private cachedConfig: { value: ScanConfig; readAt: number } | undefined;

  constructor(db: Firestore, configTtlMs: number = CONFIG_TTL_MS) {
    this.db = db;
    this.configTtlMs = configTtlMs;
  }

  /** Reads config/scanning, cached for a minute per function instance. */
  async getConfig(nowMs: number): Promise<ScanConfig> {
    const cached = this.cachedConfig;
    if (cached && nowMs - cached.readAt < this.configTtlMs) return cached.value;
    const snapshot = await this.db.doc('config/scanning').get();
    const value = readConfig(snapshot.data());
    this.cachedConfig = { value, readAt: nowMs };
    return value;
  }

  async reserve(
    uid: string,
    scanId: string,
    nowMs: number,
  ): Promise<Reservation> {
    const config = await this.getConfig(nowMs);
    const userRef = this.db.doc(`users/${uid}`);
    const scanRef = userRef.collection('scans').doc(scanId);

    return this.db.runTransaction(async (tx) => {
      const snapshot = await tx.get(userRef);
      const result = planReservation(
        readUserState(snapshot.data()),
        config,
        nowMs,
      );
      if (!result.ok) return result;

      const { blocked: _blocked, ...counters } = result.next;
      tx.set(
        userRef,
        { ...counters, updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
      tx.create(scanRef, {
        status: 'pending',
        charged: result.charged,
        startedAt: Timestamp.fromMillis(nowMs),
      });
      return result;
    });
  }

  async complete(uid: string, scanId: string, itemCount: number) {
    await this.db.doc(`users/${uid}/scans/${scanId}`).update({
      status: 'succeeded',
      itemCount,
      finishedAt: FieldValue.serverTimestamp(),
    });
  }

  async refund(uid: string, scanId: string, error: string) {
    const userRef = this.db.doc(`users/${uid}`);
    const scanRef = userRef.collection('scans').doc(scanId);
    await this.db.runTransaction(async (tx) => {
      const scan = await tx.get(scanRef);
      if (!scan.exists || scan.get('status') !== 'pending') return;
      const charged = scan.get('charged') === true;
      if (charged) tx.update(userRef, { aiCredits: FieldValue.increment(1) });
      tx.update(scanRef, {
        status: charged ? 'refunded' : 'failed',
        error: error.slice(0, 500),
        finishedAt: FieldValue.serverTimestamp(),
      });
    });
  }
}
