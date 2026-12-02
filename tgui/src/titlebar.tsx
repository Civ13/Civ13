import { createContext, type PointerEvent as ReactPointerEvent, useEffect, useRef } from 'react';

// The window's own title bar, drawn in place of BYOND's: the status light, the
// title, a slot a screen can put its buttons in, and a close button. Dragging
// the bar moves the window; the edges and corner resize it. Both talk to the
// Dream Seeker window through byond://winget and byond://winset.

// A screen's layout portals its title bar buttons here (see layouts/index.tsx).
export const TitleBarSlot = createContext<HTMLElement | null>(null);

const MIN_WIDTH = 160;
const MIN_HEIGHT = 100;

function byondCall(path: string, params: Record<string, string>) {
  const query = Object.entries(params).map(([key, value]) => `${encodeURIComponent(key)}=${encodeURIComponent(value)}`).join('&');
  const url = `byond://${path}?${query}`;
  try {
    const bridge = (window as unknown as { cef_to_byond?: (url: string) => void }).cef_to_byond;
    if (bridge) bridge(url);
    else window.location.href = url;
  }
  catch { /* No bridge outside BYOND; the window just stays where it is. */ }
}

export function winset(id: string, params: Record<string, string>) {
  byondCall('winset', { id, ...params });
}

type Point = { x: number; y: number };
let callbacks = 0;
// One property of a window, as BYOND reports it ({x, y} for pos and size).
export function winget(id: string, property: string): Promise<Point | null> {
  return new Promise(resolve => {
    const name = `civ13Winget${++callbacks}`;
    const target = window as unknown as Record<string, unknown>;
    target[name] = (props: Record<string, unknown>) => {
      delete target[name];
      const value = props?.[property] as Point | undefined;
      resolve(value && Number.isFinite(value.x) && Number.isFinite(value.y) ? value : null);
    };
    byondCall('winget', { id, property, callback: name });
  });
}

// Hides BYOND's own title bar and resize border while the window draws its
// own, and gives them back if the player turns the built-in bar off.
export function useNativeTitleBar(windowId: string | undefined, own: boolean) {
  const hidden = useRef(false);
  useEffect(() => {
    if (!windowId || own === hidden.current) return;
    hidden.current = own;
    winset(windowId, { titlebar: own ? 'false' : 'true', 'can-resize': own ? 'false' : 'true' });
  }, [windowId, own]);
}

type Edge = { x: number; y: number };
const newestGesture = { pos: 0, size: 0 };
// Moves (edge null) or resizes the window while the pointer is held. Screen
// coordinates are CSS pixels; BYOND's are device pixels.
function startGesture(windowId: string, event: ReactPointerEvent<HTMLElement>, edge: Edge | null) {
  if (event.button !== 0 || !event.isPrimary) return;
  const target = event.target as HTMLElement;
  if (!edge && target.closest('button, input, select, textarea, a, .civ13-titlebar__slot')) return;
  event.preventDefault();
  const handle = event.currentTarget;
  // A resize and a drag update independent native window properties.
  const property = edge ? 'size' : 'pos';
  const gesture = ++newestGesture[property];
  const pointerId = event.pointerId;
  let cancelled = false;
  let ratio = window.devicePixelRatio || 1;
  let start = { x: event.screenX, y: event.screenY };
  let base: Point | null = null;
  let latest: Point | null = null;
  let frame = 0;
  const apply = () => {
    frame = 0;
    if (!base || !latest || cancelled || gesture !== newestGesture[property] || !handle.isConnected) return;
    if ((window.devicePixelRatio || 1) !== ratio) return;
    const dx = (latest.x - start.x) * ratio, dy = (latest.y - start.y) * ratio;
    if (!edge) winset(windowId, { pos: `${Math.round(base.x + dx)},${Math.round(base.y + dy)}` });
    else winset(windowId, { size: `${Math.max(MIN_WIDTH, Math.round(base.x + dx * edge.x))}x${Math.max(MIN_HEIGHT, Math.round(base.y + dy * edge.y))}` });
  };
  const schedule = () => { if (base && latest && !frame) frame = window.requestAnimationFrame(apply); };
  const readBase = (origin: Point) => {
    winget(windowId, property).then(value => {
      if (start !== origin) return;
      base = value;
      schedule();
    });
  };
  readBase(start);
  const move = (moved: PointerEvent) => {
    if (moved.pointerId !== pointerId) return;
    const point = { x: moved.screenX, y: moved.screenY };
    const currentRatio = window.devicePixelRatio || 1;
    if (currentRatio !== ratio) {
      // Screen coordinates can change origin when a window changes displays.
      // Resume from the native geometry on the new display.
      ratio = currentRatio;
      start = point;
      base = null;
      latest = null;
      readBase(start);
      return;
    }
    const previous = latest ?? start;
    if (point.x === previous.x && point.y === previous.y) return;
    latest = point;
    schedule();
  };
  const end = (ended: PointerEvent) => {
    if (ended.pointerId !== pointerId) return;
    if (ended.type === 'pointerup') move(ended);
    else cancelled = true;
    handle.removeEventListener('pointermove', move);
    handle.removeEventListener('pointerup', end);
    handle.removeEventListener('pointercancel', end);
    handle.removeEventListener('lostpointercapture', end);
  };
  try { handle.setPointerCapture(pointerId); } catch { /* Keeps working while the pointer stays inside. */ }
  handle.addEventListener('pointermove', move);
  handle.addEventListener('pointerup', end);
  handle.addEventListener('pointercancel', end);
  handle.addEventListener('lostpointercapture', end);
}

const STATUS = {
  2: ['good', 'Interactive'],
  1: ['warn', 'Read-only'],
} as const;

// reader: a window made only for reading. Read-only is its normal state, so the
// status keeps its label but drops the warning colour.
type TitleBarProps = { title: string; status?: number; reader?: boolean; windowId?: string; onSlot: (slot: HTMLElement | null) => void; onClose: () => void };

export function TitleBar({ title, status, reader, windowId, onSlot, onClose }: TitleBarProps) {
  const [statusTone, label] = STATUS[status as 1 | 2] ?? ['bad', 'Unavailable'];
  const tone = reader && status === 1 ? 'calm' : statusTone;
  return <div className="civ13-titlebar" onPointerDown={windowId ? event => startGesture(windowId, event, null) : undefined}>
    <span className={`civ13-titlebar__status civ13-titlebar__status--${tone}`} title={label} aria-label={label} role="img">{'●'}</span>
    <h1 className="civ13-titlebar__title">{title}</h1>
    <div className="civ13-titlebar__slot" ref={onSlot} />
    <button type="button" className="civ13-titlebar__close" title="Close" aria-label="Close" onClick={onClose}>{'×'}</button>
  </div>;
}

const EDGES: [string, Edge][] = [['e', { x: 1, y: 0 }], ['s', { x: 0, y: 1 }], ['se', { x: 1, y: 1 }]];

export function ResizeHandles({ windowId }: { windowId?: string }) {
  if (!windowId) return null;
  return <>{EDGES.map(([name, edge]) => <div key={name} className={`civ13-resize civ13-resize--${name}`} aria-hidden="true"
    onPointerDown={event => startGesture(windowId, event, edge)} />)}</>;
}
