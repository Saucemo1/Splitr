// Per-user scan limits and AI scan credits, as pure functions so they can be
// tested without Firebase. FirestoreCreditStore runs them inside a
// transaction.

/** Settings read from the Firestore document `config/scanning`. */
export interface ScanConfig {
  /** Master switch: false refuses every AI scan. */
  enabled: boolean;
  /**
   * When true, each AI scan spends one credit from a prepaid pack. Stays
   * false until scan packs are on sale, so today's users keep scanning.
   */
  requireCredits: boolean;
  /** Most AI scans one user can start in one minute. */
  burstPerMinute: number;
  /** Most AI scans one user can start in one UTC day. */
  perDayLimit: number;
}

export const DEFAULT_CONFIG: ScanConfig = {
  enabled: true,
  requireCredits: false,
  burstPerMinute: 10,
  perDayLimit: 50,
};

/** The scan-related fields of the Firestore document `users/{uid}`. */
export interface UserScanState {
  aiCredits: number;
  blocked: boolean;
  minuteWindowStart: number;
  minuteCount: number;
  day: string;
  dayCount: number;
  totalScans: number;
}

export type DenyReason =
  | 'disabled'
  | 'blocked'
  | 'burst-limit'
  | 'daily-limit'
  | 'no-credits';

export type Reservation =
  | { ok: true; charged: boolean; next: UserScanState }
  | { ok: false; reason: DenyReason };

const MINUTE_MS = 60_000;

function wholeNumber(value: unknown, fallback: number): number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? Math.floor(value)
    : fallback;
}

export function readConfig(raw: unknown): ScanConfig {
  const data = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<
    string,
    unknown
  >;
  return {
    enabled:
      typeof data.enabled === 'boolean' ? data.enabled : DEFAULT_CONFIG.enabled,
    requireCredits:
      typeof data.requireCredits === 'boolean'
        ? data.requireCredits
        : DEFAULT_CONFIG.requireCredits,
    burstPerMinute: wholeNumber(
      data.burstPerMinute,
      DEFAULT_CONFIG.burstPerMinute,
    ),
    perDayLimit: wholeNumber(data.perDayLimit, DEFAULT_CONFIG.perDayLimit),
  };
}

export function readUserState(raw: unknown): UserScanState {
  const data = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<
    string,
    unknown
  >;
  return {
    aiCredits: wholeNumber(data.aiCredits, 0),
    blocked: data.blocked === true,
    minuteWindowStart: wholeNumber(data.minuteWindowStart, 0),
    minuteCount: wholeNumber(data.minuteCount, 0),
    day: typeof data.day === 'string' ? data.day : '',
    dayCount: wholeNumber(data.dayCount, 0),
    totalScans: wholeNumber(data.totalScans, 0),
  };
}

/** UTC calendar day, for example "2026-12-19". */
export function dayKey(nowMs: number): string {
  return new Date(nowMs).toISOString().slice(0, 10);
}

/**
 * Decides whether a user may start an AI scan now and, if so, their state
 * after it starts. Limits are checked before credits, so a refused scan
 * never spends a credit.
 */
export function planReservation(
  state: UserScanState,
  config: ScanConfig,
  nowMs: number,
): Reservation {
  if (!config.enabled) return { ok: false, reason: 'disabled' };
  if (state.blocked) return { ok: false, reason: 'blocked' };

  const sameMinute = nowMs - state.minuteWindowStart < MINUTE_MS;
  const minuteCount = sameMinute ? state.minuteCount : 0;
  if (minuteCount >= config.burstPerMinute) {
    return { ok: false, reason: 'burst-limit' };
  }

  const today = dayKey(nowMs);
  const dayCount = state.day === today ? state.dayCount : 0;
  if (dayCount >= config.perDayLimit) {
    return { ok: false, reason: 'daily-limit' };
  }

  if (config.requireCredits && state.aiCredits < 1) {
    return { ok: false, reason: 'no-credits' };
  }

  return {
    ok: true,
    charged: config.requireCredits,
    next: {
      ...state,
      aiCredits: config.requireCredits ? state.aiCredits - 1 : state.aiCredits,
      minuteWindowStart: sameMinute ? state.minuteWindowStart : nowMs,
      minuteCount: minuteCount + 1,
      day: today,
      dayCount: dayCount + 1,
      totalScans: state.totalScans + 1,
    },
  };
}
