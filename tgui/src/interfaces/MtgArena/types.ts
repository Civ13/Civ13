export type Flag = number | boolean | null;

export type RestrictedManaView = {
  type: string;
  amount: number;
  only?: string | string[] | null;
  stays?: Flag;
};

export type ManaPoolView = Partial<Record<'W' | 'U' | 'B' | 'R' | 'G' | 'C' | 'S', number>> & {
  restricted?: RestrictedManaView[];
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
  subtypes?: string[];
  colors?: string[];
  power?: number | null;
  toughness?: number | null;
  loyalty?: number | null;
  keywords?: string[];
  isCommander?: Flag;
};

export type BattlefieldCardView = CardView & {
  tapped?: Flag;
  sick?: Flag;
  damage?: number;
  attachedTo?: number | null;
  counters?: Record<string, number>;
  token?: Flag;
  /** It stays tapped in its controller's next untap step. */
  frozen?: Flag;
  /** What the card itself says, to tell whether it is stronger or weaker now. */
  printedPower?: number | null;
  printedToughness?: number | null;
  defense?: number | null;
  /** How many times it regenerates this turn. */
  shields?: number;
  suspected?: Flag;
  goadedBy?: number | null;
  prepared?: Flag;
  /** How it came to be face down (e.g. morph, manifest, disguise). */
  veil?: string | null;
  /** Unlocked doors of a Room permanent (`left`, `right`). */
  doors?: string[];
  /** Chosen value (creature type, color, card name, etc.). */
  chosen?: string | null;
};

/** One thing that just happened; see "What just happened" in the game server's arena-server.md. */
export type RecentEvent = {
  seq: number;
  type: 'cast' | 'ability' | 'move' | 'damage' | 'life';
  id?: number;
  seat?: number;
  card?: CardView | null;
  /** `p:<seat>`, `o:<id>` or `s:<id>`. */
  targets?: string[];
  target?: string;
  from?: string;
  to?: string;
  token?: Flag;
  amount?: number;
  combat?: Flag;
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
  blessed?: Flag;
  storied?: Flag;
  landsPlayed?: number;
  commanderDamage?: Record<string, number>;
  lost?: Flag;
  autoPass?: Flag;
  /** The Scryfall id of the back of their cards, see backImage. */
  back?: string | null;
  /** Whether they pass until something happens. Only a player's own is told. */
  passing?: Flag;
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
  attackers?: { id?: number; target?: string; blocked?: Flag; minBlockers?: number }[];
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
  /** Advice for a beginner, in games against the computer. */
  tip?: string | null;
};

export type LegalPlayAction = { id?: number; how?: string; label?: string; castCost?: string | null };
export type LegalAbilityAction = { objectId?: number; index?: number; label?: string; isMana?: Flag };

export type GameView = {
  rulesMode?: string;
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
  legalActions?: { canPass?: Flag; canPassUntil?: Flag; plays?: LegalPlayAction[]; abilities?: LegalAbilityAction[] };
  prompt?: PromptView | null;
  recentLog?: string[];
  recentEvents?: RecentEvent[];
  /** The solo battle this is. */
  battle?: { id?: string; name?: string } | null;
  /** What the game brought this player, once it is over. */
  result?: { points?: number; packs?: number; first?: Flag; done?: DoneView[]; unlocked?: UnlockedView[] } | null;
};

/** A mission or goal that was just reached. */
export type DoneView = { label?: string; points?: number; packs?: number };

/** A card back, or pictures for the basic lands. */
export type UnlockedView = { kind?: 'back' | 'lands'; id?: string; name?: string };
export type LookView = UnlockedView & {
  owned?: Flag;
  /** The player has not seen it since it was unlocked. */
  isNew?: Flag;
  /** How to unlock it, in a sentence. */
  how?: string;
  progress?: number;
  goal?: number;
  /** What it costs, when it is bought. */
  price?: number;
  /** The Scryfall id of a back. */
  picture?: string | null;
  /** The five lands with these pictures. */
  cards?: OwnedCardView[];
};
/** All there is to choose from, and what is chosen: a back, and by the name of each land the id of its pictures. */
export type LooksView = { back?: string; lands?: Record<string, string>; looks?: LookView[] };

