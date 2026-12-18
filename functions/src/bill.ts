// The bill shape returned to the app. It matches GeminiParsedBill in
// lib/models/bill_models.dart, so the app's existing parsing keeps working.

export interface BillItemJson {
  description: string;
  quantity: number;
  unitPrice: number | null;
  totalPrice: number;
}

export interface ChargeJson {
  description: string;
  amount: number;
}

export interface ParsedBillJson {
  items: BillItemJson[];
  subtotal: number | null;
  discounts: ChargeJson[];
  taxes: ChargeJson[];
  serviceCharges: ChargeJson[];
  otherCharges: ChargeJson[];
  grandTotal: number | null;
  currency: string;
}

// Gemini's structured-output schema (OpenAPI subset). Type names are the
// string values of the SDK's `Type` enum, so this module needs no imports.
const charges = {
  type: 'ARRAY',
  items: {
    type: 'OBJECT',
    properties: {
      description: { type: 'STRING' },
      amount: { type: 'NUMBER' },
    },
    required: ['description', 'amount'],
  },
};

export const BILL_RESPONSE_SCHEMA = {
  type: 'OBJECT',
  properties: {
    items: {
      type: 'ARRAY',
      items: {
        type: 'OBJECT',
        properties: {
          description: { type: 'STRING' },
          quantity: { type: 'INTEGER' },
          unitPrice: { type: 'NUMBER', nullable: true },
          totalPrice: { type: 'NUMBER' },
        },
        required: ['description', 'quantity', 'totalPrice'],
      },
    },
    subtotal: { type: 'NUMBER', nullable: true },
    discounts: charges,
    taxes: charges,
    serviceCharges: charges,
    otherCharges: charges,
    grandTotal: { type: 'NUMBER', nullable: true },
    currency: { type: 'STRING' },
  },
  required: [
    'items',
    'discounts',
    'taxes',
    'serviceCharges',
    'otherCharges',
    'currency',
  ],
} as const;

function toNumber(value: unknown): number | null {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null;
  if (typeof value === 'string') {
    const cleaned = value.replace(/[^0-9.-]/g, '');
    if (cleaned === '' || cleaned === '-' || cleaned === '.') return null;
    const parsed = Number(cleaned);
    return Number.isFinite(parsed) ? parsed : null;
  }
  return null;
}

function toText(value: unknown): string {
  return typeof value === 'string' ? value.trim() : '';
}

function asList(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function asRecord(value: unknown): Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

function normalizeCharges(value: unknown): ChargeJson[] {
  return asList(value).flatMap((entry) => {
    const charge = asRecord(entry);
    const amount = toNumber(charge.amount);
    if (amount === null) return [];
    return [{ description: toText(charge.description), amount }];
  });
}

/**
 * Turns whatever the model returned into a bill the app can always parse:
 * numbers are numbers, lists are lists, quantity is a whole number of at
 * least 1, and the currency is a three-letter code (USD if unknown).
 */
export function normalizeBill(raw: unknown): ParsedBillJson {
  const bill = asRecord(raw);

  const items = asList(bill.items).flatMap((entry): BillItemJson[] => {
    const item = asRecord(entry);
    const unitPrice = toNumber(item.unitPrice);
    const quantityRaw = toNumber(item.quantity);
    const quantity =
      quantityRaw !== null && quantityRaw >= 1 ? Math.round(quantityRaw) : 1;
    const totalPrice =
      toNumber(item.totalPrice) ??
      (unitPrice !== null ? unitPrice * quantity : null);
    if (totalPrice === null) return [];
    return [
      { description: toText(item.description), quantity, unitPrice, totalPrice },
    ];
  });

  const currencyRaw = toText(bill.currency).toUpperCase();
  const currency = /^[A-Z]{3}$/.test(currencyRaw) ? currencyRaw : 'USD';

  return {
    items,
    subtotal: toNumber(bill.subtotal),
    discounts: normalizeCharges(bill.discounts).map((d) => ({
      ...d,
      amount: Math.abs(d.amount),
    })),
    taxes: normalizeCharges(bill.taxes),
    serviceCharges: normalizeCharges(bill.serviceCharges),
    otherCharges: normalizeCharges(bill.otherCharges),
    grandTotal: toNumber(bill.grandTotal),
    currency,
  };
}
