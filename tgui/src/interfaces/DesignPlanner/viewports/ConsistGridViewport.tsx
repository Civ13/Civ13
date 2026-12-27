import { useState } from 'react';
import { Button, NoticeBox } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import type {
  ConsistCarState,
  ConsistData,
  DesignPlannerCatalog,
  GridData,
  PlannerLayerId,
} from '../types';
import { GridCanvasViewport } from './GridCanvasViewport';

export type ConsistGridViewportProps = {
  catalog?: DesignPlannerCatalog;
  consist?: ConsistData;
  selectedPart: string;
  direction: number;
  selectedSkin: string;
  layers: Record<PlannerLayerId, boolean>;
  highlightedCells: Set<string>;
  interactive: boolean;
  onChangeConsist: (next: ConsistData) => void;
};

export function ConsistGridViewport(props: ConsistGridViewportProps) {
  const {
    catalog,
    consist,
    selectedPart,
    direction,
    selectedSkin,
    layers,
    highlightedCells,
    interactive,
    onChangeConsist,
  } = props;

  const cars = list(consist?.cars);
  const selectedIndex = Math.min(Math.max(0, Number(consist?.selected_car ?? 0)), Math.max(0, cars.length - 1));
  const cfg = catalog?.consist;
  const maxCars = Number(cfg?.max_cars ?? 16);
  const maxTiles = Number(cfg?.max_tiles ?? 120);
  const customWidth = Number(cfg?.custom_width ?? 3);
  const customLengths = list(cfg?.custom_lengths).length ? list(cfg?.custom_lengths).map(Number) : [4, 8];
  const stockCars = list(cfg?.stock_cars);

  const [stockPick, setStockPick] = useState(str(stockCars[0]?.key ?? 'loco_steam'));

  const totalTiles = cars.reduce((sum, car) => sum + Number(car.length ?? car.grid?.height ?? 4), 0);

  const updateCars = (nextCars: ConsistCarState[], nextSelected = selectedIndex) => {
    onChangeConsist({
      cars: nextCars,
      selected_car: Math.min(Math.max(0, nextSelected), Math.max(0, nextCars.length - 1)),
    });
  };

  const addStockCar = () => {
    if (!interactive || cars.length >= maxCars) return;
    const found = stockCars.find(c => str(c.key) === stockPick);
    const nextCar: ConsistCarState = {
      id: `car-${Date.now()}-${cars.length + 1}`,
      kind: str(found?.key ?? stockPick),
      name: str(found?.name ?? stockPick),
      custom: 0,
      length: Number(found?.length ?? 4),
    };
    updateCars([...cars, nextCar], cars.length);
  };

  const addCustomCar = (carLength: number) => {
    if (!interactive || cars.length >= maxCars) return;
    const nextCar: ConsistCarState = {
      id: `custom-${Date.now()}-${cars.length + 1}`,
      kind: 'custom',
      name: carLength >= 8 ? 'Bogie custom car' : 'Custom car',
      custom: 1,
      length: carLength,
      floor: 'w',
      grid: { width: customWidth, height: carLength, cells: {} },
    };
    updateCars([...cars, nextCar], cars.length);
  };

  const moveCar = (index: number, delta: number) => {
    if (!interactive) return;
    const target = index + delta;
    if (target < 0 || target >= cars.length) return;
    const next = [...cars];
    const [moved] = next.splice(index, 1);
    next.splice(target, 0, moved);
    updateCars(next, target);
  };

  const removeCar = (index: number) => {
    if (!interactive || index < 0 || index >= cars.length) return;
    const next = cars.filter((_, i) => i !== index);
    updateCars(next, Math.max(0, index - 1));
  };

  const selectedCar = cars[selectedIndex];
  const updateSelectedCarGrid = (nextGrid: GridData) => {
    if (!selectedCar) return;
    const nextCars = cars.map((car, i) => (i === selectedIndex ? { ...car, grid: nextGrid } : car));
    updateCars(nextCars, selectedIndex);
  };

  const customCatalog: DesignPlannerCatalog | undefined = catalog
    ? {
        ...catalog,
        width: customWidth,
        height: Number(selectedCar?.length ?? selectedCar?.grid?.height ?? 4),
        decks: [{ id: 0, label: 'Car deck' }],
        grid: { supports_box: 1, supports_mirror: 1, supports_edges: 1, supports_ghost_below: 0, origin_one_based: 1 },
      }
    : undefined;

  return (
    <div className="dp-consist-vp" data-viewport="consist">
      <div className="dp-vp-toolbar" role="toolbar" aria-label="Train consist controls">
        <div className="dp-btn-group">
          {stockCars.length > 0 && (
            <>
              <label className="dp-inline-field">
                <span>Stock car</span>
                <select
                  aria-label="Stock car to add"
                  disabled={!interactive}
                  value={stockPick}
                  onChange={event => setStockPick(event.target.value)}
                >
                  {stockCars.map(car => (
                    <option key={str(car.key)} value={str(car.key)}>
                      {str(car.name) || str(car.key)} ({Number(car.length ?? 4)}t)
                    </option>
                  ))}
                </select>
              </label>
              <Button disabled={!interactive || cars.length >= maxCars} onClick={addStockCar}>
                Add stock car
              </Button>
            </>
          )}
          {customLengths.map(len => (
            <Button key={len} disabled={!interactive || cars.length >= maxCars} onClick={() => addCustomCar(len)}>
              Add {len}-tile custom
            </Button>
          ))}
        </div>
        <div className="dp-consist-caps">
          <Pill tone={cars.length > maxCars ? 'warn' : 'plain'}>
            {cars.length} / {maxCars} cars
          </Pill>
          <Pill tone={totalTiles > maxTiles ? 'warn' : 'plain'}>
            {totalTiles} / {maxTiles} tiles
          </Pill>
        </div>
      </div>

      <div className="dp-consist-strip" role="list" aria-label="Train consist front to back">
        {cars.length === 0 ? (
          <NoticeBox>No cars in this train yet. Add a locomotive or custom car above.</NoticeBox>
        ) : (
          cars.map((car, i) => {
            const carNum = String(i + 1);
            const selected = i === selectedIndex;
            const highlighted = highlightedCells.has(carNum);
            return (
              <div
                key={str(car.id ?? i)}
                role="listitem"
                className={`dp-car-card${selected ? ' dp-car-selected' : ''}${highlighted ? ' dp-car-lit' : ''}`}
              >
                <button
                  type="button"
                  className="dp-car-main"
                  aria-current={selected ? 'true' : undefined}
                  onClick={() => updateCars(cars, i)}
                >
                  <span className="dp-car-num">#{i + 1}</span>
                  <strong>{str(car.name) || str(car.kind)}</strong>
                  <small>
                    {car.custom ? 'Custom' : 'Stock'} - {Number(car.length ?? car.grid?.height ?? 4)} tiles
                  </small>
                </button>
                <div className="dp-car-actions">
                  <Button disabled={!interactive || i === 0} onClick={() => moveCar(i, -1)}>
                    &lt;
                  </Button>
                  <Button disabled={!interactive || i === cars.length - 1} onClick={() => moveCar(i, 1)}>
                    &gt;
                  </Button>
                  <Button disabled={!interactive} onClick={() => removeCar(i)}>
                    Remove
                  </Button>
                </div>
              </div>
            );
          })
        )}
      </div>

      {selectedCar ? (
        selectedCar.custom ? (
          <div className="dp-consist-custom">
            <h3>Custom car #{selectedIndex + 1}: {str(selectedCar.name) || 'Custom car'}</h3>
            <GridCanvasViewport
              catalog={customCatalog}
              grid={selectedCar.grid ?? { width: customWidth, height: Number(selectedCar.length ?? 4), cells: {} }}
              activeDeck={0}
              selectedPart={selectedPart}
              direction={direction}
              selectedSkin={selectedSkin}
              layers={layers}
              highlightedCells={new Set<string>()}
              interactive={interactive}
              compact
              onChangeGrid={updateSelectedCarGrid}
              onChangeDeck={() => {}}
            />
          </div>
        ) : (
          <p className="dp-hint">
            Car #{selectedIndex + 1} ({str(selectedCar.name) || str(selectedCar.kind)}) is a stock car. Add or select a custom car to edit its floor, walls and fittings.
          </p>
        )
      ) : null}
    </div>
  );
}
