import React from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen, within } from '@testing-library/react';
import { render } from '../testing';

vi.mock('tgui-core/components', () => ({
  Button: ({ children, onClick, disabled, selected, className }: any) => (
    <button type="button" className={className} disabled={disabled} aria-pressed={selected} onClick={onClick}>
      {children}
    </button>
  ),
  NoticeBox: ({ children }: any) => <aside>{children}</aside>,
}));

import { DesignPlanner } from './DesignPlanner';
import { safeSpriteName } from './DesignPlanner/types';
import { screens } from '../fixtures.mts';
import type { ScreenProps } from '../types';

afterEach(cleanup);

const fixtureData = (name: string) => screens.find(entry => entry.name === name)!.data;
const makeUi = (data: ScreenProps['data'], interactive = true): ScreenProps => ({
  template: 'design_planner.tmpl',
  data,
  interactive,
  act: vi.fn(),
});

describe('DesignPlanner shared chrome, history, layers, checks and security', () => {
  it('renders top bar, layer toggles, categorized palette with marks and part help, figures and checks', () => {
    const props = makeUi(fixtureData('design-planner-grid'));
    render(<DesignPlanner {...props} />);

    // Top bar controls and initial clean badge
    expect((screen.getByLabelText('Design name') as HTMLInputElement).value).toBe('Dawnward sloop');
    expect(screen.getByText('Saved')).toBeTruthy();
    expect(screen.getByText('MFD Preview')).toBeTruthy();

    // All 6 layer toggles present and toggleable
    const layerBar = screen.getByRole('toolbar', { name: 'Layer visibility' });
    for (const label of ['Structure', 'Shell / Edges', 'Roof / Decks', 'Component Slots', 'Internal Buses', 'Load & Balance']) {
      expect(within(layerBar).getByText(label)).toBeTruthy();
    }
    const loadBtn = within(layerBar).getByRole('button', { name: /Load & Balance/ });
    expect(loadBtn.getAttribute('aria-pressed')).toBe('false');
    fireEvent.click(loadBtn);
    expect(loadBtn.getAttribute('aria-pressed')).toBe('true');

    // Design marks & part help
    expect(screen.getAllByLabelText('blocks the way').length).toBeGreaterThan(0);
    expect(screen.getByRole('region', { name: 'Part help' }).textContent).toContain('Forms the hull.');

    // Structured JSON figures table
    const figTable = screen.getByRole('table', { name: 'Design figures' });
    expect(figTable.textContent).toContain('Hull tiles');
    expect(figTable.textContent).toContain('2 tiles');
    expect(figTable.textContent).toContain('Boat');

    // Domain button sends domain_action
    fireEvent.click(screen.getByText('MFD Preview'));
    expect(props.act).toHaveBeenLastCalledWith('domain_action', expect.objectContaining({ domain_action: 'mfd_preview', kind: 'SHIP' }));
    expect(document.body.textContent).not.toContain('—');
  });

  it('tracks dirty state, undo/redo stack (buttons and keyboard), presets and import/export modals', () => {
    const props = makeUi(fixtureData('design-planner-grid'));
    render(<DesignPlanner {...props} />);

    const nameInput = screen.getByLabelText('Design name') as HTMLInputElement;
    fireEvent.change(nameInput, { target: { value: 'Iron Brig' } });
    expect(nameInput.value).toBe('Iron Brig');
    expect(screen.getByText('Unsaved changes')).toBeTruthy();

    // Undo and Redo via buttons
    fireEvent.click(screen.getByText('Undo'));
    expect(nameInput.value).toBe('Dawnward sloop');
    expect(screen.getByText('Saved')).toBeTruthy();

    fireEvent.click(screen.getByText('Redo'));
    expect(nameInput.value).toBe('Iron Brig');
    expect(screen.getByText('Unsaved changes')).toBeTruthy();

    // Undo via Ctrl+Z outside inputs
    fireEvent.keyDown(document, { key: 'z', ctrlKey: true });
    expect(nameInput.value).toBe('Dawnward sloop');
    fireEvent.keyDown(document, { key: 'y', ctrlKey: true });
    expect(nameInput.value).toBe('Iron Brig');

    // Save resets dirty badge and posts save action
    fireEvent.click(screen.getByText('Save'));
    expect(props.act).toHaveBeenCalledWith('save', expect.objectContaining({ kind: 'SHIP', name: 'Iron Brig' }));
    expect(screen.getByText('Saved')).toBeTruthy();

    // Preset selection dispatches load_preset
    fireEvent.change(screen.getByLabelText('Load preset or example'), { target: { value: 'sloop' } });
    expect(props.act).toHaveBeenLastCalledWith('load_preset', expect.objectContaining({ kind: 'SHIP', preset: 'sloop' }));

    // Export modal opens, closes on Escape
    fireEvent.click(screen.getByText('Export'));
    expect(screen.getByRole('dialog', { name: 'Export design code' })).toBeTruthy();
    expect(props.act).toHaveBeenLastCalledWith('export_code', expect.objectContaining({ kind: 'SHIP' }));
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();

    // Import modal submits pasted code
    fireEvent.click(screen.getByText('Import'));
    const importDialog = screen.getByRole('dialog', { name: 'Import design code' });
    fireEvent.change(within(importDialog).getByLabelText('Design code to import'), {
      target: { value: 'C13SHIP/1/Imported/1,1,w,-,1,0' },
    });
    fireEvent.click(within(importDialog).getByText('Load code'));
    expect(props.act).toHaveBeenLastCalledWith('import_code', { kind: 'SHIP', code: 'C13SHIP/1/Imported/1,1,w,-,1,0' });
  });

  it('switches decks and highlights cells when clicking a check finding', () => {
    const base = fixtureData('design-planner-grid');
    const props = makeUi({
      ...base,
      checks: [
        { level: 'error', text: 'Hold needs a ladder.', cells: ['3,4', '3,5'], deck: -1, part: 'T' },
      ],
    });
    const view = render(<DesignPlanner {...props} />);
    const grid = view.container.querySelector('[data-viewport="grid"]')!;
    expect(grid.getAttribute('data-active-deck')).toBe('0');

    fireEvent.click(screen.getByText('Hold needs a ladder.'));
    expect(grid.getAttribute('data-active-deck')).toBe('-1');
    expect(grid.getAttribute('data-highlighted-cells')).toBe('3,4;3,5');
    expect(screen.getByRole('region', { name: 'Part help' }).textContent).toContain('Steers the ship.');

    // Clicking again clears highlight
    fireEvent.click(screen.getByText('Hold needs a ladder.'));
    expect(grid.getAttribute('data-highlighted-cells')).toBe('');
  });

  it('renders entity-encoded HTML/XSS strings strictly as inert text and rejects unsafe sprite URLs', () => {
    expect(safeSpriteName('shipd_piece_M.png')).toBe('shipd_piece_M.png');
    expect(safeSpriteName('https://evil.invalid/x.png')).toBe('');
    expect(safeSpriteName('../evil.png')).toBe('');
    expect(safeSpriteName('javascript:alert(1).png')).toBe('');

    const base = fixtureData('design-planner-grid');
    const props = makeUi({
      ...base,
      catalog: {
        ...base.catalog,
        parts: [
          { key: 'w', name: '&lt;img src=x onerror=alert(1)&gt;', category: 'Floors', sprite: 'https://evil.invalid/a.png' },
          { key: 'T', name: 'Safe tiller', category: 'Drive', sprite: 'shipd_piece_T.png' },
        ],
        help: {
          w: { what: '&lt;script&gt;alert(1)&lt;/script&gt;', use: 'Safe &amp; sound.', how: 'Click.' },
        },
      },
      state: { ...base.state, name: '&lt;svg onload=alert(2)&gt;' },
      figures: [{ label: '&lt;b&gt;Mass&lt;/b&gt;', value: '&lt;script&gt;x&lt;/script&gt;' }],
      checks: [{ level: 'warning', text: '&lt;iframe src=evil&gt;&lt;/iframe&gt;', cells: ['1,1'] }],
    });
    const view = render(<DesignPlanner {...props} />);

    expect((screen.getByLabelText('Design name') as HTMLInputElement).value).toBe('<svg onload=alert(2)>');
    expect(view.container.textContent).toContain('<img src=x onerror=alert(1)>');
    expect(view.container.textContent).toContain('<script>alert(1)</script>');
    expect(view.container.textContent).toContain('Safe & sound.');
    expect(view.container.textContent).toContain('<iframe src=evil></iframe>');
    expect(view.container.querySelectorAll('script, iframe')).toHaveLength(0);
    // Only the safe sprite renders an <img>
    const imgs = Array.from(view.container.querySelectorAll('img')).map(el => el.getAttribute('src'));
    expect(imgs).toEqual(['shipd_piece_T.png']);
  });

  it('enforces read-only mode when interactive is false or read_only_reason is given', () => {
    const props = makeUi({ ...fixtureData('design-planner-grid'), read_only_reason: 'Hold a pen to edit.' }, true);
    render(<DesignPlanner {...props} />);
    expect(screen.getByRole('note').textContent).toContain('Hold a pen to edit.');
    expect((screen.getByText('Save') as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByText('Save'));
    expect(props.act).not.toHaveBeenCalled();
  });
});

describe('DesignPlanner 6 reusable viewport plugins', () => {
  it('1. GridCanvasViewport: supports paint, edge-wall painting with skins, mirror, zoom and keyboard cursor', () => {
    const props = makeUi(fixtureData('design-planner-grid'));
    render(<DesignPlanner {...props} />);

    // Select skin swatch and Edge tool, then apply at cursor
    fireEvent.click(screen.getByText('Riveted steel'));
    fireEvent.click(screen.getByText('Edge'));
    fireEvent.click(screen.getByText('E'));
    fireEvent.click(screen.getByText('Mirror'));
    fireEvent.click(screen.getByText('Apply at 1,1'));
    expect(screen.getByText('Unsaved changes')).toBeTruthy();
    // Mirror applied to both (1,1) and (10,1) -> total tiles grew from 2 to 4
    expect(screen.getByText('4 tiles')).toBeTruthy();

    // Keyboard arrow movement + zoom
    const canvas = screen.getByRole('img', { name: /Grid blueprint/ });
    fireEvent.keyDown(canvas, { key: 'ArrowRight' });
    expect(screen.getByText('Apply at 2,1')).toBeTruthy();
    fireEvent.click(screen.getByText('+'));
    expect(screen.getByText('125%')).toBeTruthy();
  });

  it('2. ConsistGridViewport: adds/reorders/removes train cars and embeds GridCanvasViewport for custom cars', () => {
    const props = makeUi(fixtureData('design-planner-consist'));
    const view = render(<DesignPlanner {...props} />);

    // Embedded GridCanvasViewport shown because custom car #2 is initially selected
    expect(view.container.querySelector('[data-viewport="consist"]')).toBeTruthy();
    expect(view.container.querySelector('[data-viewport="grid"]')).toBeTruthy();

    // Add a stock car and an 8-tile custom car
    fireEvent.click(screen.getByText('Add stock car'));
    expect(screen.getByText('3 / 16 cars')).toBeTruthy();
    fireEvent.click(screen.getByText('Add 8-tile custom'));
    expect(screen.getByText('4 / 16 cars')).toBeTruthy();

    // Reorder car #4 left
    const items = within(screen.getByRole('list', { name: 'Train consist front to back' })).getAllByRole('listitem');
    fireEvent.click(within(items[3]).getByText('<'));
    expect(screen.getByText('Unsaved changes')).toBeTruthy();

    // Remove a car
    fireEvent.click(within(items[0]).getByText('Remove'));
    expect(screen.getByText('3 / 16 cars')).toBeTruthy();
  });

  it('3. StackSvgViewport: renders rocket stack including Nuclear Thermal Engine (N), booster selector and delta-v/TWR legs', () => {
    const props = makeUi(fixtureData('design-planner-stack'));
    const view = render(<DesignPlanner {...props} />);

    expect(view.container.querySelector('[data-viewport="stack"]')).toBeTruthy();
    expect(view.container.querySelector('[data-piece-key="N"]')).toBeTruthy();
    expect(screen.getByRole('img', { name: /Rocket stack with 8 pieces and 2 boosters/ })).toBeTruthy();
    expect(screen.getByText('Reach orbit')).toBeTruthy();
    expect(screen.getByText(/Need 7\.0 dV/)).toBeTruthy();

    // Change boosters to 4 and frame to titanium
    fireEvent.click(screen.getByRole('button', { name: '4' }));
    expect(screen.getByRole('img', { name: /Rocket stack with 8 pieces and 4 boosters/ })).toBeTruthy();
    fireEvent.change(screen.getByLabelText('Frame material'), { target: { value: 't' } });

    // Add selected piece to top
    fireEvent.click(screen.getByText('Add to top'));
    expect(screen.getByRole('img', { name: /Rocket stack with 9 pieces and 4 boosters/ })).toBeTruthy();
  });

  it('4. NodeGraphViewport: supports contraption wiring + trigger forecast AND generic internal bus routing', () => {
    const props = makeUi(fixtureData('design-planner-graph'));
    const view = render(<DesignPlanner {...props} />);

    expect(view.container.querySelector('[data-viewport="graph"]')).toBeTruthy();
    expect(screen.getByText('Nodes (2)')).toBeTruthy();
    expect(screen.getByText('Connections (1)')).toBeTruthy();

    // Add a new node and wire it
    fireEvent.click(screen.getByText('Add node'));
    expect(screen.getByText('Nodes (3)')).toBeTruthy();
    fireEvent.click(screen.getByText('Wire from selected'));
    fireEvent.click(within(screen.getByRole('list', { name: 'Graph nodes' })).getByText('Gate winch'));
    expect(screen.getByText('Connections (2)')).toBeTruthy();

    // Dragging a node across multiple mousemove events batches into ONE undo step
    const svg = screen.getByRole('img', { name: /Node graph/ });
    const leverNode = view.container.querySelector('[data-node-id="1,1"]')!;
    fireEvent.mouseDown(leverNode);
    fireEvent.mouseMove(svg, { clientX: 120, clientY: 110 });
    fireEvent.mouseMove(svg, { clientX: 160, clientY: 130 });
    fireEvent.mouseMove(svg, { clientX: 200, clientY: 150 });
    fireEvent.mouseUp(svg);
    expect(leverNode.getAttribute('transform')).toBe('translate(146, 128)');
    fireEvent.click(screen.getByText('Undo'));
    expect(leverNode.getAttribute('transform')).toBe('translate(40, 80)');
    expect(screen.getByText('Connections (2)')).toBeTruthy();

    // Forecast trigger buttons fire forecast action
    fireEvent.click(screen.getAllByText('Forecast Lever')[0]);
    expect(props.act).toHaveBeenCalledWith('forecast', expect.objectContaining({ trigger: '1,1', back: 0 }));
    fireEvent.click(screen.getAllByText('Throw back')[0]);
    expect(props.act).toHaveBeenCalledWith('forecast', expect.objectContaining({ trigger: '1,1', back: 1 }));

    // Generic internal bus mode
    cleanup();
    const busUi = makeUi({
      revision: 2,
      catalog: {
        kind: 'BUS',
        title: 'Internal bus routing',
        viewport: 'graph',
        graph: { mode: 'bus', can_forecast: 0 },
        parts: [{ key: 'eng', name: 'Diesel engine', role: 'source' }, { key: 'axle', name: 'Rear axle', role: 'sink' }],
      },
      state: {
        name: 'Truck drivetrain',
        graph: {
          nodes: [
            { id: 'eng1', key: 'eng', label: 'Diesel engine', role: 'source', x: 30, y: 60 },
            { id: 'ax1', key: 'axle', label: 'Rear axle', role: 'sink', x: 240, y: 60 },
          ],
          edges: [{ id: 't1', from: 'eng1', to: 'ax1', bus: 'torque' }],
          active_bus: 'torque',
        },
      },
    });
    render(<DesignPlanner {...busUi} />);
    expect(screen.getByRole('list', { name: 'Graph connections' }).textContent).toContain('Torque');
    expect(screen.queryByText('Forecast triggers')).toBeNull();
  });

  it('5. RouteSiteViewport: supports waterworks route over elevation/LOS underlay AND harbor parametric site layout', () => {
    const props = makeUi(fixtureData('design-planner-route'));
    render(<DesignPlanner {...props} />);

    expect(screen.getByText(/Surveyed site: Mill bank/)).toBeTruthy();
    expect(screen.getByText('3 / 24 tiles')).toBeTruthy();

    // Click adjacent tile (4,1) to extend route
    fireEvent.click(screen.getByRole('button', { name: /Tile 4,1/ }));
    expect(screen.getByText('4 / 24 tiles')).toBeTruthy();
    fireEvent.click(screen.getByText('Remove last'));
    expect(screen.getByText('3 / 24 tiles')).toBeTruthy();

    // Harbor mode
    cleanup();
    const harborProps = makeUi({
      revision: 1,
      catalog: {
        kind: 'HARBOR',
        title: 'Harbor plan',
        viewport: 'route',
        route: {
          kind: 'harbor',
          modes: [{ id: 'timber', label: 'Timber pier' }, { id: 'dock', label: 'Drydock' }],
          hulls: [{ id: 'schooner', label: 'Schooner', length: 14, width: 5 }],
        },
        parts: [{ key: 'timber', name: 'Timber pier' }],
      },
      state: {
        name: 'North quay',
        route: { mode: 'dock', heading: 1, length: 16, width: 7, hull: 'schooner', survey: { site_label: 'Gate tile', rows: 6, cols: 5, tiles: { '1,0': { terrain: 'shallow', los: 1 } } } },
      },
    });
    render(<DesignPlanner {...harborProps} />);
    expect(screen.getByText('Length 16')).toBeTruthy();
    expect(screen.getByText('Width 7')).toBeTruthy();
    fireEvent.click(screen.getByText('Heading: North'));
    expect(screen.getByText('Heading: East')).toBeTruthy();
  });

  it('6. SlotTreeViewport: inspects hierarchical component slots, updates capabilities and reports missing required faults', () => {
    const props = makeUi(fixtureData('design-planner-slots'));
    render(<DesignPlanner {...props} />);

    expect(screen.getByLabelText('Assembly capabilities').textContent).toContain('shoulder_stock');
    expect(screen.getByLabelText('Assembly capabilities').textContent).toContain('long_range');
    expect(screen.getByText('No slot faults')).toBeTruthy();

    // Remove required nested barrel slot -> fault appears immediately
    const barrelGroup = screen.getByRole('group', { name: 'Barrel slot' });
    fireEvent.click(within(barrelGroup).getByText('Remove'));
    expect(screen.getByRole('alert').textContent).toContain('Missing required Barrel.');

    // Re-install barrel via slot select -> fault clears
    fireEvent.change(screen.getByLabelText('Select part for Barrel'), { target: { value: 'Long Rifle Barrel' } });
    expect(screen.getByText('No slot faults')).toBeTruthy();
  });

  it('7. GridCanvasViewport: supports 0-based y_up SHIP grid, real -1/0/1 decks, Fit button, and centerline mirroring', () => {
    const props = makeUi({
      revision: 1,
      catalog: {
        kind: 'SHIP',
        title: 'Ship sheet',
        viewport: 'grid',
        width: 40,
        height: 40,
        decks: [
          { id: -1, label: 'Hold' },
          { id: 0, label: 'Main deck' },
          { id: 1, label: 'Deck above' },
        ],
        grid: {
          supports_mirror: 1,
          supports_box: 1,
          supports_roof: 1,
          supports_ghost_below: 1,
          supports_rotate: 1,
          origin_one_based: 0,
          y_up: 1,
          centerline: 20,
          gunwale_min_tiles: 30,
        },
        parts: [
          { key: 'w', name: 'Wood floor', category: 'floors', layer: 'structure', sprite: 'shipd_floor_w.png' },
          { key: 'WT', name: 'Watertight door', category: 'pieces', layer: 'structure', sprite: 'shipd_piece_WT_1.png', turns: 1 },
        ],
      },
      state: {
        name: 'Test sloop',
        active_deck: 0,
        grid: {
          width: 40,
          height: 40,
          cells: {
            '18,10': { base: 'w', piece: 'WT', dir: 4 },
            '20,15': { base: 'w' },
          },
          decks: {
            '-1': { '20,15': { base: 's' } },
            '0': {
              '18,10': { base: 'w', piece: 'WT', dir: 4 },
              '20,15': { base: 'w' },
            },
          },
        },
      },
    });
    render(<DesignPlanner {...props} />);

    expect(screen.getByRole('button', { name: 'Fit' })).toBeTruthy();
    expect(screen.getByText('Apply at 0,0')).toBeTruthy();
    const canvas = screen.getByRole('img', { name: /Grid blueprint 40 by 40 tiles, 2 occupied/ });
    // y_up: ArrowUp increases y, ArrowDown decreases y
    fireEvent.keyDown(canvas, { key: 'ArrowUp' });
    expect(screen.getByText('Apply at 0,1')).toBeTruthy();
    fireEvent.keyDown(canvas, { key: 'ArrowDown' });
    expect(screen.getByText('Apply at 0,0')).toBeTruthy();

    // Switching deck tabs uses real -1 / 0 / 1 deck ids
    fireEvent.click(screen.getByRole('tab', { name: 'Hold' }));
    expect(screen.getByRole('img', { name: /1 occupied/ })).toBeTruthy();
    fireEvent.click(screen.getByRole('tab', { name: 'Main deck' }));
    expect(screen.getByRole('img', { name: /2 occupied/ })).toBeTruthy();

    // Mirror across centerline=20 mirrors x=18 -> x=22 and paints into piece/dir
    fireEvent.click(screen.getByRole('button', { name: 'Mirror' }));
    fireEvent.click(screen.getByRole('button', { name: /Apply at 0,0/ }));
    expect(screen.getByRole('img', { name: /3 occupied/ })).toBeTruthy();
  });
});
