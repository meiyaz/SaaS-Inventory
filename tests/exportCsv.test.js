// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { downloadCsv } from '../src/utils/exportCsv';

describe('downloadCsv', () => {
    let content;

    beforeEach(() => {
        vi.stubGlobal('Blob', class { constructor(parts) { content = parts.join(''); } });
        URL.createObjectURL = () => 'blob:test';
        URL.revokeObjectURL = () => {};
        vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    });

    afterEach(() => {
        vi.unstubAllGlobals();
        vi.restoreAllMocks();
    });

    it('quotes commas, quotes and new lines, and formats values', () => {
        downloadCsv('test', [{ label: 'Name', key: 'name' }, { label: 'Price', key: 'price', format: (v) => v.toFixed(2) }], [
            { name: 'Camera, 2MP "dome"', price: 10 },
            { name: null, price: -5 },
        ]);
        expect(content).toBe('\uFEFFName,Price\r\n"Camera, 2MP ""dome""",10.00\r\n,-5.00');
    });

    it('stops Excel running text as a formula', () => {
        downloadCsv('test', [{ label: 'Name', key: 'name' }], [{ name: '=1+1' }]);
        expect(content).toContain("'=1+1");
    });
});
