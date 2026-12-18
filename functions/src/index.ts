// Splitr backend. One callable function, scanReceipt, reads a receipt photo
// with Gemini and returns the bill. Only the genuine app can call it (App
// Check), only signed-in users (anonymous sign-in is enough), and each user's
// scans are limited and, once scan packs launch, paid for with credits.

import { randomUUID } from 'node:crypto';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { setGlobalOptions } from 'firebase-functions/v2';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { defineString } from 'firebase-functions/params';
import * as logger from 'firebase-functions/logger';
import { ScanError } from './errors.ts';
import { GeminiBillParser } from './gemini.ts';
import { DEFAULT_MODEL } from './gemini-config.ts';
import { runScan, type ScanDeps } from './scan.ts';
import { FirestoreCreditStore } from './store.ts';

initializeApp();

// A hard ceiling on running copies, so a bug or abuse can't scale without
// limit. Per-user limits (config/scanning) are the main protection.
setGlobalOptions({ region: 'us-central1', maxInstances: 10 });

const geminiModel = defineString('GEMINI_MODEL', { default: DEFAULT_MODEL });
const vertexLocation = defineString('VERTEX_LOCATION', {
  default: 'us-central1',
});

let deps: ScanDeps | undefined;

function getDeps(): ScanDeps {
  if (deps) return deps;
  const project = process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT;
  if (!project) throw new Error('Google Cloud project id is not set');
  deps = {
    store: new FirestoreCreditStore(getFirestore()),
    parser: new GeminiBillParser({
      project,
      location: vertexLocation.value(),
      model: geminiModel.value(),
      timeoutMs: 45_000,
    }),
    newScanId: randomUUID,
    now: Date.now,
    log: (message, fields) => logger.info(message, fields),
  };
  return deps;
}

export const scanReceipt = onCall(
  {
    enforceAppCheck: true,
    timeoutSeconds: 60,
    memory: '512MiB',
  },
  async (request) => {
    try {
      return await runScan(getDeps(), request.auth?.uid, request.data);
    } catch (error) {
      if (error instanceof ScanError) {
        throw new HttpsError(error.code, error.message, error.details);
      }
      logger.error('scanReceipt crashed', { error: String(error) });
      throw new HttpsError(
        'internal',
        'Something went wrong. Please try again.',
        { reason: 'internal' },
      );
    }
  },
);
