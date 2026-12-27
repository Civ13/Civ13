import { Button, NoticeBox } from 'tgui-core/components';
import { list, str } from '../../common';
import { Pill } from '../../kit';
import type { DesignPlannerCatalog, PalettePart, StackData } from '../types';

export type StackSvgViewportProps = {
  catalog?: DesignPlannerCatalog;
  stack?: StackData;
  selectedPart: string;
  highlightedCells: Set<string>;
  interactive: boolean;
  onChangeStack: (next: StackData) => void;
};

const SVG_W = 280;
const CENTER_X = 148;
const CORE_W = 58;

function pieceColor(key: string, part?: PalettePart): string {
  if (part?.color && /^#[0-9a-f]{3,8}$/i.test(part.color)) return part.color;
  switch (key) {
    case 'E': return '#c26d3a';
    case 'V': return '#4d82a8';
    case 'N': return '#64a86e'; // Nuclear thermal engine (distinct reactor green)
    case 'T': return '#c9b48d';
    case 'D': return '#7d6b57';
    case 'M': return '#6b7e96';
    case 'C': return '#e6dcc5';
    case 'K': return '#9c8360';
    case 'Q': return '#8f9eb3';
    case 'X': case 'Y': return '#75412b';
    case 'R': return '#d98a45';
    case 'L': case 'G': return '#8c8c8c';
    default: return '#8b7355';
  }
}

function renderPieceArt(key: string, y: number, h: number, color: string) {
  const x = CENTER_X - CORE_W / 2;
  if (key === 'E' || key === 'V' || key === 'N') {
    // Nozzle + chamber (N gets distinct nuclear core fin/band markings)
    return (
      <g>
        <rect x={x + 12} y={y + 2} width={CORE_W - 24} height={Math.max(8, h * 0.42)} rx={3} fill={color} stroke="#1f1913" strokeWidth={1.2} />
        <polygon
          points={`${CENTER_X - 10},${y + h * 0.44} ${CENTER_X + 10},${y + h * 0.44} ${CENTER_X + 20},${y + h - 2} ${CENTER_X - 20},${y + h - 2}`}
          fill={key === 'N' ? '#3d6347' : '#4a433d'}
          stroke="#1f1913"
          strokeWidth={1.2}
        />
        {key === 'N' ? (
          <>
            <circle cx={CENTER_X} cy={y + h * 0.24} r={4.5} fill="#ffd985" stroke="#1f1913" strokeWidth={1} />
            <line x1={x + 6} y1={y + h * 0.24} x2={x + CORE_W - 6} y2={y + h * 0.24} stroke="#ffd985" strokeWidth={1.2} />
          </>
        ) : null}
      </g>
    );
  }
  if (key === 'C') {
    // Conical crew capsule
    return (
      <g>
        <polygon
          points={`${CENTER_X - 14},${y + 3} ${CENTER_X + 14},${y + 3} ${x + CORE_W},${y + h - 2} ${x},${y + h - 2}`}
          fill={color}
          stroke="#1f1913"
          strokeWidth={1.2}
        />
        <circle cx={CENTER_X} cy={y + h * 0.56} r={5} fill="#253b4a" stroke="#1f1913" strokeWidth={1} />
      </g>
    );
  }
  if (key === 'D') {
    // Decoupler ring with chevron stripe
    return (
      <g>
        <rect x={x - 2} y={y + 4} width={CORE_W + 4} height={Math.max(10, h - 8)} fill={color} stroke="#ffd985" strokeWidth={1.3} />
        <line x1={x} y1={y + h / 2} x2={x + CORE_W} y2={y + h / 2} stroke="#1f1913" strokeDasharray="4 3" strokeWidth={1.5} />
      </g>
    );
  }
  if (h <= 16) {
    // Thin fitting band (heat shield, parachutes, landing legs, landing rockets)
    return (
      <rect x={x - 4} y={y + 2} width={CORE_W + 8} height={h - 4} rx={3} fill={color} stroke="#1f1913" strokeWidth={1.2} />
    );
  }
  return <rect x={x} y={y + 1} width={CORE_W} height={h - 2} rx={2} fill={color} stroke="#1f1913" strokeWidth={1.2} />;
}

export function StackSvgViewport(props: StackSvgViewportProps) {
  const { catalog, stack, selectedPart, highlightedCells, interactive, onChangeStack } = props;

  const cfg = catalog?.stack;
  const pieces = list(stack?.pieces).map(str);
  const frame = str(stack?.frame || cfg?.frames?.[0]?.key || 'a');
  const boosters = Number(stack?.boosters ?? 0);
  const maxPieces = Number(cfg?.max_pieces ?? 20);
  const maxSections = Number(cfg?.max_sections ?? 16);
  const storeySections = Math.max(1, Number(cfg?.storey_sections ?? 4));
  const frames = list(cfg?.frames);
  const boosterOptions = list(cfg?.booster_options).length ? list(cfg?.booster_options).map(Number) : [0, 2, 4, 6];
  const catalogParts = list(catalog?.parts);
  const partMap = new Map(catalogParts.map(p => [str(p.key), p]));

  const sectionCount = pieces.reduce((acc, k) => acc + (partMap.get(k)?.height === 0 ? 0 : 1), 0);

  const update = (next: Partial<StackData>) => {
    onChangeStack({
      frame,
      boosters,
      pieces,
      stages: stack?.stages,
      legs: stack?.legs,
      ...next,
    });
  };

  const insertAt = (index: number) => {
    if (!interactive || !selectedPart || selectedPart === 'x' || pieces.length >= maxPieces) return;
    const next = [...pieces];
    next.splice(index, 0, selectedPart);
    update({ pieces: next });
  };

  const removeAt = (index: number) => {
    if (!interactive || index < 0 || index >= pieces.length) return;
    update({ pieces: pieces.filter((_, i) => i !== index) });
  };

  const movePiece = (index: number, delta: number) => {
    if (!interactive) return;
    const target = index + delta;
    if (target < 0 || target >= pieces.length) return;
    const next = [...pieces];
    const [item] = next.splice(index, 1);
    next.splice(target, 0, item);
    update({ pieces: next });
  };

  // Layout bottom-up in SVG coordinates
  const PAD_Y = 26;
  const TOP_PAD = 24;
  const items: { idx: number; key: string; h: number; y: number; stage: number }[] = [];
  let stageNum = 1;
  const stageBounds = new Map<number, { topY: number; botY: number }>();

  const heights = pieces.map(k => (partMap.get(k)?.height === 0 ? 15 : 30));
  const totalStackH = heights.reduce((a, b) => a + b, 0);
  const svgH = Math.max(220, totalStackH + PAD_Y + TOP_PAD + 20);
  let cursorY = svgH - PAD_Y;

  for (let i = 0; i < pieces.length; i++) {
    const h = heights[i];
    cursorY -= h;
    items.push({ idx: i, key: pieces[i], h, y: cursorY, stage: stageNum });
    const prev = stageBounds.get(stageNum);
    stageBounds.set(stageNum, {
      topY: prev ? Math.min(prev.topY, cursorY) : cursorY,
      botY: prev ? Math.max(prev.botY, cursorY + h) : cursorY + h,
    });
    if (pieces[i] === 'D') stageNum++;
  }

  const legs = list(stack?.legs);
  const stages = list(stack?.stages);

  return (
    <div className="dp-stack-vp" data-viewport="stack">
      <div className="dp-vp-toolbar" role="toolbar" aria-label="Rocket stack options">
        {frames.length > 0 && (
          <label className="dp-inline-field">
            <span>Frame</span>
            <select
              aria-label="Frame material"
              disabled={!interactive}
              value={frame}
              onChange={event => update({ frame: event.target.value })}
            >
              {frames.map(f => (
                <option key={str(f.key)} value={str(f.key)}>
                  {str(f.name) || str(f.key)}
                </option>
              ))}
            </select>
          </label>
        )}

        <div className="dp-btn-group" role="group" aria-label="Strap-on boosters">
          <span className="dp-inline-label">Boosters</span>
          {boosterOptions.map(count => (
            <Button key={count} selected={boosters === count} disabled={!interactive} onClick={() => update({ boosters: count })}>
              {count}
            </Button>
          ))}
        </div>

        <Button
          disabled={!interactive || !selectedPart || selectedPart === 'x' || pieces.length >= maxPieces}
          onClick={() => insertAt(pieces.length)}
        >
          Add to top
        </Button>

        <Pill tone={sectionCount > maxSections ? 'warn' : 'plain'}>
          {sectionCount} / {maxSections} sections
        </Pill>
      </div>

      <div className="dp-stack-body">
        <div className="dp-stack-svg-wrap">
          <svg
            className="dp-stack-svg"
            width={SVG_W}
            height={svgH}
            viewBox={`0 0 ${SVG_W} ${svgH}`}
            role="img"
            aria-label={`Rocket stack with ${pieces.length} pieces and ${boosters} boosters`}
          >
            {/* Launch pad */}
            <rect x={36} y={svgH - PAD_Y} width={SVG_W - 56} height={10} fill="#54432f" />

            {/* Storey ruler */}
            {Array.from({ length: Math.ceil(maxSections / storeySections) }, (_, s) => {
              const ry = svgH - PAD_Y - (s + 1) * storeySections * 30;
              if (ry < TOP_PAD) return null;
              return (
                <g key={s} className="dp-ruler-mark">
                  <line x1={12} y1={ry} x2={34} y2={ry} stroke="#a99b87" strokeWidth={1} />
                  <text x={12} y={ry - 3} fontSize={10} fill="#a99b87">
                    S{s + 1}
                  </text>
                </g>
              );
            })}

            {/* Strap-on boosters beside first stage */}
            {boosters > 0 && (
              <g className="dp-boosters">
                {Array.from({ length: Math.min(3, boosters / 2) }, (_, pair) => {
                  const dx = CORE_W / 2 + 8 + pair * 14;
                  const bh = Math.min(72, Math.max(44, totalStackH * 0.45));
                  const by = svgH - PAD_Y - bh;
                  return (
                    <g key={pair}>
                      <rect x={CENTER_X - dx - 10} y={by} width={10} height={bh} rx={3} fill="#c49a6c" stroke="#1f1913" />
                      <rect x={CENTER_X + dx} y={by} width={10} height={bh} rx={3} fill="#c49a6c" stroke="#1f1913" />
                    </g>
                  );
                })}
              </g>
            )}

            {/* Stage brackets */}
            {[...stageBounds.entries()].map(([sNum, bounds]) => (
              <g key={sNum} className="dp-stage-bracket">
                <polyline
                  points={`${SVG_W - 44},${bounds.topY + 2} ${SVG_W - 38},${bounds.topY + 2} ${SVG_W - 38},${bounds.botY - 2} ${SVG_W - 44},${bounds.botY - 2}`}
                  fill="none"
                  stroke="#b48c4d"
                  strokeWidth={1.5}
                />
                <text x={SVG_W - 34} y={(bounds.topY + bounds.botY) / 2 + 4} fontSize={10} fill="#eee5d3">
                  St.{sNum}
                </text>
              </g>
            ))}

            {/* Stack pieces */}
            {items.map(item => {
              const part = partMap.get(item.key);
              const color = pieceColor(item.key, part);
              const posKey = String(item.idx + 1);
              const highlighted = highlightedCells.has(posKey);
              return (
                <g
                  key={item.idx}
                  data-piece-pos={posKey}
                  data-piece-key={item.key}
                  style={{ cursor: interactive ? 'pointer' : 'default' }}
                  onClick={() => {
                    if (!interactive) return;
                    if (selectedPart === 'x') removeAt(item.idx);
                    else insertAt(item.idx + 1);
                  }}
                >
                  {renderPieceArt(item.key, item.y, item.h, color)}
                  {highlighted ? (
                    <rect
                      x={CENTER_X - CORE_W / 2 - 6}
                      y={item.y}
                      width={CORE_W + 12}
                      height={item.h}
                      fill="none"
                      stroke="#ef8a80"
                      strokeWidth={2.5}
                    />
                  ) : null}
                  <text
                    x={CENTER_X}
                    y={item.y + item.h / 2 + 3.5}
                    textAnchor="middle"
                    fontSize={10}
                    fontWeight="bold"
                    fill="#17130f"
                  >
                    {item.key}
                  </text>
                </g>
              );
            })}
          </svg>
        </div>

        <div className="dp-stack-side">
          <h3>Stack order (top to bottom)</h3>
          {pieces.length === 0 ? (
            <NoticeBox>Stack is empty. Pick a sea-level engine and press Add to top.</NoticeBox>
          ) : (
            <ol className="dp-stack-list" aria-label="Rocket pieces">
              {[...pieces].reverse().map((key, revIdx) => {
                const idx = pieces.length - 1 - revIdx;
                const posKey = String(idx + 1);
                const part = partMap.get(key);
                const highlighted = highlightedCells.has(posKey);
                return (
                  <li key={`${idx}-${key}`} className={`dp-stack-row${highlighted ? ' dp-stack-row-lit' : ''}`}>
                    <span className="dp-stack-pos">#{posKey}</span>
                    <span className="dp-stack-name">{str(part?.name) || key}</span>
                    <span className="dp-stack-row-btns">
                      <Button disabled={!interactive || idx === pieces.length - 1} onClick={() => movePiece(idx, 1)}>
                        Up
                      </Button>
                      <Button disabled={!interactive || idx === 0} onClick={() => movePiece(idx, -1)}>
                        Down
                      </Button>
                      <Button disabled={!interactive} onClick={() => removeAt(idx)}>
                        Remove
                      </Button>
                    </span>
                  </li>
                );
              })}
            </ol>
          )}

          {stages.length > 0 && (
            <div className="dp-stack-stages" aria-label="Stage burns">
              <h3>Stages</h3>
              <ul className="dp-stage-list">
                {stages.map((st, i) => (
                  <li key={i}>
                    <strong>{str(st.label) || `Stage ${i + 1}`}</strong>
                    {st.dv !== undefined ? <span>dV {Number(st.dv).toFixed(1)}</span> : null}
                    {st.twr !== undefined ? <span>TWR {Number(st.twr).toFixed(2)}</span> : null}
                  </li>
                ))}
              </ul>
            </div>
          )}

          {legs.length > 0 && (
            <div className="dp-stack-legs" aria-label="Mission leg capability">
              <h3>Flight legs (delta-v &amp; TWR)</h3>
              <ul className="dp-leg-list">
                {legs.map((leg, i) => {
                  const ok = !!leg.ok;
                  return (
                    <li key={str(leg.id ?? i)} className={`dp-leg-row${ok ? ' dp-leg-ok' : ' dp-leg-no'}`}>
                      <span className="dp-leg-head">
                        <Pill tone={ok ? 'good' : 'warn'}>{ok ? 'Ready' : 'Short'}</Pill>
                        <strong>{str(leg.name) || str(leg.id)}</strong>
                      </span>
                      <span className="dp-leg-stats">
                        {leg.dv_need !== undefined ? `Need ${Number(leg.dv_need).toFixed(1)} dV` : ''}
                        {leg.dv_have !== undefined ? ` / Have ${Number(leg.dv_have).toFixed(1)}` : ''}
                        {leg.twr !== undefined ? ` (TWR ${Number(leg.twr).toFixed(2)})` : ''}
                      </span>
                      {!ok && leg.why ? <small className="dp-leg-why">{str(leg.why)}</small> : null}
                    </li>
                  );
                })}
              </ul>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
