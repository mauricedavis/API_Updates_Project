import { createElement } from 'lwc';
import InventoryPanel from 'c/inventoryPanel';

function render(targetVersion) {
    const element = createElement('c-inventory-panel', { is: InventoryPanel });
    Object.assign(element, { targetVersion, latestVersion: '68.0', versionOptions: [{ label: 'API 68.0', value: '68.0' }] });
    const changes = [];
    element.addEventListener('targetchange', (event) => changes.push(event.detail.targetApiVersion));
    document.body.appendChild(element);
    return { changes, find: (selector) => element.shadowRoot.querySelector(selector) };
}

describe('c-inventory-panel target version', () => {
    afterEach(() => document.body.replaceChildren());

    it('switches to the latest version in one click', () => {
        const { changes, find } = render('65.0');
        expect(find('[data-id="use-latest"]').label).toBe('Use latest (68.0)');
        find('[data-id="use-latest"]').click();
        expect(changes).toEqual(['68.0']);
    });

    it('hides the button when the target is already the latest', () => {
        expect(render('68.0').find('[data-id="use-latest"]')).toBeNull();
    });

    it('reports a version chosen from the list', () => {
        const { changes, find } = render('68.0');
        find('lightning-combobox').dispatchEvent(
            new CustomEvent('change', { detail: { value: '66.0' } })
        );
        expect(changes).toEqual(['66.0']);
    });
});
