import { createElement } from 'lwc';
import ApiVersionUpdater from 'c/apiVersionUpdater';
import checkSetupStatus from '@salesforce/apex/ToolingApiService.checkSetupStatus';
import getSettings from '@salesforce/apex/ApiVersionUpdaterController.getSettings';
import saveSettings from '@salesforce/apex/ApiVersionUpdaterController.saveSettings';
import getOrgContext from '@salesforce/apex/ApiVersionUpdaterController.getOrgContext';
import getAvailableApiVersions from '@salesforce/apex/ApiVersionUpdaterController.getAvailableApiVersions';
import getSupportedComponentTypes from '@salesforce/apex/ApiVersionUpdaterController.getSupportedComponentTypes';
import getInventoryCounts from '@salesforce/apex/ApiVersionUpdaterController.getInventoryCounts';
import getVersionDistribution from '@salesforce/apex/ApiVersionUpdaterController.getVersionDistribution';
import getComplianceMetrics from '@salesforce/apex/ApiVersionUpdaterController.getComplianceMetrics';
import getRecentScans from '@salesforce/apex/ApiVersionUpdaterController.getRecentScans';
import getCurrentSession from '@salesforce/apex/ApiVersionUpdaterController.getCurrentSession';
import getScanStatus from '@salesforce/apex/ApiVersionUpdaterController.getScanStatus';
import getFindingsByScan from '@salesforce/apex/ApiVersionUpdaterController.getFindingsByScan';
import getFindingsSummary from '@salesforce/apex/ApiVersionUpdaterController.getFindingsSummary';
import getNonCompliantComponents from '@salesforce/apex/ApiVersionUpdaterController.getNonCompliantComponents';

jest.mock('@salesforce/apex/ToolingApiService.checkSetupStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getSettings', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.saveSettings', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getOrgContext', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getAvailableApiVersions', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getSupportedComponentTypes', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getInventoryCounts', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getVersionDistribution', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getComplianceMetrics', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getRecentScans', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getCurrentSession', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getScanStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getFindingsByScan', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getFindingsSummary', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ApiVersionUpdaterController.getNonCompliantComponents', () => ({ default: jest.fn() }), { virtual: true });

const SETTINGS = {
    includedTypes: ['ApexClass'], scopePolicy: 'CustomOnly', targetApiVersion: '65.0',
    incrementPolicy: 'IncrementalOnly', maxDeltaPerDeploy: 6, enableRollbackStorage: true
};

const flush = async () => {
    for (let i = 0; i < 5; i++) {
        // eslint-disable-next-line no-await-in-loop
        await new Promise(process.nextTick);
    }
};

async function render(session = { workflowStep: 0 }) {
    getCurrentSession.mockResolvedValue(session);
    const element = createElement('c-api-version-updater', { is: ApiVersionUpdater });
    document.body.appendChild(element);
    await flush();
    return element.shadowRoot;
}

describe('c-api-version-updater', () => {
    beforeEach(() => {
        jest.spyOn(console, 'log').mockImplementation(() => {});
        checkSetupStatus.mockResolvedValue({ isConfigured: true });
        getSettings.mockResolvedValue(SETTINGS);
        saveSettings.mockImplementation(async ({ settingsJson }) => JSON.parse(settingsJson));
        getOrgContext.mockResolvedValue({ orgName: 'Test', isSandbox: true });
        getAvailableApiVersions.mockResolvedValue(['68.0', '67.0', '66.0', '65.0']);
        getSupportedComponentTypes.mockResolvedValue(['ApexClass']);
        getInventoryCounts.mockResolvedValue({ ApexClass: 1 });
        getVersionDistribution.mockResolvedValue({ '60.0': 1 });
        getComplianceMetrics.mockResolvedValue(null);
        getRecentScans.mockResolvedValue([]);
    });

    afterEach(() => {
        document.body.replaceChildren();
        jest.restoreAllMocks();
        jest.resetAllMocks();
    });

    it('saves a target chosen on the dashboard and measures against it', async () => {
        const root = await render();
        root.querySelector('c-inventory-panel').shadowRoot.querySelector('[data-id="use-latest"]').click();
        await flush();
        expect(JSON.parse(saveSettings.mock.calls[0][0].settingsJson)).toEqual({ ...SETTINGS, targetApiVersion: '68.0' });
        expect(getComplianceMetrics).toHaveBeenLastCalledWith({ targetApiVersion: 68, scopePolicy: 'CustomOnly' });
        expect(root.querySelector('c-inventory-panel').targetVersion).toBe('68.0');
    });

    it('discards changes when settings are cancelled', async () => {
        const root = await render();
        const button = (label) => [...root.querySelectorAll('lightning-button, lightning-button-icon')]
            .find((b) => b.label === label || b.title === label);
        const backup = () => [...root.querySelectorAll('lightning-input')].find((i) => i.name === 'enableRollbackStorage');
        button('Settings').click();
        await flush();
        backup().checked = false;
        backup().dispatchEvent(new CustomEvent('change'));
        await flush();
        button('Cancel').click();
        await flush();
        button('Settings').click();
        await flush();
        expect(backup().checked).toBe(true);
        expect(saveSettings).not.toHaveBeenCalled();
    });

    it('says when a scan was too large to check source', async () => {
        getScanStatus.mockResolvedValue({ status: 'Completed', summary: { sourceChecked: false } });
        getFindingsByScan.mockResolvedValue([]);
        getFindingsSummary.mockResolvedValue({});
        getNonCompliantComponents.mockResolvedValue({ totalCount: 0, targetApiVersion: 65, countByType: {}, byType: {} });
        const root = await render({ workflowStep: 1, currentScanId: 's1' });
        root.querySelector('c-status-summary-card').dispatchEvent(new CustomEvent('viewfindings'));
        await flush();
        const warning = root.querySelector('c-findings-panel').shadowRoot.querySelector('[data-id="source-unchecked"]');
        expect(warning.textContent).toContain('more than 500 components');
    });
});
