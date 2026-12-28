import { describe, it, expect } from 'vitest';
import { quoteTotals, taxRate } from '../src/utils/quoteTotals';

describe('quoteTotals', () => {
    const lineItems = [
        { unit_sell_price: '1499.50', quantity: 4 },
        { unit_sell_price: 250, quantity: '2' },
    ];

    it('adds items and extras, takes off the discount, then adds GST', () => {
        expect(quoteTotals({ lineItems, cablingCost: '500', laborCost: 1000, otherCost: '', discountPct: 10, gstRate: '18' })).toEqual({
            itemsValue: 6498, extras: 1500, subTotal: 7998, discount: 799.8, afterDiscount: 7198.2, gst: 1295.68, grandTotal: 8493.88,
        });
    });

    it('charges no tax at 0% GST', () => {
        const t = quoteTotals({ lineItems, discountPct: 0, gstRate: 0 });
        expect(t.gst).toBe(0);
        expect(t.grandTotal).toBe(6498);
    });

    it('is zero for an empty quotation', () => {
        expect(quoteTotals({ gstRate: 18 }).grandTotal).toBe(0);
    });

    it('keeps amounts to whole paise', () => {
        const t = quoteTotals({ lineItems: [{ unit_sell_price: 0.1, quantity: 3 }], gstRate: 5 });
        expect(t.itemsValue).toBe(0.3);
        expect(t.gst).toBe(0.02);
        expect(t.grandTotal).toBe(0.32);
    });
});

describe('taxRate', () => {
    it('keeps a saved 0%', () => {
        expect(taxRate(0)).toBe(0);
        expect(taxRate('0')).toBe(0);
    });

    it('uses 18% only when nothing was saved', () => {
        expect([null, undefined, '', '  '].map((v) => taxRate(v))).toEqual([18, 18, 18, 18]);
        expect(taxRate('12')).toBe(12);
    });
});