/** A card outside a game: in a pack, the collection or a deck. */
export type OwnedCardView = CardView & {
  key?: string;
  rarity?: string;
  colors?: string[];
  manaValue?: number;
  /** How many the player owns; null for basic lands, which are free. */
  count?: number | null;
  /** How many of them are in decks. */
  used?: number;
  buy?: number;
  sell?: number;
  /** How many are in the deck that is looked at. */
  copies?: number;
  isNew?: Flag;
};

export type StageView = {
  id?: string;
  name?: string;
  life?: number;
  colors?: string[];
  points?: number;
  packs?: number;
  card?: OwnedCardView | null;
  cleared?: Flag;
  open?: Flag;
};
/** `unlocks`: what winning every battle of the chapter unlocks. */
export type ChapterView = { name?: string; text?: string; stages?: StageView[]; unlocks?: UnlockedView[] };
export type MissionView = { label?: string; progress?: number; goal?: number; points?: number; packs?: number };
export type StarterView = { id?: string; name?: string; text?: string; colors?: string[]; card?: OwnedCardView | null };
export type DeckSummary = { id?: string; name?: string; size?: number; colors?: string[]; active?: Flag; problem?: string | null; card?: OwnedCardView | null };

/** How things stand for a player between games. */
export type HomeView = {
  name?: string;
  points?: number;
  wins?: number;
  losses?: number;
  draws?: number;
  cards?: number;
  kinds?: number;
  /** What the spare copies would sell for. */
  extras?: number;
  packs?: number;
  /** Seconds until the next free pack; 0 when it can be opened. */
  freePackIn?: number;
  sets?: { code?: string; name?: string; price?: number; colors?: string[] }[];
  starter?: string | null;
  starters?: StarterView[];
  decks?: DeckSummary[];
  /** Whether decks can be asked for in the player's own words. */
  deckHelp?: boolean;
  missions?: { daily?: MissionView[]; weekly?: MissionView[]; dailyEndsIn?: number; weeklyEndsIn?: number };
  goals?: MissionView[];
  chapters?: ChapterView[];
  /** The Scryfall id of the back of the player's cards. */
  back?: string | null;
  /** How many backs and lands they unlocked and have not seen yet. Not there on a game server that has none. */
  newLooks?: number;
};
export type PackView = { set?: string; color?: string; cards?: OwnedCardView[]; done?: DoneView[] };
export type CardPageView = { page?: number; pages?: number; found?: number; have?: number; cards?: OwnedCardView[] };
export type DeckDetailView = { id?: string; name?: string; cards?: OwnedCardView[]; problem?: string | null };
export type DeckChangeView = { out?: string | null; in?: string | null; count?: number; why?: string };
/** An answer about decks, or `waiting`: the seconds after which to ask for it again by its id. */
export type HelpView = { id?: string; waiting?: number; task?: 'build' | 'improve' | 'question'; lines?: string[]; changes?: DeckChangeView[]; deck?: DeckDetailView };
export type ReceiptView = { points?: number; cards?: number; names?: string[] };

/** The last answer to a request between games. `nr` tells a new answer from one that is only shown again. */
export type PocketView = {
  nr?: number;
  home?: HomeView;
  pack?: PackView;
  cards?: CardPageView;
  deck?: DeckDetailView;
  help?: HelpView;
  bought?: ReceiptView;
  sold?: ReceiptView;
  looks?: LooksView;
  unlocked?: UnlockedView[];
};

/** The moves the server understands; see PlayerMoves in DiscordPHP-MTGPocket. */
export type GameMove =
  | { type: 'play'; cardId: number; how: string }
  | { type: 'use'; objectId: number; index: number }
  | { type: 'answer'; promptId: string; values: string[] | Record<string, number> }
  | { type: 'declare_attackers'; attackerIds: number[]; targets: Record<string, string> }
  | { type: 'declare_blockers'; blocks: Record<string, number[]> }
  | { type: 'pass' }
  | { type: 'pass_until' }
  | { type: 'stop_passing' }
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
  pocket?: PocketView | null;
  assetBaseUrl?: string | null;
  wsUrl?: string | null;
  tableName?: string;
  statusMessage?: string | null;
  offline?: Flag;
  isGuest?: Flag;
};
