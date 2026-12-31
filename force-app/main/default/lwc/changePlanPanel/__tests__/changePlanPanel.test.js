import { createElement } from 'lwc';
import ChangePlanPanel from 'c/changePlanPanel';
import startValidation from '@salesforce/apex/ApiVersionUpdaterController.startValidation';
import checkValidation from '@salesforce/apex/ApiVersionUpdaterController.checkValidation';

jest.mock('@salesforce/apex/ApiVersionUpdaterController.startValidation', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.checkValidation', () => ({ default: jest.fn() }), { virtual: true });

const item = (n) => ({ id: `item${n}`, fullName: `Class${n}`, artifactType: 'ApexClass', eligibility: 'Eligible', applyStatus: 'Pending' });

async function validate(count) {
    const element = createElement('c-change-plan-panel', { is: ChangePlanPanel });
    element.changePlan = { id: 'plan1', status: 'Draft' };
    element.changeItems = Array.from({ length: count }, (_, n) => item(n));
    const finished = new Promise((resolve) => {
        element.addEventListener('validationcomplete', (event) => resolve(event.detail));
    });
    document.body.appendChild(element);
    await Promise.resolve();
    [...element.shadowRoot.querySelectorAll('lightning-button')]
        .find((b) => (b.label || '').startsWith('Validate Selected'))
        .click();
    await jest.advanceTimersByTimeAsync(20000);
    return finished;
}

describe('c-change-plan-panel risk groups', () => {
    const behind = (n, gap, extra = {}) => ({ ...item(n), currentApiVersion: 68 - gap, targetApiVersion: 68, warnings: [], ...extra });

    async function render(changeItems, props = {}) {
        const element = createElement('c-change-plan-panel', { is: ChangePlanPanel });
        Object.assign(element, { changePlan: { id: 'plan1', status: 'Draft' }, changeItems, ...props });
        document.body.appendChild(element);
        await Promise.resolve();
        return element;
    }
    const button = (element, label) => [...element.shadowRoot.querySelectorAll('lightning-button')].find((b) => b.label === label);
    const riskButton = (element, risk) => element.shadowRoot.querySelector(`lightning-button[data-risk="${risk}"]`);
    const selected = (element) => element.shadowRoot.querySelector('lightning-datatable').selectedRows;

    afterEach(() => {
        document.body.replaceChildren();
        jest.resetAllMocks();
    });

    it('selects only low-risk components to begin with', async () => {
        const element = await render([
            behind(0, 5), behind(1, 5, { warnings: ['Check sharing'] }), behind(2, 6), behind(3, 11), behind(4, 1, { applyStatus: 'Applied' })
        ]);
        expect(selected(element)).toEqual(['item0']);
        riskButton(element, 'Medium').click();
        await Promise.resolve();
        expect(selected(element)).toEqual(['item1', 'item2']);
        riskButton(element, 'High').click();
        await Promise.resolve();
        expect(selected(element)).toEqual(['item3']);
    });

    it('never selects more than one run can deploy', async () => {
        const element = await render(Array.from({ length: 130 }, (_, n) => behind(n, 1)));
        expect(selected(element)).toHaveLength(100);
        expect(riskButton(element, 'Low').label).toBe('Select first 100');
    });

    it('offers larger jumps when components are too far behind', async () => {
        const element = await render([behind(0, 20, { eligibility: 'Blocked', blockReason: '20 versions behind; your limit is 6 at a time.' })]);
        const handler = jest.fn();
        element.addEventListener('allowlargejumps', handler);
        element.shadowRoot.querySelector('[data-id="allow-jumps"]').click();
        expect(handler).toHaveBeenCalledTimes(1);
    });

    it.each([true, false])('starts the backup switch at the saved setting (%s)', async (createBackup) => {
        startValidation.mockResolvedValue({ submittedKeys: [], skippedKeys: ['item0'], errors: {} });
        const element = await render([behind(0, 1)], { createBackup });
        const handler = jest.fn();
        element.addEventListener('executeplan', handler);
        button(element, 'Validate Selected (1)').click();
        await new Promise(process.nextTick);
        button(element, 'Deploy Selected (1)').click();
        await Promise.resolve();
        button(element, 'Deploy Now').click();
        expect(handler.mock.calls[0][0].detail.createBackup).toBe(createBackup);
    });
});

describe('c-change-plan-panel validation', () => {
    beforeEach(() => {
        jest.useFakeTimers();
        startValidation.mockImplementation(async ({ selectedItemIds }) => ({
            containerId: 'c1', requestId: 'r1', submittedKeys: selectedItemIds, skippedKeys: [], errors: {}
        }));
    });

    afterEach(() => {
        document.body.replaceChildren();
        jest.useRealTimers();
        jest.resetAllMocks();
    });

    it('sends items in groups of 20 and polls until each group finishes', async () => {
        checkValidation.mockResolvedValueOnce({ isFinished: false }).mockResolvedValue({ isFinished: true, errors: {} });
        const detail = await validate(45);
        expect(startValidation.mock.calls.map(([args]) => args.selectedItemIds.length)).toEqual([20, 20, 5]);
        expect(checkValidation).toHaveBeenCalledTimes(4);
        expect(detail.validatedCount).toBe(45);
    });

    it('never reports an item with an error as validated', async () => {
        checkValidation.mockResolvedValue({ isFinished: true, errors: { item1: 'Line 3: Variable does not exist' } });
        const detail = await validate(3);
        expect(detail.selectedIds).toEqual(['item0', 'item2']);
        expect(detail.errors.item1).toContain('Line 3');
    });
});
