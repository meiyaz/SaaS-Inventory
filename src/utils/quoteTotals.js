const num = (v) => parseFloat(v) || 0;
const toPaise = (n) => Math.round((n + Number.EPSILON) * 100) / 100;

export const DEFAULT_GST = 18;

/**
 * Reads a saved tax rate. 0 is a real rate, only a missing one falls back to the default.
 */
export const taxRate = (value, fallback = DEFAULT_GST) => {
    if (value === null || value === undefined || String(value).trim() === '') return fallback;
    const rate = Number(value);
    return Number.isFinite(rate) ? rate : fallback;
};

/**
 * Works out a quotation: items + extras, less discount, plus GST.
 */
export const quoteTotals = ({ lineItems = [], cablingCost, laborCost, otherCost, discountPct, gstRate }) => {
    const itemsValue = toPaise(lineItems.reduce((sum, i) => sum + num(i.unit_sell_price) * (parseInt(i.quantity, 10) || 1), 0));
    const extras = toPaise(num(cablingCost) + num(laborCost) + num(otherCost));
    const subTotal = toPaise(itemsValue + extras);
    const discount = toPaise(subTotal * num(discountPct) / 100);
    const afterDiscount = toPaise(subTotal - discount);
    const gst = toPaise(afterDiscount * num(gstRate) / 100);
    return { itemsValue, extras, subTotal, discount, afterDiscount, gst, grandTotal: toPaise(afterDiscount + gst) };
};
