import { Button } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import { dirLabel, nextDir, type DesignPlannerCatalog, type RouteData, type RouteLegendItem } from '../types';

export type RouteSiteViewportProps = {
  catalog?: DesignPlannerCatalog;
  route?: RouteData;
  selectedPart: string;
  highlightedCells: Set<string>;
  interactive: boolean;
  onChangeRoute: (next: RouteData) => void;
};

const DEFAULT_LEGEND: RouteLegendItem[] = [
  { id: 'deep', glyph: 'D', label: 'Deep water', color: '#1b4965' },
  { id: 'shallow', glyph: 'S', label: 'Shallow water', color: '#2b6e8c' },
  { id: 'land', glyph: 'L', label: 'Open land', color: '#4d6b3c' },
  { id: 'solid', glyph: 'X', label: 'Solid ground', color: '#5c4b3b' },
  { id: 'trench', glyph: 'T', label: 'Dry trench', color: '#6b5336' },
  { id: 'flooded', glyph: 'F', label: 'Flooded trench', color: '#2d5c78' },
  { id: 'unseen', glyph: '?', label: 'Unseen (outside LOS)', color: '#2b241d' },
];

export function RouteSiteViewport(props: RouteSiteViewportProps) {
  const { catalog, route, selectedPart, highlightedCells, interactive, onChangeRoute } = props;

  const cfg = catalog?.route;
  const routeKind = str(cfg?.kind || (str(catalog?.kind).toUpperCase() === 'HARBOR' ? 'harbor' : 'water'));
  const isHarbor = routeKind === 'harbor';
  const side = Math.max(3, Number(cfg?.side ?? 7));
  const maxSteps = Number(cfg?.max_steps ?? 24);
  const modes = list(cfg?.modes);
  const hulls = list(cfg?.hulls);
  const legend = list(cfg?.terrain_legend).length ? list(cfg?.terrain_legend) : DEFAULT_LEGEND;
  const legendById = new Map(legend.map(item => [str(item.id), item]));

  const steps = list(route?.steps);
  const mode = str(route?.mode || modes[0]?.id || (isHarbor ? 'timber' : 'A'));
  const heading = Number(route?.heading ?? 1);
  const length = Math.max(1, Number(route?.length ?? 6));
  const width = Math.max(1, Number(route?.width ?? 1));
  const hull = str(route?.hull || hulls[0]?.id || 'schooner');
  const survey = route?.survey ?? null;
  const surveyTiles = survey?.tiles ?? {};

  const update = (next: Partial<RouteData>) => {
    onChangeRoute({
      mode,
      heading,
      length,
      width,
      hull,
      steps,
      survey,
      ...next,
    });
  };

  const clickWaterTile = (x: number, y: number) => {
    if (!interactive || isHarbor) return;
    const part = selectedPart && selectedPart !== 'x' ? selectedPart : 'C';
    const existing = steps.findIndex(s => Number(s.x) === x && Number(s.y) === y);
    if (existing >= 0) {
      if (selectedPart === 'x') {
        update({ steps: steps.filter((_, i) => i !== existing) });
      } else {
        update({ steps: steps.map((s, i) => (i === existing ? { ...s, part } : s)) });
      }
      return;
    }
    if (steps.length >= maxSteps) return;
    const last = steps[steps.length - 1];
    if (last && Math.abs(Number(last.x) - x) + Math.abs(Number(last.y) - y) !== 1) return;
    update({ steps: [...steps, { x, y, part }] });
  };

  const rows = isHarbor ? Math.max(length, Number(survey?.rows ?? length)) : side;
  const cols = isHarbor ? Math.max(width, Number(survey?.cols ?? width)) : side;
  const halfW = Math.floor((cols - 1) / 2);

  return (
    <div className="dp-route-vp" data-viewport="route" data-route-kind={routeKind}>
      <div className="dp-vp-toolbar" role="toolbar" aria-label="Route and site controls">
        {modes.length > 0 && (
          <label className="dp-inline-field">
            <span>{isHarbor ? 'Structure' : 'Network'}</span>
            <select
              aria-label={isHarbor ? 'Harbor structure type' : 'Waterworks network mode'}
              disabled={!interactive}
              value={mode}
              onChange={event => update({ mode: event.target.value, ...(isHarbor ? {} : { steps: [] }) })}
            >
              {modes.map(m => (
                <option key={str(m.id)} value={str(m.id)}>
                  {str(m.label) || str(m.id)}
                </option>
              ))}
            </select>
          </label>
        )}

        {isHarbor ? (
          <>
            {hulls.length > 0 && (mode === 'slip' || mode === 'dock') ? (
              <label className="dp-inline-field">
                <span>Hull</span>
                <select
                  aria-label="Target hull profile"
                  disabled={!interactive}
                  value={hull}
                  onChange={event => {
                    const chosen = hulls.find(h => str(h.id) === event.target.value);
                    update({
                      hull: event.target.value,
                      ...(mode === 'slip' && chosen ? { length: Number(chosen.length ?? length), width: Number(chosen.width ?? width) } : {}),
                    });
                  }}
                >
                  {hulls.map(h => (
                    <option key={str(h.id)} value={str(h.id)}>
                      {str(h.label) || str(h.id)}
                    </option>
                  ))}
                </select>
              </label>
            ) : null}

            {(mode === 'timber' || mode === 'steel' || mode === 'dock') && (
              <div className="dp-btn-group" role="group" aria-label="Length">
                <span className="dp-inline-label">Length {length}</span>
                <Button disabled={!interactive || length <= (mode === 'dock' ? 4 : 1)} onClick={() => update({ length: length - 1 })}>
                  -
                </Button>
                <Button disabled={!interactive || length >= (mode === 'dock' ? 24 : 12)} onClick={() => update({ length: length + 1 })}>
                  +
                </Button>
              </div>
            )}

            {mode === 'dock' && (
              <div className="dp-btn-group" role="group" aria-label="Width">
                <span className="dp-inline-label">Width {width}</span>
                <Button disabled={!interactive || width <= 3} onClick={() => update({ width: width - 2 })}>
                  -
                </Button>
                <Button disabled={!interactive || width >= 11} onClick={() => update({ width: width + 2 })}>
                  +
                </Button>
              </div>
            )}

            <Button disabled={!interactive} onClick={() => update({ heading: nextDir(heading) })}>
              Heading: {dirLabel(heading)}
            </Button>
          </>
        ) : (
          <div className="dp-btn-group">
            <Button disabled={!interactive || steps.length === 0} onClick={() => update({ steps: steps.slice(0, -1) })}>
              Remove last
            </Button>
            <Button disabled={!interactive || steps.length === 0} onClick={() => update({ steps: [] })}>
              Clear route
            </Button>
            <Pill tone="plain">
              {steps.length} / {maxSteps} tiles
            </Pill>
          </div>
        )}
      </div>

      <p className="dp-hint">
        {survey?.site_label
          ? `Surveyed site: ${str(survey.site_label)}${survey.heading_label ? ` (${str(survey.heading_label)})` : ''}.`
          : isHarbor
            ? 'No live site surveyed yet. Stand at the starting tile and use Survey Site to inspect terrain.'
            : 'Click adjacent tiles starting from the inlet to draw the route. Surveyed elevation and line-of-sight show underneath.'}
      </p>

      <div className="dp-route-grid-wrap">
        <table className="dp-route-grid" aria-label={isHarbor ? 'Harbor site footprint' : 'Waterworks route grid'}>
          <tbody>
            {Array.from({ length: rows }, (_, rowIdx) => {
              const coordY = rows - rowIdx; // North / furthest row at top
              return (
                <tr key={coordY}>
                  <th scope="row" className="dp-route-axis">
                    {coordY}
                  </th>
                  {Array.from({ length: cols }, (_, colIdx) => {
                    const coordX = isHarbor ? colIdx - halfW : colIdx + 1;
                    const key = isHarbor ? `${coordY},${coordX}` : `${coordX},${coordY}`;
                    const tile = surveyTiles[key];
                    const stepIdx = !isHarbor ? steps.findIndex(s => Number(s.x) === coordX && Number(s.y) === coordY) : -1;
                    const terrainId = tile ? (tile.los === 0 ? 'unseen' : str(tile.terrain || 'land')) : 'unseen';
                    const legendItem = legendById.get(terrainId);
                    const lit = highlightedCells.has(key);
                    const obstructed = !!tile?.obstructed;
                    const corridor = !!tile?.corridor;
                    const bg = obstructed ? '#7a2c24' : legendItem?.color || '#2b241d';
                    const labelText = stepIdx >= 0 ? String(stepIdx + 1) : obstructed ? '!' : legendItem?.glyph || '';
                    return (
                      <td
                        key={key}
                        className={`dp-route-cell${stepIdx >= 0 ? ' dp-route-cell-step' : ''}${lit ? ' dp-route-cell-lit' : ''}${corridor ? ' dp-route-cell-corridor' : ''}`}
                        style={{ backgroundColor: stepIdx >= 0 ? '#17505f' : bg }}
                      >
                        <button
                          type="button"
                          className="dp-route-btn"
                          aria-label={`Tile ${key}${stepIdx >= 0 ? `, step ${stepIdx + 1}` : ''}${tile?.terrain ? `, ${str(tile.terrain)}` : ''}${tile?.elevation !== undefined ? `, elevation ${tile.elevation}` : ''}`}
                          disabled={!interactive && !isHarbor}
                          onClick={() => clickWaterTile(coordX, coordY)}
                        >
                          <span className="dp-route-glyph">{labelText}</span>
                          {tile?.elevation !== undefined ? <small className="dp-route-elev">z{tile.elevation}</small> : null}
                        </button>
                      </td>
                    );
                  })}
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>

      <div className="dp-route-legend" aria-label="Terrain legend">
        {legend.map(item => (
          <span key={str(item.id)} className="dp-legend-item">
            <b className="dp-legend-chip" style={{ backgroundColor: item.color || '#3a3020' }}>
              {str(item.glyph)}
            </b>
            <span>{str(item.label)}</span>
          </span>
        ))}
      </div>
    </div>
  );
}
