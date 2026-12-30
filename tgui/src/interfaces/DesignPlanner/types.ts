import type { Flag } from '../../data';

export type PlannerViewportKind = 'grid' | 'consist' | 'stack' | 'graph' | 'route' | 'slots';

export type PlannerLayerId = 'structure' | 'edges' | 'roof' | 'slots' | 'buses' | 'load';

export type PlannerLayerDef = {
  id: PlannerLayerId;
  label: string;
  short: string;
  title: string;
};

export const PLANNER_LAYERS: readonly PlannerLayerDef[] = [
  { id: 'structure', label: 'Structure', short: 'STR', title: 'Base frames, hull floors and structural pieces' },
  { id: 'edges', label: 'Shell / Edges', short: 'EDG', title: 'Perimeter walls, doors, windows, bulkheads and armour skins' },
  { id: 'roof', label: 'Roof / Decks', short: 'ROOF', title: 'Roofing, upper decks and overhead slabs' },
  { id: 'slots', label: 'Component Slots', short: 'SLOT', title: 'Installed fittings, seats, stations and furniture slots' },
  { id: 'buses', label: 'Internal Buses', short: 'BUS', title: 'Power, fuel, torque, fluid and signal connections' },
  { id: 'load', label: 'Load & Balance', short: 'LOAD', title: 'Structural support reach, mass distribution and balance' },
];

export const DEFAULT_LAYERS: Record<PlannerLayerId, boolean> = {
  structure: true,
  edges: true,
  roof: true,
  slots: true,
  buses: true,
  load: false,
};

export type CardinalEdge = 'N' | 'S' | 'E' | 'W';
export const CARDINAL_EDGES: readonly CardinalEdge[] = ['N', 'E', 'S', 'W'];

export type DesignMarkDef = {
  id?: string;
  name?: string;
  order?: number;
};

export type PartHelpEntry = {
  what?: string;
  use?: string;
  how?: string;
};

export type PalettePart = {
  key?: string;
  name?: string;
  category?: string;
  layer?: PlannerLayerId | string;
  color?: string;
  glyph?: string;
  sprite?: string;
  marks?: string[];
  turns?: Flag;
  cost?: Record<string, number>;
  age?: number;
  node?: string;
  role?: string;
  height?: number;
  length?: number;
  slot?: string;
  capabilities?: string[];
  help?: PartHelpEntry;
};

export type SkinSwatch = {
  id?: string;
  name?: string;
  color?: string;
};

export type PlannerDeckDef = {
  id?: number;
  label?: string;
  loftable?: Flag;
};

export type PlannerCategoryDef = {
  id?: string;
  label?: string;
};

export type SpriteAtlasEntry = {
  x?: number;
  y?: number;
  w?: number;
  h?: number;
  src?: string;
};

export type SpriteAtlasDef = {
  url?: string;
  tile_size?: number;
  sprites?: Record<string, SpriteAtlasEntry>;
};

export type GridCatalogConfig = {
  supports_mirror?: Flag;
  supports_box?: Flag;
  supports_edges?: Flag;
  supports_roof?: Flag;
  supports_ghost_below?: Flag;
  supports_rotate?: Flag;
  origin_one_based?: Flag;
  y_up?: Flag;
  centerline?: number;
  gunwale_min_tiles?: number;
};

export type ConsistCatalogConfig = {
  max_cars?: number;
  max_tiles?: number;
  custom_lengths?: number[];
  custom_width?: number;
  stock_cars?: PalettePart[];
};

export type StackFrameOption = {
  key?: string;
  name?: string;
  factor?: number;
  age?: number;
};

export type StackLegDef = {
  id?: string;
  name?: string;
  dv?: number;
  after?: string | null;
};

export type StackCatalogConfig = {
  max_pieces?: number;
  max_sections?: number;
  storey_sections?: number;
  frames?: StackFrameOption[];
  booster_options?: number[];
  legs?: StackLegDef[];
};

export type GraphBusType = {
  id?: string;
  label?: string;
  color?: string;
  dash?: string;
};

export type GraphCatalogConfig = {
  mode?: 'contraption' | 'bus' | string;
  side?: number;
  max_nodes?: number;
  max_edges?: number;
  max_reach?: number;
  bus_types?: GraphBusType[];
  can_forecast?: Flag;
};

export type RouteLegendItem = {
  id?: string;
  glyph?: string;
  label?: string;
  color?: string;
};

