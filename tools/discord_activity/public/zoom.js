// Pure math helpers for pinch-to-zoom, two-finger panning, and Ctrl+wheel zoom on the game canvas.
export const MIN_ZOOM = 1;
export const MAX_ZOOM = 4;
export const SNAP_ZOOM = 1.03;
export const DEFAULT_VIEW = Object.freeze({ scale: 1, tx: 0, ty: 0 });

const clamp = (value, min, max) => Math.max(min, Math.min(max, value));

export function clampView(state, bounds = {}) {
  const rawScale = Number(state?.scale);
  const scale = Number.isFinite(rawScale) ? clamp(rawScale, MIN_ZOOM, MAX_ZOOM) : MIN_ZOOM;
  if (scale <= MIN_ZOOM) return { scale: 1, tx: 0, ty: 0 };
  const canvasW = Number(bounds.canvasW) || 0;
  const canvasH = Number(bounds.canvasH) || 0;
  const stageW = Number(bounds.stageW) || 0;
  const stageH = Number(bounds.stageH) || 0;
  const maxX = Math.max(0, (canvasW * scale - stageW) / 2);
  const maxY = Math.max(0, (canvasH * scale - stageH) / 2);
  const rawTx = Number(state?.tx) || 0;
  const rawTy = Number(state?.ty) || 0;
  return {
    scale,
    tx: clamp(rawTx, -maxX, maxX),
    ty: clamp(rawTy, -maxY, maxY),
  };
}

export function pinchMetrics(p1, p2) {
  return {
    dist: Math.hypot(p2.x - p1.x, p2.y - p1.y),
    midX: (p1.x + p2.x) / 2,
    midY: (p1.y + p2.y) / 2,
  };
}

export function pinchView(startState, startPinch, currentPinch, bounds) {
  const ratio = startPinch.dist > 1 ? currentPinch.dist / startPinch.dist : 1;
  const nextScale = clamp(startState.scale * ratio, MIN_ZOOM, MAX_ZOOM);
  const o0x = startPinch.midX - bounds.centerX;
  const o0y = startPinch.midY - bounds.centerY;
  const ox = currentPinch.midX - bounds.centerX;
  const oy = currentPinch.midY - bounds.centerY;
  const factor = nextScale / startState.scale;
  const tx = ox - (o0x - startState.tx) * factor;
  const ty = oy - (o0y - startState.ty) * factor;
  return clampView({ scale: nextScale, tx, ty }, bounds);
}

export function settleView(state, bounds) {
  if (!state || state.scale < SNAP_ZOOM) return { scale: 1, tx: 0, ty: 0 };
  return clampView(state, bounds);
}

export function wheelView(state, { clientX, clientY, deltaY }, bounds) {
  const factor = Math.exp(-deltaY * 0.004);
  const nextScale = clamp(state.scale * factor, MIN_ZOOM, MAX_ZOOM);
  if (deltaY > 0 && nextScale < SNAP_ZOOM) return { scale: 1, tx: 0, ty: 0 };
  const ox = clientX - bounds.centerX;
  const oy = clientY - bounds.centerY;
  const ratio = nextScale / state.scale;
  const tx = ox - (ox - state.tx) * ratio;
  const ty = oy - (oy - state.ty) * ratio;
  return clampView({ scale: nextScale, tx, ty }, bounds);
}

export function formatZoom(scale) {
  return scale <= MIN_ZOOM ? '1x' : `${scale.toFixed(1)}x`;
}
