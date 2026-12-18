// The scanReceipt flow, with Firestore and Gemini passed in so it can be
// tested with fakes.

import type { ParsedBillJson } from './bill.ts';
import { ScanError, type ScanErrorCode } from './errors.ts';
import type { DenyReason, Reservation } from './limits.ts';

/** Largest accepted image, as base64 characters (about 7.5 MB of image). */
export const MAX_IMAGE_BASE64_CHARS = 10_000_000;

export const ALLOWED_MIME_TYPES = [
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/heic',
  'image/heif',
] as const;

export interface ScanImage {
  data: string;
  mimeType: string;
}

export interface CreditStore {
  /** Checks limits and credits and records a pending scan, atomically. */
  reserve(uid: string, scanId: string, nowMs: number): Promise<Reservation>;
  /** Marks the scan done. */
  complete(uid: string, scanId: string, itemCount: number): Promise<void>;
  /** Marks the scan failed and gives back its credit, if one was spent. */
  refund(uid: string, scanId: string, error: string): Promise<void>;
}

export interface BillParser {
  readonly model: string;
  parse(image: ScanImage): Promise<ParsedBillJson>;
}

export interface ScanDeps {
  store: CreditStore;
  parser: BillParser;
  newScanId: () => string;
  now: () => number;
  log: (message: string, fields: Record<string, unknown>) => void;
}

export interface ScanResult {
  bill: ParsedBillJson;
  /** Credits left after this scan. */
  aiCredits: number;
  /** Whether this scan spent a credit. */
  charged: boolean;
}

const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/;

/** Validates the request body: `{ image: <base64>, mimeType?: string }`. */
export function parseScanRequest(data: unknown): ScanImage {
  const body = (typeof data === 'object' && data !== null ? data : {}) as Record<
    string,
    unknown
  >;
  const image = body.image;
  if (typeof image !== 'string' || image.length === 0) {
    throw new ScanError(
      'invalid-argument',
      'missing-image',
      'No receipt image was sent.',
    );
  }
  if (image.length > MAX_IMAGE_BASE64_CHARS) {
    throw new ScanError(
      'invalid-argument',
      'image-too-large',
      'That photo is too large. Please try a smaller one.',
    );
  }
  if (image.length % 4 !== 0 || !BASE64.test(image)) {
    throw new ScanError(
      'invalid-argument',
      'bad-image',
      'The receipt image could not be read.',
    );
  }
  const mimeType = body.mimeType ?? 'image/jpeg';
  if (
    typeof mimeType !== 'string' ||
    !(ALLOWED_MIME_TYPES as readonly string[]).includes(mimeType)
  ) {
    throw new ScanError(
      'invalid-argument',
      'unsupported-type',
      'Please use a JPEG, PNG, WebP or HEIC photo.',
    );
  }
  return { data: image, mimeType };
}

const DENIALS: Record<DenyReason, [ScanErrorCode, string]> = {
  disabled: ['unavailable', 'AI scanning is paused right now. Please try again later.'],
  blocked: ['permission-denied', 'AI scanning is not available for this account.'],
  'burst-limit': ['resource-exhausted', 'Too many scans in a row. Please wait a minute and try again.'],
  'daily-limit': ['resource-exhausted', "You've reached today's AI scan limit. Please try again tomorrow."],
  'no-credits': ['failed-precondition', 'You have no AI scans left.'],
};

class NoItemsError extends Error {
  constructor() {
    super('No items found on the receipt');
  }
}

/**
 * Runs one AI scan for a signed-in user. A scan is reserved (limits checked,
 * credit spent) before Gemini is called, and refunded if reading the receipt
 * fails or finds no items.
 */
export async function runScan(
  deps: ScanDeps,
  uid: string | undefined,
  data: unknown,
): Promise<ScanResult> {
  if (!uid) {
    throw new ScanError(
      'unauthenticated',
      'signed-out',
      'Please restart the app and try again.',
    );
  }
  const image = parseScanRequest(data);

  const scanId = deps.newScanId();
  const reservation = await deps.store.reserve(uid, scanId, deps.now());
  if (!reservation.ok) {
    deps.log('scan refused', { uid, reason: reservation.reason });
    const [code, message] = DENIALS[reservation.reason];
    throw new ScanError(code, reservation.reason, message);
  }

  let bill: ParsedBillJson;
  try {
    bill = await deps.parser.parse(image);
    if (bill.items.length === 0) throw new NoItemsError();
  } catch (error) {
    const noItems = error instanceof NoItemsError;
    const message = error instanceof Error ? error.message : String(error);
    deps.log('scan failed', { uid, scanId, model: deps.parser.model, message });
    try {
      await deps.store.refund(uid, scanId, message);
    } catch (refundError) {
      deps.log('refund failed', { uid, scanId, error: String(refundError) });
    }
    throw noItems
      ? new ScanError(
          'failed-precondition',
          'no-items',
          "Couldn't find any items on that receipt. Your AI scan was not used.",
        )
      : new ScanError(
          'unavailable',
          'scan-failed',
          "Couldn't read that receipt. Your AI scan was not used. Please try again.",
        );
  }

  await deps.store.complete(uid, scanId, bill.items.length);
  return {
    bill,
    aiCredits: reservation.next.aiCredits,
    charged: reservation.charged,
  };
}
