// Errors the scan flow reports to the app. index.ts turns them into
// HttpsError, which the app receives as FirebaseFunctionsException with the
// same code, message and details.

export type ScanErrorCode =
  | 'unauthenticated'
  | 'invalid-argument'
  | 'permission-denied'
  | 'resource-exhausted'
  | 'failed-precondition'
  | 'unavailable'
  | 'internal';

export class ScanError extends Error {
  readonly code: ScanErrorCode;
  readonly details: { reason: string };

  constructor(code: ScanErrorCode, reason: string, message: string) {
    super(message);
    this.name = 'ScanError';
    this.code = code;
    this.details = { reason };
  }
}
