// Request settings for Gemini, kept free of SDK imports so they can be tested.

import { BILL_RESPONSE_SCHEMA } from './bill.ts';

export const DEFAULT_MODEL = 'gemini-2.5-flash';

/**
 * Structured JSON output, no creativity, and no "thinking" on models where it
 * can be switched off: thinking adds seconds and output tokens to each scan
 * without helping receipt reading.
 */
export function buildGenerateConfig(model: string, timeoutMs: number) {
  const thinkingOff = /^gemini-2\.5-/.test(model);
  return {
    temperature: 0,
    responseMimeType: 'application/json',
    responseSchema: BILL_RESPONSE_SCHEMA,
    ...(thinkingOff ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
    httpOptions: { timeout: timeoutMs },
  };
}