export type RouteCatalogConfig = {
  kind?: 'water' | 'harbor' | string;
  side?: number;
  max_steps?: number;
  modes?: { id?: string; label?: string }[];
  hulls?: { id?: string; label?: string; length?: number; width?: number }[];
  terrain_legend?: RouteLegendItem[];
};

export type SlotDef = {
  id?: string;
  label?: string;
  slot_type?: string;
  required?: Flag;
  parent?: string;
  allowed_keys?: string[];
};

export type SlotsCatalogConfig = {
  root_label?: string;
  slot_defs?: SlotDef[];
};

export type PlannerDomainAction = {
  id?: string;
  label?: string;
  title?: string;
  disabled?: Flag;
  active?: Flag;
};

export type GridCellState = {
  base?: string;
  piece?: string;
  dir?: number;
  roof?: string;
  edges?: Partial<Record<CardinalEdge, string>>;
  edge_skins?: Partial<Record<CardinalEdge, string>>;
  slots?: string[];
  furniture?: string;
  load?: number;
  note?: string;
};

export type GridData = {
  width?: number;
  height?: number;
  cells?: Record<string, GridCellState>;
  decks?: Record<string, Record<string, GridCellState>>;
};

export type ConsistCarState = {
  id?: string;
  kind?: string;
  name?: string;
  custom?: Flag;
  length?: number;
  floor?: string;
  roof?: string;
  grid?: GridData;
};

export type ConsistData = {
  cars?: ConsistCarState[];
  selected_car?: number;
};

export type StackStageSummary = {
  label?: string;
  dv?: number;
  twr?: number;
  start?: number;
  end?: number;
};

export type StackLegStatus = {
  id?: string;
  name?: string;
  ok?: Flag;
  dv_need?: number;
  dv_have?: number;
  twr?: number;
  why?: string;
};

export type StackData = {
  frame?: string;
  boosters?: number;
  pieces?: string[];
  stages?: StackStageSummary[];
  legs?: StackLegStatus[];
};

export type GraphPort = {
  id?: string;
  label?: string;
  bus?: string;
  dir?: 'in' | 'out' | 'both' | string;
};

export type GraphNodeState = {
  id?: string;
  key?: string;
  label?: string;
  role?: string;
  x?: number;
  y?: number;
  ports?: GraphPort[];
};

export type GraphEdgeState = {
  id?: string;
  from?: string;
  to?: string;
  from_port?: string;
  to_port?: string;
  bus?: string;
  label?: string;
};

export type GraphData = {
  nodes?: GraphNodeState[];
  edges?: GraphEdgeState[];
  active_bus?: string;
  forecast?: { trigger_id?: string; lines?: string[] } | null;
};

export type RouteStepState = {
  x?: number;
  y?: number;
  part?: string;
};

export type RouteSurveyTile = {
  terrain?: string;
  elevation?: number;
  los?: Flag;
  obstructed?: Flag;
  corridor?: Flag;
  label?: string;
};

export type RouteSurveyData = {
  site_label?: string;
  heading_label?: string;
  rows?: number;
  cols?: number;
  tiles?: Record<string, RouteSurveyTile>;
};

export type RouteData = {
  mode?: string;
  heading?: number;
  length?: number;
  width?: number;
  hull?: string;
  steps?: RouteStepState[];
  survey?: RouteSurveyData | null;
};

export type SlotInstalledPart = {
  key?: string;
  name?: string;
  detail?: string;
  condition?: number;
  capabilities?: string[];
  fault?: string | null;
};

export type SlotNodeState = {
  id?: string;
  label?: string;
  slot_type?: string;
  required?: Flag;
  installed?: SlotInstalledPart | null;
  allowed_keys?: string[];
  children?: SlotNodeState[];
};

export type SlotsData = {
  root_name?: string;
  nodes?: SlotNodeState[];
  capabilities?: string[];
  faults?: string[];
};

export type DesignPlannerState = {
  name?: string;
  code?: string;
  saved_code?: string;
  active_deck?: number;
  lofts?: number[];
  skin?: string;
  grid?: GridData;
  consist?: ConsistData;
  stack?: StackData;
  graph?: GraphData;
  route?: RouteData;
  slots?: SlotsData;
};

export type PlannerPreset = {
  id?: string;
  name?: string;
  code?: string;
  summary?: string;
  state?: DesignPlannerState;
};

export type PlannerFigureRow = {
  label?: string;
  value?: string | number;
  unit?: string;
  tone?: string;
  detail?: string;
};

export type PlannerCheckFinding = {
  level?: string;
  text?: string;
  cells?: string[];
  deck?: number | string;
  part?: string;
};

