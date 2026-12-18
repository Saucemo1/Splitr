import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';
import type { ParsedBillJson } from '../../src/bill.ts';
import { ScanError } from '../../src/errors.ts';
import {
  DEFAULT_CONFIG,
  planReservation,
  readUserState,
  type ScanConfig,
  type UserScanState,
} from '../../src/limits.ts';
import {
  MAX_IMAGE_BASE64_CHARS,
  parseScanRequest,
  runScan,
  type BillParser,
  type CreditStore,
  type ScanDeps,
} from '../../src/scan.ts';

const IMAGE = Buffer.from('fake receipt photo').toString('base64');

const BILL: ParsedBillJson = {
  items: [{ description: 'Burger', quantity: 1, unitPrice: 10, totalPrice: 10 }],
  subtotal: 10,
  discounts: [],
  taxes: [],
  serviceCharges: [],
  otherCharges: [],
  grandTotal: 10,
  currency: 'USD',
};

/** An in-memory CreditStore with the same rules as the Firestore one. */
class FakeStore implements CreditStore {
  config: ScanConfig = { ...DEFAULT_CONFIG };
  users = new Map<string, UserScanState>();
  scans = new Map<string, { status: string; charged: boolean; uid: string }>();

  user(uid: string) {
    return this.users.get(uid) ?? readUserState(undefined);
  }

  async reserve(uid: string, scanId: string, nowMs: number) {
    const result = planReservation(this.user(uid), this.config, nowMs);
    if (result.ok) {
      this.users.set(uid, result.next);
      this.scans.set(scanId, { status: 'pending', charged: result.charged, uid });
    }
    return result;
  }

  async complete(_uid: string, scanId: string) {
    this.scans.get(scanId)!.status = 'succeeded';
  }

  async refund(uid: string, scanId: string) {
    const scan = this.scans.get(scanId)!;
    if (scan.charged) {
      const user = this.user(uid);
      this.users.set(uid, { ...user, aiCredits: user.aiCredits + 1 });
    }
    scan.status = scan.charged ? 'refunded' : 'failed';
  }
}

class FakeParser implements BillParser {
  readonly model = 'fake-model';
  calls = 0;
  result: ParsedBillJson | Error = BILL;

  async parse() {
    this.calls++;
    if (this.result instanceof Error) throw this.result;
    return this.result;
  }
}

let store: FakeStore;
let parser: FakeParser;
let deps: ScanDeps;
let nextId = 0;

beforeEach(() => {
  store = new FakeStore();
  parser = new FakeParser();
  deps = {
    store,
    parser,
    newScanId: () => `scan-${++nextId}`,
    now: () => Date.UTC(2026, 11, 19, 12),
    log: () => {},
  };
});

async function rejectsWith(promise: Promise<unknown>, code: string, reason: string) {
  await assert.rejects(promise, (error: unknown) => {
    assert.ok(error instanceof ScanError);
    assert.equal(error.code, code);
    assert.equal(error.details.reason, reason);
    return true;
  });
}

describe('parseScanRequest', () => {
  it('accepts a base64 image and defaults to JPEG', () => {
    assert.deepEqual(parseScanRequest({ image: IMAGE }), {
      data: IMAGE,
      mimeType: 'image/jpeg',
    });
  });

  it('rejects a missing, oversized, malformed or unsupported image', () => {
    const cases: [unknown, string][] = [
      [undefined, 'missing-image'],
      [{ image: '' }, 'missing-image'],
      [{ image: 'A'.repeat(MAX_IMAGE_BASE64_CHARS + 4) }, 'image-too-large'],
      [{ image: 'not base64!' }, 'bad-image'],
      [{ image: IMAGE, mimeType: 'application/pdf' }, 'unsupported-type'],
    ];
    for (const [data, reason] of cases) {
      assert.throws(
        () => parseScanRequest(data),
        (error: unknown) =>
          error instanceof ScanError && error.details.reason === reason,
        reason,
      );
    }
  });
});

describe('runScan', () => {
  it('returns the bill and records a successful scan', async () => {
    const result = await runScan(deps, 'u1', { image: IMAGE });
    assert.deepEqual(result, { bill: BILL, aiCredits: 0, charged: false });
    assert.equal(store.scans.get('scan-' + nextId)?.status, 'succeeded');
    assert.equal(store.user('u1').totalScans, 1);
  });

  it('spends a credit when credits are required', async () => {
    store.config.requireCredits = true;
    store.users.set('u1', { ...readUserState(undefined), aiCredits: 3 });
    const result = await runScan(deps, 'u1', { image: IMAGE });
    assert.equal(result.aiCredits, 2);
    assert.equal(result.charged, true);
  });

  it('refuses signed-out callers before doing anything', async () => {
    await rejectsWith(runScan(deps, undefined, { image: IMAGE }), 'unauthenticated', 'signed-out');
    assert.equal(parser.calls, 0);
    assert.equal(store.scans.size, 0);
  });

  it('refuses a bad request without counting or charging it', async () => {
    store.config.requireCredits = true;
    store.users.set('u1', { ...readUserState(undefined), aiCredits: 3 });
    await rejectsWith(runScan(deps, 'u1', { image: '' }), 'invalid-argument', 'missing-image');
    assert.equal(store.user('u1').aiCredits, 3);
    assert.equal(parser.calls, 0);
  });

  it('never calls Gemini when the user is out of credits', async () => {
    store.config.requireCredits = true;
    await rejectsWith(runScan(deps, 'u1', { image: IMAGE }), 'failed-precondition', 'no-credits');
    assert.equal(parser.calls, 0);
  });

  it('reports limits with a reason the app can show', async () => {
    store.config.perDayLimit = 0;
    await rejectsWith(runScan(deps, 'u1', { image: IMAGE }), 'resource-exhausted', 'daily-limit');
  });

  it('gives the credit back when Gemini fails', async () => {
    store.config.requireCredits = true;
    store.users.set('u1', { ...readUserState(undefined), aiCredits: 3 });
    parser.result = new Error('timeout');
    await rejectsWith(runScan(deps, 'u1', { image: IMAGE }), 'unavailable', 'scan-failed');
    assert.equal(store.user('u1').aiCredits, 3);
    assert.equal(store.scans.get('scan-' + nextId)?.status, 'refunded');
  });

  it('gives the credit back when no items are found', async () => {
    store.config.requireCredits = true;
    store.users.set('u1', { ...readUserState(undefined), aiCredits: 1 });
    parser.result = { ...BILL, items: [] };
    await rejectsWith(runScan(deps, 'u1', { image: IMAGE }), 'failed-precondition', 'no-items');
    assert.equal(store.user('u1').aiCredits, 1);
  });

  it('still reports the scan failure if the refund itself fails', async () => {
    parser.result = new Error('timeout');
    store.refund = async () => {
      throw new Error('firestore down');
    };
    await rejectsWith(runScan(deps, 'u1', { image: IMAGE }), 'unavailable', 'scan-failed');
  });
});
