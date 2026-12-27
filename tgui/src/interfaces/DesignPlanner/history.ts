import type { DesignPlannerState } from './types';

export const MAX_HISTORY_ENTRIES = 60;

export type PlannerHistory = {
  past: DesignPlannerState[];
  present: DesignPlannerState;
  future: DesignPlannerState[];
};

export function clonePlannerState(state: DesignPlannerState): DesignPlannerState {
  return JSON.parse(JSON.stringify(state ?? {})) as DesignPlannerState;
}

export function createHistory(initial: DesignPlannerState): PlannerHistory {
  return {
    past: [],
    present: clonePlannerState(initial),
    future: [],
  };
}

export function pushHistory(history: PlannerHistory, next: DesignPlannerState): PlannerHistory {
  const prevSig = serializeDraftSignature(history.present);
  const nextClone = clonePlannerState(next);
  if (prevSig === serializeDraftSignature(nextClone)) return history;
  const past = [...history.past, history.present];
  if (past.length > MAX_HISTORY_ENTRIES) past.splice(0, past.length - MAX_HISTORY_ENTRIES);
  return {
    past,
    present: nextClone,
    future: [],
  };
}

export function undoHistory(history: PlannerHistory): PlannerHistory {
  if (!history.past.length) return history;
  const previous = history.past[history.past.length - 1];
  return {
    past: history.past.slice(0, -1),
    present: previous,
    future: [history.present, ...history.future].slice(0, MAX_HISTORY_ENTRIES),
  };
}

export function redoHistory(history: PlannerHistory): PlannerHistory {
  if (!history.future.length) return history;
  const next = history.future[0];
  return {
    past: [...history.past, history.present].slice(-MAX_HISTORY_ENTRIES),
    present: next,
    future: history.future.slice(1),
  };
}

export function canUndo(history: PlannerHistory): boolean {
  return history.past.length > 0;
}

export function canRedo(history: PlannerHistory): boolean {
  return history.future.length > 0;
}

/** Stable structural signature used to detect unsaved edits without UI-only fields. */
export function serializeDraftSignature(state: DesignPlannerState): string {
  const comparable = {
    name: state.name ?? '',
    lofts: state.lofts ?? [],
    skin: state.skin ?? '',
    grid: state.grid ?? null,
    consist: state.consist ?? null,
    stack: state.stack ? { frame: state.stack.frame ?? '', boosters: state.stack.boosters ?? 0, pieces: state.stack.pieces ?? [] } : null,
    graph: state.graph ? { nodes: state.graph.nodes ?? [], edges: state.graph.edges ?? [] } : null,
    route: state.route ? { mode: state.route.mode ?? '', heading: state.route.heading ?? 1, length: state.route.length ?? 0, width: state.route.width ?? 0, hull: state.route.hull ?? '', steps: state.route.steps ?? [] } : null,
    slots: state.slots ? { root_name: state.slots.root_name ?? '', nodes: state.slots.nodes ?? [] } : null,
  };
  return JSON.stringify(comparable);
}