export type DesignPlannerCatalog = {
  kind?: string;
  title?: string;
  viewport?: PlannerViewportKind | string;
  code_prefix?: string;
  code_max?: number;
  width?: number;
  height?: number;
  min_width?: number;
  max_width?: number;
  min_height?: number;
  max_height?: number;
  decks?: PlannerDeckDef[];
  categories?: PlannerCategoryDef[];
  parts?: PalettePart[];
  marks?: DesignMarkDef[];
  help?: Record<string, PartHelpEntry>;
  skins?: SkinSwatch[];
  layers?: PlannerLayerId[];
  presets?: PlannerPreset[];
  sprite_atlas?: SpriteAtlasDef | null;
  grid?: GridCatalogConfig;
  consist?: ConsistCatalogConfig;
  stack?: StackCatalogConfig;
  graph?: GraphCatalogConfig;
  route?: RouteCatalogConfig;
  slots?: SlotsCatalogConfig;
  domain_actions?: PlannerDomainAction[];
};

export type DesignPlannerData = {
  revision?: number;
  catalog?: DesignPlannerCatalog;
  state?: DesignPlannerState;
  figures?: PlannerFigureRow[];
  checks?: PlannerCheckFinding[];
  status_text?: string;
  read_only_reason?: string;
};

const SAFE_SPRITE_RE = /^[a-z0-9][a-z0-9_.-]{0,79}\.png$/i;

/** Accepts only bare PNG file names sent by the server; rejects URLs and traversal. */
export function safeSpriteName(value: unknown): string {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  if (!trimmed || trimmed.includes('..') || !SAFE_SPRITE_RE.test(trimmed)) return '';
  return trimmed;
}

const VIEWPORT_BY_KIND: Record<string, PlannerViewportKind> = {
  SHIP: 'grid',
  SUB: 'grid',
  CAR: 'grid',
  AIR: 'grid',
  RAIL: 'grid',
  HOUSE: 'grid',
  STATION: 'grid',
  CRAFT: 'grid',
  SEABASE: 'grid',
  TRAIN: 'consist',
  ROCKET: 'stack',
  MECH: 'graph',
  BUS: 'graph',
  WATER: 'route',
  HARBOR: 'route',
  GUN: 'slots',
  FURNITURE: 'slots',
  COMPUTER: 'slots',
  MACHINE: 'slots',
};

const VALID_VIEWPORTS = new Set<PlannerViewportKind>(['grid', 'consist', 'stack', 'graph', 'route', 'slots']);

export function resolveViewportKind(catalog?: DesignPlannerCatalog): PlannerViewportKind {
  const explicit = String(catalog?.viewport ?? '').toLowerCase() as PlannerViewportKind;
  if (VALID_VIEWPORTS.has(explicit)) return explicit;
  const kind = String(catalog?.kind ?? '').toUpperCase();
  return VIEWPORT_BY_KIND[kind] ?? 'grid';
}

export function resolveActiveLayers(catalog?: DesignPlannerCatalog): PlannerLayerDef[] {
  const listed = Array.isArray(catalog?.layers) && catalog.layers.length ? new Set(catalog.layers) : null;
  return listed ? PLANNER_LAYERS.filter(layer => listed.has(layer.id)) : [...PLANNER_LAYERS];
}

export function nextDir(dir: number): number {
  switch (dir) {
    case 1: return 4; // N -> E
    case 4: return 2; // E -> S
    case 2: return 8; // S -> W
    default: return 1; // W -> N
  }
}

export function dirLabel(dir: number): string {
  switch (dir) {
    case 1: return 'North';
    case 2: return 'South';
    case 4: return 'East';
    case 8: return 'West';
    default: return 'North';
  }
}

export function partGlyph(part?: PalettePart): string {
  if (!part) return '?';
  if (part.glyph && String(part.glyph).trim()) return String(part.glyph).trim().slice(0, 3);
  const key = String(part.key ?? '').trim();
  if (key && key.length <= 3) return key;
  const name = String(part.name ?? '').trim();
  return name ? name.slice(0, 2).toUpperCase() : '?';
}

export function partHelpFor(catalog: DesignPlannerCatalog | undefined, key: string): PartHelpEntry | null {
  if (!key) return null;
  const part = (catalog?.parts ?? []).find(p => String(p.key ?? '') === key);
  if (part?.help && (part.help.what || part.help.use || part.help.how)) return part.help;
  const direct = catalog?.help?.[key];
  if (direct && (direct.what || direct.use || direct.how)) return direct;
  return null;
}
