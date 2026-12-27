import { useEffect, useMemo, useRef, useState, type MouseEvent, type WheelEvent } from 'react';
import { Button } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import {
  CARDINAL_EDGES,
  partGlyph,
  safeSpriteName,
  type CardinalEdge,
  type DesignPlannerCatalog,
  type GridCellState,
  type GridData,
  type PalettePart,
  type PlannerLayerId,
} from '../types';

export type GridToolMode = 'paint' | 'box' | 'edge' | 'erase';

export type GridCanvasViewportProps = {
  catalog?: DesignPlannerCatalog;
  grid?: GridData;
  activeDeck: number;
  lofts?: number[];
  selectedPart: string;
  direction: number;
  selectedSkin: string;
  layers: Record<PlannerLayerId, boolean>;
  highlightedCells: Set<string>;
  interactive: boolean;
  compact?: boolean;
  onChangeGrid: (next: GridData) => void;
  onChangeDeck: (deck: number) => void;
  onToggleLoft?: (deck: number) => void;
};

const BASE_TILE = 28;
const MIN_ZOOM = 0.5;
const MAX_ZOOM = 2.5;
const SAFE_HEX = /^#[0-9a-f]{3,8}$/i;

function getDeckCells(grid: GridData | undefined, deck: number): Record<string, GridCellState> {
  if (!grid) return {};
  if (grid.decks && grid.decks[String(deck)]) return grid.decks[String(deck)];
  return grid.cells ?? {};
}

function setDeckCells(grid: GridData | undefined, deck: number, width: number, height: number, nextCells: Record<string, GridCellState>): GridData {
  const hasDecks = !!grid?.decks;
  if (hasDecks) {
    return {
      width,
      height,
      cells: deck === 0 ? nextCells : grid?.cells ?? {},
      decks: { ...(grid?.decks ?? {}), [String(deck)]: nextCells },
    };
  }
  return {
    width,
    height,
    cells: nextCells,
  };
}

function safeColor(color: unknown, fallback: string): string {
  return typeof color === 'string' && SAFE_HEX.test(color) ? color : fallback;
}

export function applyCellEdit(
  cells: Record<string, GridCellState>,
  key: string,
  part: PalettePart | undefined,
  mode: GridToolMode,
  direction: number,
  edge: CardinalEdge,
  skin: string,
): Record<string, GridCellState> {
  const out = { ...cells };
  const current: GridCellState = out[key] ? { ...out[key], edges: { ...(out[key].edges ?? {}) }, edge_skins: { ...(out[key].edge_skins ?? {}) } } : {};

  if (mode === 'erase' || str(part?.key) === 'x') {
    delete out[key];
    return out;
  }

  const partKey = str(part?.key);
  if (!partKey) return out;

  if (mode === 'edge' || part?.layer === 'edges') {
    const nextEdges = { ...(current.edges ?? {}) };
    const nextSkins = { ...(current.edge_skins ?? {}) };
    nextEdges[edge] = partKey;
    if (skin) nextSkins[edge] = skin;
    current.edges = nextEdges;
    current.edge_skins = nextSkins;
    out[key] = current;
    return out;
  }

  if (part?.layer === 'roof') {
    current.roof = partKey;
    out[key] = current;
    return out;
  }

  if (part?.layer === 'slots') {
    const existing = list(current.slots).map(str);
    if (!existing.includes(partKey)) current.slots = [...existing, partKey];
    current.furniture = partKey;
    out[key] = current;
    return out;
  }

  if (part?.category?.toLowerCase().includes('floor') || part?.category?.toLowerCase().includes('frame') || part?.category?.toLowerCase().includes('deck')) {
    current.base = partKey;
  } else {
    current.piece = partKey;
    if (part?.turns) current.dir = direction;
  }
  out[key] = current;
  return out;
}

