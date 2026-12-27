export type Flag = number | boolean | null;

export type ManaPoolView = Partial<Record<'W' | 'U' | 'B' | 'R' | 'G' | 'C' | 'S', number>>;

export type ZoneCountsView = {
  library?: number;
  hand?: number;
  graveyard?: number;
  exile?: number;
  outside?: number;
};

export type CardView = {
  id?: number;
  owner?: number;
  controller?: number;
  name?: string;
  scryfallId?: string | null;
  manaCost?: string | null;
  typeLine?: string;
  text?: string;
  faceDown?: Flag;
  transformed?: Flag;
  types?: string[];
  power?: number | null;
  toughness?: number | null;
  loyalty?: number | null;
  keywords?: string[];
};

export type BattlefieldCardView = CardView & {
  tapped?: Flag;
  sick?: Flag;
  damage?: number;
  attachedTo?: number | null;
  counters?: Record<string, number>;
};

export type PlayerView = {
  seat?: number;
  id?: string;
  name?: string;
  life?: number;
  poison?: number;
  energy?: number;
  speed?: number;
  lost?: Flag;
  autoPass?: Flag;
  manaPool?: ManaPoolView;
  counts?: ZoneCountsView;
  hand?: CardView[];
  graveyard?: CardView[];
};

export type StackItemView = {
  stackId?: number;
  objectId?: number;
  label?: string;
  text?: string;
  targets?: string[];
  kicked?: Flag;
  copy?: Flag;
};

export type CombatView = {
  attackers?: { id?: number; target?: string; blocked?: Flag }[];
  blockers?: { blockerId?: number; attackerIds?: number[] }[];
};

/** One thing that can be picked. `value` is what is sent back. */
export type PromptOption = {
  value: string;
  label: string;
  detail?: string;
  card?: CardView;
  objectId?: number;
  seat?: number;
  stackId?: number;
  /** Damage only: how much is enough to destroy it. */
  lethal?: number;
  /** Blockers only: which attackers it can block, and how many of them. */
  canBlock?: number[];
  most?: number;
};

/** What the server asks this player. Every question comes in this one shape. */
export type PromptView = {
  id: string;
  kind: 'wait' | 'mulligan' | 'priority' | 'attack' | 'block' | 'damage' | 'choose';
  decision?: string | null;
  text?: string;
  options?: PromptOption[];
  min?: number;
  max?: number;
  ordered?: Flag;
  buttons?: { value: string; label: string; disabled?: Flag }[];
  freeText?: string | null;
  cancel?: Flag;
  attackTargets?: { value: string; label: string }[];
  total?: number;
};

export type LegalPlayAction = { id?: number; how?: string; label?: string; castCost?: string | null };
export type LegalAbilityAction = { objectId?: number; index?: number; label?: string; isMana?: Flag };

export type GameView = {
  matchId?: string;
  seq?: number;
  stage?: 'waiting' | 'closed' | 'mulligan' | 'playing' | 'over' | string;
  practice?: Flag;
  winner?: number | null;
  turn?: number;
  activeSeat?: number;
  step?: string;
  prioritySeat?: number | null;
  viewerSeat?: number | null;
  waitingOn?: number[];
  players?: PlayerView[];
  battlefield?: BattlefieldCardView[];
  exile?: CardView[];
  command?: CardView[];
  stack?: StackItemView[];
  combat?: CombatView;
  legalActions?: { canPass?: Flag; plays?: LegalPlayAction[]; abilities?: LegalAbilityAction[] };
  prompt?: PromptView | null;
  recentLog?: string[];
};

/** The moves the server understands; see PlayerMoves in DiscordPHP-MTGPocket. */
export type GameMove =
  | { type: 'play'; cardId: number; how: string }
  | { type: 'use'; objectId: number; index: number }
  | { type: 'answer'; promptId: string; values: string[] | Record<string, number> }
  | { type: 'declare_attackers'; attackerIds: number[]; targets: Record<string, string> }
  | { type: 'declare_blockers'; blocks: Record<string, number[]> }
  | { type: 'pass' }
  | { type: 'cancel' }
  | { type: 'set_auto_pass'; autoPass: boolean }
  | { type: 'concede' };
export type GameCommand = GameMove & { expectedSeq: number };

/** A table in the list: one that waits for a player, or a game that goes on. */
export type TableView = {
  matchId?: string;
  stage?: string;
  practice?: Flag;
  players?: { name?: string }[];
  yourSeat?: number | null;
  joinable?: Flag;
};

export type MtgArenaData = {
  view?: GameView | null;
  tables?: TableView[];
  assetBaseUrl?: string | null;
  wsUrl?: string | null;
  tableName?: string;
  statusMessage?: string | null;
  offline?: Flag;
  isGuest?: Flag;
};
