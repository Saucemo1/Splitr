import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { normalizeBill } from '../../src/bill.ts';
import { buildGenerateConfig } from '../../src/gemini-config.ts';

describe('normalizeBill', () => {
  it('passes a well-formed bill through unchanged', () => {
    const bill = {
      items: [
        { description: 'Beer', quantity: 3, unitPrice: 5, totalPrice: 15 },
        { description: 'Burger', quantity: 1, unitPrice: null, totalPrice: 10 },
      ],
      subtotal: 25,
      discounts: [{ description: 'Happy hour', amount: 2 }],
      taxes: [{ description: 'VAT', amount: 1.8 }],
      serviceCharges: [],
      otherCharges: [],
      grandTotal: 24.8,
      currency: 'USD',
    };
    assert.deepEqual(normalizeBill(bill), bill);
  });

  it('always returns every list, even when the model leaves them out', () => {
    assert.deepEqual(normalizeBill({}), {
      items: [],
      subtotal: null,
      discounts: [],
      taxes: [],
      serviceCharges: [],
      otherCharges: [],
      grandTotal: null,
      currency: 'USD',
    });
    assert.deepEqual(normalizeBill(null).items, []);
  });

  it('turns money written as text into numbers', () => {
    const bill = normalizeBill({
      items: [{ description: 'Soup', quantity: '2', totalPrice: '$12.50' }],
      grandTotal: '12.50',
    });
    assert.deepEqual(bill.items[0], {
      description: 'Soup',
      quantity: 2,
      unitPrice: null,
      totalPrice: 12.5,
    });
    assert.equal(bill.grandTotal, 12.5);
  });

  it('fixes missing or impossible quantities to a whole number of at least 1', () => {
    const bill = normalizeBill({
      items: [
        { description: 'A', totalPrice: 1 },
        { description: 'B', quantity: 0, totalPrice: 1 },
        { description: 'C', quantity: 2.6, totalPrice: 1 },
      ],
    });
    assert.deepEqual(
      bill.items.map((i) => i.quantity),
      [1, 1, 3],
    );
  });

  it('works out a missing line total from the unit price', () => {
    const bill = normalizeBill({
      items: [{ description: 'Tea', quantity: 2, unitPrice: 3 }],
    });
    assert.equal(bill.items[0]?.totalPrice, 6);
  });

  it('drops lines with no price at all', () => {
    const bill = normalizeBill({
      items: [{ description: 'Thank you!' }, { description: 'Tea', totalPrice: 3 }],
      taxes: [{ description: 'Note' }],
    });
    assert.equal(bill.items.length, 1);
    assert.deepEqual(bill.taxes, []);
  });

  it('keeps discounts positive, as the app expects', () => {
    const bill = normalizeBill({
      discounts: [{ description: 'Coupon', amount: -4 }],
    });
    assert.equal(bill.discounts[0]?.amount, 4);
  });

  it('accepts only three-letter currency codes', () => {
    assert.equal(normalizeBill({ currency: 'eur' }).currency, 'EUR');
    assert.equal(normalizeBill({ currency: '€' }).currency, 'USD');
  });
});

describe('buildGenerateConfig', () => {
  it('asks for JSON in the bill shape, with no randomness', () => {
    const config = buildGenerateConfig('gemini-2.5-flash', 45_000);
    assert.equal(config.responseMimeType, 'application/json');
    assert.equal(config.temperature, 0);
    assert.equal(config.responseSchema.type, 'OBJECT');
    assert.deepEqual(config.httpOptions, { timeout: 45_000 });
  });

  it('switches thinking off on Gemini 2.5 models', () => {
    for (const model of ['gemini-2.5-flash', 'gemini-2.5-flash-lite']) {
      assert.deepEqual(buildGenerateConfig(model, 1).thinkingConfig, {
        thinkingBudget: 0,
      });
    }
  });

  it('leaves thinking settings alone on other models', () => {
    assert.equal(
      'thinkingConfig' in buildGenerateConfig('gemini-3.1-flash-lite', 1),
      false,
    );
  });
});