export function GridCanvasViewport(props: GridCanvasViewportProps) {
  const {
    catalog,
    grid,
    activeDeck,
    lofts,
    selectedPart,
    direction,
    selectedSkin,
    layers,
    highlightedCells,
    interactive,
    compact = false,
    onChangeGrid,
    onChangeDeck,
    onToggleLoft,
  } = props;

  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const spriteCacheRef = useRef<Map<string, HTMLImageElement>>(new Map());
  const [spriteTick, setSpriteTick] = useState(0);

  const [tool, setTool] = useState<GridToolMode>('paint');
  const [activeEdge, setActiveEdge] = useState<CardinalEdge>('N');
  const [mirror, setMirror] = useState(false);
  const [ghostBelow, setGhostBelow] = useState(true);
  const [zoom, setZoom] = useState(1);
  const [pan, setPan] = useState({ x: 0, y: 0 });
  const [dragStart, setDragStart] = useState<{ x: number; y: number } | null>(null);
  const [dragCurrent, setDragCurrent] = useState<{ x: number; y: number } | null>(null);
  const [panOrigin, setPanOrigin] = useState<{ mx: number; my: number; px: number; py: number } | null>(null);

  const width = Math.max(1, Number(grid?.width ?? catalog?.width ?? 12));
  const height = Math.max(1, Number(grid?.height ?? catalog?.height ?? 10));
  const oneBased = catalog?.grid?.origin_one_based !== 0;
  const minCoord = oneBased ? 1 : 0;
  const maxX = oneBased ? width : width - 1;
  const maxY = oneBased ? height : height - 1;
  const [cursor, setCursor] = useState<{ x: number; y: number }>({ x: minCoord, y: minCoord });

  const decks = list(catalog?.decks);
  const parts = list(catalog?.parts);
  const skins = list(catalog?.skins);
  const partByKey = useMemo(() => {
    const map = new Map<string, PalettePart>();
    for (const part of parts) {
      const k = str(part.key);
      if (k) map.set(k, part);
    }
    return map;
  }, [parts]);
  const skinColorById = useMemo(() => {
    const map = new Map<string, string>();
    for (const skin of skins) {
      const id = str(skin.id);
      if (id) map.set(id, safeColor(skin.color, '#d8b46d'));
    }
    return map;
  }, [skins]);

  const activeCells = getDeckCells(grid, activeDeck);
  const lowerDeckId = useMemo(() => {
    if (!decks.length) return null;
    const idx = decks.findIndex(d => Number(d.id) === activeDeck);
    if (idx > 0) return Number(decks[idx - 1].id);
    return null;
  }, [decks, activeDeck]);
  const belowCells = lowerDeckId !== null && ghostBelow ? getDeckCells(grid, lowerDeckId) : null;

  const gridConfig = catalog?.grid;
  const supportsBox = gridConfig?.supports_box !== 0;
  const supportsMirror = gridConfig?.supports_mirror !== 0;
  const supportsEdges = gridConfig?.supports_edges !== 0;
  const supportsGhost = gridConfig?.supports_ghost_below !== 0 && decks.length > 1;

  const tilePx = Math.round(BASE_TILE * zoom);
  const canvasW = width * tilePx;
  const canvasH = height * tilePx;

  const ensureSprite = (spriteName: string): HTMLImageElement | null => {
    const safe = safeSpriteName(spriteName);
    if (!safe || typeof Image === 'undefined') return null;
    const existing = spriteCacheRef.current.get(safe);
    if (existing) return existing.complete && existing.naturalWidth > 0 ? existing : null;
    const img = new Image();
    img.onload = () => setSpriteTick(n => n + 1);
    img.src = safe;
    spriteCacheRef.current.set(safe, img);
    return null;
  };

  const commitCells = (targets: { x: number; y: number }[], effectiveMode: GridToolMode) => {
    if (!interactive) return;
    const part = partByKey.get(selectedPart);
    let next = activeCells;
    for (const pt of targets) {
      if (pt.x < minCoord || pt.x > maxX || pt.y < minCoord || pt.y > maxY) continue;
      next = applyCellEdit(next, `${pt.x},${pt.y}`, part, effectiveMode, direction, activeEdge, selectedSkin);
      if (mirror) {
        const mx = minCoord + maxX - pt.x;
        const mirrorEdge: CardinalEdge = activeEdge === 'E' ? 'W' : activeEdge === 'W' ? 'E' : activeEdge;
        if (mx !== pt.x) {
          next = applyCellEdit(next, `${mx},${pt.y}`, part, effectiveMode, direction, mirrorEdge, selectedSkin);
        }
      }
    }
    onChangeGrid(setDeckCells(grid, activeDeck, width, height, next));
  };

  const eventToCell = (event: MouseEvent<HTMLCanvasElement>): { x: number; y: number } | null => {
    const canvas = canvasRef.current;
    if (!canvas) return null;
    const rect = canvas.getBoundingClientRect();
    const lx = event.clientX - rect.left - pan.x;
    const ly = event.clientY - rect.top - pan.y;
    const col = Math.floor(lx / tilePx);
    const row = Math.floor(ly / tilePx);
    if (col < 0 || col >= width || row < 0 || row >= height) return null;
    return { x: col + minCoord, y: row + minCoord };
  };

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas || typeof canvas.getContext !== 'function') return;
    // Skip JSDOM's unimplemented getContext() stub cleanly (real browsers always have Canvas 2D).
    if (/jsdom/i.test(typeof navigator !== 'undefined' ? navigator.userAgent : '')) return;
    let ctx: CanvasRenderingContext2D | null = null;
    try {
      ctx = canvas.getContext('2d');
    } catch {
      ctx = null;
    }
    if (!ctx) return;

    const dpr = Math.max(1, Math.min(2, window.devicePixelRatio || 1));
    canvas.width = Math.max(1, Math.floor(canvasW * dpr));
    canvas.height = Math.max(1, Math.floor(canvasH * dpr));
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, canvasW, canvasH);

    ctx.save();
    ctx.translate(pan.x, pan.y);

    // Parchment-inspired dark blueprint backdrop matching Civ13 palette
    ctx.fillStyle = '#1b1712';
    ctx.fillRect(0, 0, canvasW, canvasH);

    // Grid lines
    ctx.strokeStyle = '#3d3225';
    ctx.lineWidth = 1;
    for (let c = 0; c <= width; c++) {
      ctx.beginPath();
      ctx.moveTo(c * tilePx + 0.5, 0);
      ctx.lineTo(c * tilePx + 0.5, canvasH);
      ctx.stroke();
    }
    for (let r = 0; r <= height; r++) {
      ctx.beginPath();
      ctx.moveTo(0, r * tilePx + 0.5);
      ctx.lineTo(canvasW, r * tilePx + 0.5);
      ctx.stroke();
    }

    // Ghost below layer
    if (belowCells) {
      ctx.save();
      ctx.globalAlpha = 0.25;
      for (const [key, cell] of Object.entries(belowCells)) {
        const [gx, gy] = key.split(',').map(Number);
        const col = gx - minCoord;
        const row = gy - minCoord;
        if (col < 0 || col >= width || row < 0 || row >= height) continue;
        if (cell.base || cell.piece) {
          ctx.fillStyle = '#9ed2ff';
          ctx.fillRect(col * tilePx + 2, row * tilePx + 2, tilePx - 4, tilePx - 4);
        }
      }
      ctx.restore();
    }

    // Load & Balance center-of-mass accumulators
    let loadSum = 0;
    let loadX = 0;
    let loadY = 0;

    // Cells
    for (const [key, cell] of Object.entries(activeCells)) {
      const [gx, gy] = key.split(',').map(Number);
      const col = gx - minCoord;
      const row = gy - minCoord;
      if (col < 0 || col >= width || row < 0 || row >= height) continue;
      const px = col * tilePx;
      const py = row * tilePx;

      // Structure base
      if (layers.structure && cell.base) {
        const basePart = partByKey.get(cell.base);
        const sprite = basePart?.sprite ? ensureSprite(basePart.sprite) : null;
        if (sprite) {
          ctx.drawImage(sprite, px, py, tilePx, tilePx);
        } else {
          ctx.fillStyle = safeColor(basePart?.color, '#6e573b');
          ctx.fillRect(px + 1, py + 1, tilePx - 2, tilePx - 2);
        }
      }

      // Structure piece
      if (layers.structure && cell.piece) {
        const piecePart = partByKey.get(cell.piece);
        const sprite = piecePart?.sprite ? ensureSprite(piecePart.sprite) : null;
        if (sprite) {
          ctx.drawImage(sprite, px + 1, py + 1, tilePx - 2, tilePx - 2);
        } else {
          ctx.fillStyle = safeColor(piecePart?.color, '#b48c4d');
          ctx.fillRect(px + 3, py + 3, tilePx - 6, tilePx - 6);
          ctx.fillStyle = '#1b1712';
          ctx.font = `bold ${Math.max(9, Math.floor(tilePx * 0.36))}px Verdana, sans-serif`;
          ctx.textAlign = 'center';
          ctx.textBaseline = 'middle';
          ctx.fillText(partGlyph(piecePart ?? { key: cell.piece }), px + tilePx / 2, py + tilePx / 2);
        }
        if (cell.dir) {
          ctx.fillStyle = '#ffd985';
          const cx = px + tilePx / 2;
          const cy = py + tilePx / 2;
          const off = tilePx * 0.36;
          const dx = cell.dir === 4 ? off : cell.dir === 8 ? -off : 0;
          const dy = cell.dir === 2 ? off : cell.dir === 1 ? -off : 0;
          ctx.beginPath();
          ctx.arc(cx + dx, cy + dy, Math.max(2, tilePx * 0.09), 0, Math.PI * 2);
          ctx.fill();
        }
      }

      // Shell / Edges
      if (layers.edges && cell.edges) {
        const thick = Math.max(3, Math.round(tilePx * 0.16));
        for (const side of CARDINAL_EDGES) {
          const edgeKey = cell.edges[side];
          if (!edgeKey) continue;
          const skinId = cell.edge_skins?.[side];
          const edgePart = partByKey.get(edgeKey);
          ctx.fillStyle = (skinId && skinColorById.get(skinId)) || safeColor(edgePart?.color, '#e0b85a');
          if (side === 'N') ctx.fillRect(px, py, tilePx, thick);
          else if (side === 'S') ctx.fillRect(px, py + tilePx - thick, tilePx, thick);
          else if (side === 'W') ctx.fillRect(px, py, thick, tilePx);
          else ctx.fillRect(px + tilePx - thick, py, thick, tilePx);
        }
      }

      // Roof / Decks hatching
      if (layers.roof && cell.roof) {
        ctx.strokeStyle = '#ffd985aa';
        ctx.lineWidth = 1.25;
        ctx.beginPath();
        ctx.moveTo(px + 2, py + tilePx - 2);
        ctx.lineTo(px + tilePx - 2, py + 2);
        ctx.stroke();
      }

      // Component Slots / Furniture badge
      if (layers.slots && (cell.furniture || (cell.slots && cell.slots.length))) {
        const slotKey = cell.furniture || cell.slots?.[0] || '';
        ctx.fillStyle = '#6fb3e0';
        ctx.beginPath();
        ctx.arc(px + tilePx - 6, py + tilePx - 6, Math.max(3, tilePx * 0.14), 0, Math.PI * 2);
        ctx.fill();
        if (slotKey && tilePx >= 24) {
          ctx.fillStyle = '#fff';
          ctx.font = 'bold 8px Verdana, sans-serif';
          ctx.textAlign = 'center';
          ctx.textBaseline = 'middle';
          ctx.fillText(slotKey.slice(0, 1).toUpperCase(), px + tilePx - 6, py + tilePx - 6);
        }
      }

      // Load & Balance heatmap
      const weight = Number(cell.load ?? (cell.piece ? 1 : cell.base ? 0.4 : 0));
      if (weight > 0) {
        loadSum += weight;
        loadX += (col + 0.5) * tilePx * weight;
        loadY += (row + 0.5) * tilePx * weight;
        if (layers.load) {
          const alpha = Math.min(0.45, 0.12 + weight * 0.14);
          ctx.fillStyle = `rgba(240, 176, 98, ${alpha.toFixed(2)})`;
          ctx.fillRect(px + 1, py + 1, tilePx - 2, tilePx - 2);
        }
      }
    }

    // Center-of-mass crosshair when Load & Balance layer is enabled
    if (layers.load && loadSum > 0) {
      const cx = loadX / loadSum;
      const cy = loadY / loadSum;
      ctx.strokeStyle = '#ff6b6b';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(cx - 8, cy);
      ctx.lineTo(cx + 8, cy);
      ctx.moveTo(cx, cy - 8);
      ctx.lineTo(cx, cy + 8);
      ctx.stroke();
      ctx.beginPath();
      ctx.arc(cx, cy, 5, 0, Math.PI * 2);
      ctx.stroke();
    }

    // Mirror centerline
    if (mirror) {
      ctx.strokeStyle = '#9ed2ff88';
      ctx.setLineDash([4, 4]);
      ctx.beginPath();
      ctx.moveTo(canvasW / 2, 0);
      ctx.lineTo(canvasW / 2, canvasH);
      ctx.stroke();
      ctx.setLineDash([]);
    }

    // Box drag preview
    if (tool === 'box' && dragStart && dragCurrent) {
      const x0 = Math.min(dragStart.x, dragCurrent.x) - minCoord;
      const y0 = Math.min(dragStart.y, dragCurrent.y) - minCoord;
      const x1 = Math.max(dragStart.x, dragCurrent.x) - minCoord;
      const y1 = Math.max(dragStart.y, dragCurrent.y) - minCoord;
      ctx.strokeStyle = '#ffd985';
      ctx.lineWidth = 2;
      ctx.strokeRect(x0 * tilePx + 1, y0 * tilePx + 1, (x1 - x0 + 1) * tilePx - 2, (y1 - y0 + 1) * tilePx - 2);
    }

    // Highlighted check cells
    if (highlightedCells.size > 0) {
      ctx.strokeStyle = '#ef8a80';
      ctx.lineWidth = 2.5;
      for (const rawKey of highlightedCells) {
        const partsKey = rawKey.split(',');
        if (partsKey.length === 3 && Number(partsKey[0]) !== activeDeck) continue;
        const gx = Number(partsKey.length === 3 ? partsKey[1] : partsKey[0]);
        const gy = Number(partsKey.length === 3 ? partsKey[2] : partsKey[1]);
        if (!Number.isFinite(gx) || !Number.isFinite(gy)) continue;
        const col = gx - minCoord;
        const row = gy - minCoord;
        if (col < 0 || col >= width || row < 0 || row >= height) continue;
        ctx.strokeRect(col * tilePx + 1.5, row * tilePx + 1.5, tilePx - 3, tilePx - 3);
      }
    }

    // Keyboard cursor focus box
    const curCol = cursor.x - minCoord;
    const curRow = cursor.y - minCoord;
    if (curCol >= 0 && curCol < width && curRow >= 0 && curRow < height) {
      ctx.strokeStyle = '#ffd985';
      ctx.lineWidth = 1.5;
      ctx.setLineDash([2, 2]);
      ctx.strokeRect(curCol * tilePx + 2, curRow * tilePx + 2, tilePx - 4, tilePx - 4);
      ctx.setLineDash([]);
    }

    ctx.restore();
  }, [
    activeCells,
    belowCells,
    canvasW,
    canvasH,
    width,
    height,
    tilePx,
    pan,
    layers,
    mirror,
    tool,
    dragStart,
    dragCurrent,
    highlightedCells,
    cursor,
    minCoord,
    partByKey,
    skinColorById,
    spriteTick,
  ]);

  const handleMouseDown = (event: MouseEvent<HTMLCanvasElement>) => {
    if (event.button === 1 || event.shiftKey) {
      event.preventDefault();
      setPanOrigin({ mx: event.clientX, my: event.clientY, px: pan.x, py: pan.y });
      return;
    }
    const cell = eventToCell(event);
    if (!cell) return;
    setCursor(cell);
    const effectiveTool: GridToolMode = event.button === 2 ? 'erase' : tool;
    if (effectiveTool === 'box') {
      setDragStart(cell);
      setDragCurrent(cell);
    } else {
      setDragStart(cell);
      commitCells([cell], effectiveTool);
    }
  };

  const handleMouseMove = (event: MouseEvent<HTMLCanvasElement>) => {
    if (panOrigin) {
      setPan({ x: panOrigin.px + (event.clientX - panOrigin.mx), y: panOrigin.py + (event.clientY - panOrigin.my) });
      return;
    }
    if (!dragStart) return;
    const cell = eventToCell(event);
    if (!cell) return;
    setCursor(cell);
    if (tool === 'box') {
      setDragCurrent(cell);
    } else if (event.buttons & 1) {
      commitCells([cell], tool);
    }
  };

  const handleMouseUp = () => {
    if (panOrigin) {
      setPanOrigin(null);
      return;
    }
    if (tool === 'box' && dragStart && dragCurrent) {
      const targets: { x: number; y: number }[] = [];
      const x0 = Math.min(dragStart.x, dragCurrent.x);
      const x1 = Math.max(dragStart.x, dragCurrent.x);
      const y0 = Math.min(dragStart.y, dragCurrent.y);
      const y1 = Math.max(dragStart.y, dragCurrent.y);
      for (let y = y0; y <= y1; y++) {
        for (let x = x0; x <= x1; x++) targets.push({ x, y });
      }
      commitCells(targets, 'paint');
    }
    setDragStart(null);
    setDragCurrent(null);
  };

  const handleWheel = (event: WheelEvent<HTMLCanvasElement>) => {
    event.preventDefault();
    setZoom(prev => Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, Number((prev + (event.deltaY < 0 ? 0.15 : -0.15)).toFixed(2)))));
  };

  const currentDeckDef = decks.find(d => Number(d.id) === activeDeck);
  const isCurrentLoft = list(lofts).includes(activeDeck);
  const cellCount = Object.keys(activeCells).length;
  const cursorCell = activeCells[`${cursor.x},${cursor.y}`];

  return (
    <div
      className={`dp-grid-vp${compact ? ' dp-grid-vp-compact' : ''}`}
      data-viewport="grid"
      data-active-deck={String(activeDeck)}
      data-highlighted-cells={[...highlightedCells].join(';')}
    >
      <div className="dp-vp-toolbar" role="toolbar" aria-label="Grid tools">
        <div className="dp-btn-group" role="group" aria-label="Draw mode">
          <Button selected={tool === 'paint'} disabled={!interactive} onClick={() => setTool('paint')}>
            Paint
          </Button>
          {supportsBox && (
            <Button selected={tool === 'box'} disabled={!interactive} onClick={() => setTool('box')}>
              Box
            </Button>
          )}
          {supportsEdges && (
            <Button selected={tool === 'edge'} disabled={!interactive} onClick={() => setTool('edge')}>
              Edge
            </Button>
          )}
          <Button selected={tool === 'erase'} disabled={!interactive} onClick={() => setTool('erase')}>
            Erase
          </Button>
        </div>

        {tool === 'edge' && supportsEdges && (
          <div className="dp-btn-group" role="group" aria-label="Edge side">
            {CARDINAL_EDGES.map(side => (
              <Button key={side} selected={activeEdge === side} disabled={!interactive} onClick={() => setActiveEdge(side)}>
                {side}
              </Button>
            ))}
          </div>
        )}

        <div className="dp-btn-group" role="group" aria-label="Grid options">
          {supportsMirror && (
            <Button selected={mirror} disabled={!interactive} onClick={() => setMirror(v => !v)}>
              Mirror
            </Button>
          )}
          {supportsGhost && (
            <Button selected={ghostBelow} onClick={() => setGhostBelow(v => !v)}>
              Ghost below
            </Button>
          )}
          <Button onClick={() => setZoom(z => Math.max(MIN_ZOOM, Number((z - 0.25).toFixed(2))))}>-</Button>
          <Button onClick={() => { setZoom(1); setPan({ x: 0, y: 0 }); }}>{Math.round(zoom * 100)}%</Button>
          <Button onClick={() => setZoom(z => Math.min(MAX_ZOOM, Number((z + 0.25).toFixed(2))))}>+</Button>
        </div>
      </div>

      {decks.length > 1 && (
        <div className="dp-deck-tabs" role="tablist" aria-label="Decks and storeys">
          {decks.map(deck => {
            const id = Number(deck.id ?? 0);
            const selected = id === activeDeck;
            return (
              <button
                key={id}
                type="button"
                role="tab"
                aria-selected={selected}
                className={`dp-deck-tab${selected ? ' dp-deck-tab-on' : ''}`}
                onClick={() => onChangeDeck(id)}
              >
                {str(deck.label) || `Deck ${id}`}
              </button>
            );
          })}
          {currentDeckDef?.loftable && onToggleLoft ? (
            <Button selected={isCurrentLoft} disabled={!interactive} onClick={() => onToggleLoft(activeDeck)}>
              {isCurrentLoft ? 'Loft storey' : 'Full storey'}
            </Button>
          ) : null}
        </div>
      )}

      <div className="dp-canvas-stage">
        <canvas
          ref={canvasRef}
          className="dp-grid-canvas"
          style={{ width: canvasW, height: canvasH }}
          tabIndex={0}
          role="img"
          aria-label={`Grid blueprint ${width} by ${height} tiles, ${cellCount} occupied`}
          onContextMenu={event => event.preventDefault()}
          onMouseDown={handleMouseDown}
          onMouseMove={handleMouseMove}
          onMouseUp={handleMouseUp}
          onMouseLeave={handleMouseUp}
          onWheel={handleWheel}
          onKeyDown={event => {
            if (event.key === 'ArrowRight') { event.preventDefault(); setCursor(c => ({ ...c, x: Math.min(maxX, c.x + 1) })); }
            else if (event.key === 'ArrowLeft') { event.preventDefault(); setCursor(c => ({ ...c, x: Math.max(minCoord, c.x - 1) })); }
            else if (event.key === 'ArrowDown') { event.preventDefault(); setCursor(c => ({ ...c, y: Math.min(maxY, c.y + 1) })); }
            else if (event.key === 'ArrowUp') { event.preventDefault(); setCursor(c => ({ ...c, y: Math.max(minCoord, c.y - 1) })); }
            else if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); commitCells([cursor], tool); }
          }}
        />
      </div>

      <div className="dp-grid-footer">
        <span>
          Cursor: <strong>{cursor.x},{cursor.y}</strong>
          {cursorCell ? ` (${[cursorCell.base, cursorCell.piece, cursorCell.roof].filter(Boolean).join(' / ') || 'edged'})` : ' (empty)'}
        </span>
        <span className="dp-grid-footer-actions">
          <Button disabled={!interactive} onClick={() => commitCells([cursor], tool)}>
            Apply at {cursor.x},{cursor.y}
          </Button>
          <Pill tone="plain">{cellCount} tiles</Pill>
        </span>
      </div>
    </div>
  );
}
