export type Flag = number | boolean | null;

export type ManaPoolView = {
  W?: number;
  U?: number;
  B?: number;
  R?: number;
  G?: number;
  C?: number;
  S?: number;
  restricted?: { mana?: string; restriction?: string }[];
};

export type ZoneCountsView = {
  library?: number;
  hand?: number;
  graveyard?: number;
  exile?: number;
  outside?: number;
};

export type CardView = {
  id?: number;
  incarnation?: number;
  owner?: number;
  controller?: number;
  cardKey?: string;
  name?: string;
  scryfallId?: string;
  manaCost?: string;
  typeLine?: string;
  oracleText?: string;
  faceDown?: boolean;
  transformed?: boolean;
  face?: string | null;
  types?: string[];
  subtypes?: string[];
  colors?: string[];
  power?: number | null;
  toughness?: number | null;
  keywords?: string[];
  isCommander?: boolean;
};

export type BattlefieldCardView = CardView & {
  veil?: string | null;
  doors?: string[];
  tapped?: boolean;
  sick?: boolean;
  damage?: number;
  shields?: number;
  suspected?: boolean;
  goadedBy?: number | null;
  prepared?: boolean;
  attachedTo?: number | null;
  chosen?: string | null;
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
  ring?: number;
  blessed?: boolean;
  storied?: boolean;
  lost?: boolean;
  lossReason?: string | null;
  landsPlayed?: number;
  autoPass?: boolean;
  commanderDamage?: Record<string, number>;
  manaPool?: ManaPoolView;
  counts?: ZoneCountsView;
  hand?: CardView[];
  graveyard?: CardView[];
  outside?: CardView[];
};

export type StackItemView = {
  stackId?: number;
  objectId?: number;
  incarnation?: number;
  controller?: number;
  kind?: 'spell' | 'ability' | string;
  label?: string;
  text?: string;
  scryfallId?: string;
  x?: number;
  targets?: string[];
  modes?: string[];
  kicked?: boolean;
  copy?: boolean;
};

export type CombatAttackerView = {
  id?: number;
  target?: string;
  blocked?: boolean;
  minBlockers?: number;
};

export type CombatBlockerView = {
  blockerId?: number;
  attackerIds?: number[];
};

export type CombatView = {
  attackers?: CombatAttackerView[];
  blockers?: CombatBlockerView[];
};

export type PendingChoiceOption = {
  id?: string;
  label?: string;
  detail?: string;
  cardId?: number;
  scryfallId?: string;
};

export type CombatDamageBlocker = {
  id: number;
  name?: string;
  toughness?: number;
  damage?: number;
  scryfallId?: string;
};

export type PendingChoiceView = {
  id?: string;
  type?: string;
  seat?: number;
  prompt?: string;
  min?: number;
  max?: number;
  cards?: CardView[];
  options?: PendingChoiceOption[];
  attackerId?: number;
  attackerName?: string;
  attackerPower?: number;
  trample?: boolean;
  blockers?: CombatDamageBlocker[];
  defenderTarget?: string;
  commanderId?: number;
  commanderName?: string;
  destination?: string;
  soulbondSourceId?: number;
  soulbondSourceName?: string;
  items?: PendingChoiceOption[];
};

export type LegalPlayAction = {
  id?: number;
  how?: string;
  castCost?: string;
  maxX?: number;
  targetKinds?: string[];
};

export type LegalAbilityAction = {
  id?: number;
  index?: number;
  label?: string;
  isMana?: boolean;
  targetKinds?: string[];
};

export type LegalActionsView = {
  canPass?: boolean;
  plays?: LegalPlayAction[];
  abilities?: LegalAbilityAction[];
  attackCandidates?: number[];
  blockCandidates?: Record<string, number[]>;
  choiceOptions?: Record<string, unknown>;
};

export type GameView = {
  protocolVersion?: number;
  matchId?: string;
  seq?: number;
  stage?: 'mulligan' | 'playing' | 'over' | string;
  winner?: number | null;
  turn?: number;
  activeSeat?: number;
  step?: string;
  prioritySeat?: number | null;
  viewerSeat?: number | null;
  waitingOn?: number[];
  apnapOrder?: number[];
  opponents?: number[];
  decision?: string | null;
  players?: PlayerView[];
  battlefield?: BattlefieldCardView[];
  exile?: CardView[];
  command?: CardView[];
  stack?: StackItemView[];
  combat?: CombatView;
  pendingChoice?: PendingChoiceView | null;
  legalActions?: LegalActionsView;
  recentLog?: string[];
};

export type GameEvent = {
  seq?: number;
  turn?: number;
  step?: string;
  type?: string;
  visibility?: 'public' | 'private' | string;
  summary?: string;
  payload?: Record<string, unknown>;
};

export type GameCommand =
  | { type: 'play_land'; expectedSeq: number; objectId: number }
  | { type: 'cast'; expectedSeq: number; objectId: number; how?: string; x?: number; targets?: string[]; modes?: number[] }
  | { type: 'activate'; expectedSeq: number; objectId: number; abilityIndex: number; x?: number; targets?: string[] }
  | { type: 'declare_attackers'; expectedSeq: number; attackers: { id: number; target: string }[] }
  | { type: 'declare_blockers'; expectedSeq: number; blockers: { blockerId: number; attackerIds: number[] }[] }
  | { type: 'assign_combat_damage'; expectedSeq: number; choiceId?: string; assignments: Record<string, number> }
  | { type: 'choose'; expectedSeq: number; choiceId?: string; selection: string[] | number[] | string | number | boolean }
  | { type: 'pass'; expectedSeq: number }
  | { type: 'pass_turn'; expectedSeq: number }
  | { type: 'set_auto_pass'; expectedSeq: number; enabled: boolean }
  | { type: 'concede'; expectedSeq: number };

export type MtgArenaData = {
  view?: GameView | null;
  events?: GameEvent[];
  assetBaseUrl?: string;
  wsUrl?: string | null;
  sessionTicket?: string | null;
  matchId?: string | null;
  tableName?: string;
  statusMessage?: string | null;
  offline?: Flag;
  isGuest?: Flag;
  ckey?: string;
  spectating?: Flag;
  seatedCount?: number;
  maxSeats?: number;
};
