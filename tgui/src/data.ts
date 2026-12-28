// The snapshot each window receives from the server. Every field is optional:
// a screen must cope with a missing one rather than trust the server's shape.
// A window's sample data in src/fixtures.mts is checked against these types.
export type Flag = boolean | number;

export type WarehouseData = { items?: { name?: string; amount?: number }[] };
export type ChemistryData = {
  amount?: number; glass?: Flag; isBeakerLoaded?: Flag; beakerCurrentVolume?: number | null; beakerMaxVolume?: number | null;
  chemicals?: { id?: string; title?: string }[]; beakerContents?: { name?: string; volume?: number }[];
};
export type AppearanceData = {
  change_race?: Flag; change_gender?: Flag; change_hair?: Flag; change_facial_hair?: Flag;
  change_eye_color?: Flag; change_skin_tone?: Flag; change_skin_color?: Flag; change_hair_color?: Flag; change_facial_hair_color?: Flag;
  species?: { specimen?: string }[]; specimen?: string;
  genders?: { gender_name?: string; gender_key?: string }[]; gender?: string;
  hair_styles?: { hairstyle?: string }[]; hair_style?: string;
  facial_hair_styles?: { facialhairstyle?: string }[]; facial_hair_style?: string;
};
export type VendingProduct = { key?: number; name?: string; price?: number; amount?: number; color?: string | null };
export type VendingData = {
  mode?: number; modern?: Flag; company?: string; products?: VendingProduct[];
  moneyin?: number; currency_name?: string; currency_short?: string; coin?: string | null;
  product?: string; price?: number; message?: string; message_err?: Flag; panel?: Flag; speaker?: Flag;
};
export type CrewLogData = { crew?: { name?: string; job?: string }[] };
export type ShipStocksData = { stocks?: { label?: string; amount?: number; unit?: string }[] };
export type AlmanacCrop = {
  id?: string; name?: string; seasons?: string[]; outdoors?: 'suitable' | 'unsuitable' | 'unrestricted' | 'unknown';
  year_round?: Flag; hardy?: Flag; tree?: Flag; indoors?: Flag;
  harvest?: { kind?: 'food' | 'ingredient' | 'material' | 'no_nutrition' | 'unknown'; product?: string;
    serving?: string; points?: number; groups?: string[]; uses?: string[] };
};
export type FarmersAlmanacData = {
  region?: string | null; climate?: string | null; season_id?: string | null; seasons?: { id?: string; label?: string }[];
  temperature?: number; sky?: string; outlook?: string | null; crops?: AlmanacCrop[];
  weather?: { label?: string; temperature?: number; wet?: string; storm?: string }[];
};
export type ReligionListData = { religions?: { name?: string; tradition?: string; members?: number; grade?: number }[] };
export type GodConsoleTab = { id?: string; label?: string };
export type GodConsoleRow = { label?: string; value?: string | number; detail?: string; action?: string; id?: string | number };
export type GodConsoleData = {
  god_id?: string;
  god_name?: string;
  mode?: string;
  reserve?: number;
  reserve_cap?: number;
  might?: number;
  tab?: string;
  tabs?: GodConsoleTab[];
  rows?: GodConsoleRow[];
  actions?: { label?: string; action?: string; id?: string | number }[];
  notes?: string[];
};
export type SpellworkComposerData = {
  title?: string;
  trigger?: string;
  filters?: string[];
  selector?: string;
  effect?: string;
  era_mult?: number;
  estimated_cost?: number;
  stain_risk?: number;
  code?: string;
  drafts?: string[];
  triggers?: string[];
  available_filters?: string[];
  selectors?: string[];
  effects?: string[];
};
// The generic panel: sections of notes, labelled rows, item lists and buttons.
// A button sends its action with id as the value.
export type PanelButton = { label?: string; action?: string; id?: string | number; disabled?: Flag; selected?: Flag };
export type PanelSection = {
  title?: string; notes?: string[]; empty?: string; buttons?: PanelButton[];
  rows?: { label?: string; value?: string | number; tone?: string; buttons?: PanelButton[] }[];
  items?: { name?: string; detail?: string; image?: string; buttons?: PanelButton[] }[];
  table?: { columns?: string[]; rows?: PanelCell[][] };
  forms?: PanelForm[];
  chart?: { series?: { label?: string; tone?: string; points?: number[] }[]; slots?: number; top?: string; left?: string; right?: string };
};
export type PanelForm = { label?: string; action?: string; id?: string | number; button?: string;
  fields?: { name?: string; label?: string; value?: string | number; kind?: string; options?: { id?: string | number; label?: string }[] }[] };
export type PanelCell = string | number | { text?: string; tone?: string };
export type PanelData = { notes?: string[]; sections?: PanelSection[] };
export type PromptData = { message?: string; choices?: string[] };
// Icon picker: id is the 1-based answer; why is the reason an option cannot be picked now.
export type PickerOption = { id?: number; name?: string; desc?: string; details?: string[]; why?: string; image?: string; swatches?: string[]; layers?: { image?: string; tint?: string }[] };
// detail is the side pane for the row with that id: figures of it from several sides, each a stack of sprites shifted by x and y pixels, notes, chips and grouped things with counts.
export type PickerDetailItem = { name?: string; count?: number; image?: string; layers?: { image?: string; tint?: string }[] };
export type PickerLayer = { image?: string; tint?: string; x?: number; y?: number };
export type PickerDetail = { id?: number; views?: { label?: string; layers?: PickerLayer[] }[]; notes?: string[]; chips?: string[]; groups?: { title?: string; items?: PickerDetailItem[] }[]; confirm?: string };
export type PickerData = { message?: string; options?: PickerOption[]; usual?: number; more_images?: number; detail?: PickerDetail | null };
// Admin Spawn picker: the server searches its cached type list; results are the best matches.
export type SpawnMenuEntry = { path?: string; name?: string; kind?: string };
export type RememberedPortrait = { size?: number; palette?: string[]; pixels?: string };
export type RememberedPerson = { id?: string; account?: string; name?: string; kind?: string; note?: string; at?: string; portrait?: RememberedPortrait };
export type PeopleRememberedData = { people?: RememberedPerson[]; refusal?: string | null; note_limit?: number };
export type SpawnMenuData = { query?: string; kind?: string; results?: SpawnMenuEntry[]; matches?: number; limit?: number; types?: number; max_amount?: number; last?: string };
// A family is a root language and the daughters that grew out of it on this world; links say how much two members follow of each other.
export type LanguageFamilyMember = { name?: string; parent?: string; nation?: string; era?: string; depth?: number; known?: Flag; learning?: Flag; mother?: Flag };
export type LanguageFamily = { root?: string; members?: LanguageFamilyMember[]; links?: { a?: string; b?: string; percent?: number }[] };
export type KnownLanguagesData = { current_default?: string; languages?: { name?: string; prefix?: string; description?: string; is_default?: Flag }[]; families?: LanguageFamily[]; people?: PeopleFamily | null };
// The viewer's own people: where it came from (lineage, root first, ending with their own people), the peoples related to it,
// and the peoples they were raised among or welcomed by. formed is 0 for an old people; year is the calendar year or 0.
export type PeopleRow = { name?: string; language?: string; formed?: Flag; year?: number; nation?: string; homeland?: string; parents?: string[]; relation?: string };
export type PeopleFamily = { name?: string; language?: string; land?: string; lineage?: PeopleRow[]; kin?: PeopleRow[]; raised_among?: string[]; welcomed_by?: string[] };
// Character setup: appearance, traits and personal settings.
export type SetupTrait = { name?: string; cost?: number; desc?: string; note?: string; block?: string; taken?: Flag; conflicts?: string[] };
export type SetupColor = { name?: string; hex?: string };
export type CharacterSetupData = {
  // tab: the tab a newly opened window starts on (character, traits, chart, martial, crew or settings).
  tab?: string; locked?: Flag; notice?: string | null;
  character?: {
    name?: string; name_max?: number; random_name?: Flag; random_body?: Flag; summary?: string; gender?: string;
    age?: number; age_min?: number; age_max?: number; blood?: string; blood_types?: string[]; skin_tone?: number;
    hair_style?: string; hair_styles?: string[]; facial_style?: string; facial_styles?: string[];
    hair_color?: string; facial_color?: string; hair_colors?: SetupColor[]; eye_color?: string; eye_colors?: SetupColor[];
    previews?: { label?: string; front?: string; east?: string; back?: string; west?: string }[];
  };
  traits?: {
    spent?: number; earned?: number; chosen?: string[]; invalid?: string[]; error?: string | null;
    categories?: { id?: string; title?: string; note?: string; pick_one?: Flag; traits?: SetupTrait[] }[];
  };
  // chart: the birth sign. choice is "random" or a sign id; current is the living character's own sign.
  chart?: {
    choice?: string; verified?: Flag; current?: string;
    signs?: { id?: string; name?: string; season?: string; calling?: string; strengths?: string; weaknesses?: string; image?: string }[];
  };
  // martial: the school a new character is born following. choice is "none" or a school id;
  // current and current_text describe the living character's own school.
  martial?: {
    choice?: string; era?: string; current?: string; current_text?: string;
    schools?: { id?: string; name?: string; era?: string; open?: Flag; style?: string; desc?: string }[];
  };
  // crew: the posts the player would like on a crew round; absent on any other. place is 1 for the first choice in a department, 0 for none.
  crew?: {
    departments?: { id?: string; name?: string; colour?: string; posts?: { name?: string; value?: string; place?: number }[] }[];
  };
  settings?: {
    ui_style?: string; ui_styles?: string[]; cursor?: string; cursors?: string[]; client_fps?: number; fps_choices?: number[]; tutorial?: string;
    tap_step?: Flag; context_display_login?: Flag; hover_text?: number; hover_text_scale?: string; hud_scale?: string; scales?: string[]; hud_editing?: Flag;
    toggles?: { key?: string; label?: string; on?: Flag; on_label?: string; off_label?: string }[];
  };
};
// Haircut: eligible styles as rows of the shared style sheet, and the figure they are drawn on.
export type HaircutStyle = { name?: string; length?: number; row?: number; tint?: Flag };
export type HairZone = [number, number, number, number, number];
export type HairDesign = [string, string, string];
export type HaircutData = {
  sheet?: string; body?: string; self?: Flag; name?: string; hair?: string; beard?: string; hair_color?: string; beard_color?: string;
  hair_styles?: HaircutStyle[]; beard_styles?: HaircutStyle[]; seconds?: number;
  design_styles?: HaircutStyle[]; design?: HairDesign; design_regions?: HairZone[][];
  patterns?: { name: string; design: HairDesign }[];
};
// The storage window: hands, worn bags and pockets, storages nearby, the queue of moves.
export type StorageItem = { id?: string; name?: string; size?: string; size_class?: number; cost?: number; image?: string; count?: number; queued?: Flag; moving?: Flag };
export type StorageGroup = {
  id?: string; kind?: string; name?: string; image?: string; focus?: number; locked?: Flag; owner?: string; items?: StorageItem[];
  used?: number; space?: number; slots?: number | null; max_size?: number; can_dump?: Flag; can_take?: Flag; unit?: string;
  // Searching: size classes of things not seen yet, the one being looked at, and how many it holds.
  unseen?: number[]; search?: { size_class?: number; time?: number; done?: number } | null; total?: number;
};
export type StorageWindowData = {
  hands_id?: string; hands?: { side?: string; active?: Flag; item?: StorageItem }[]; you?: StorageGroup[]; near?: StorageGroup[];
  queue?: { name?: string; image?: string; to?: string; time?: number; done?: number }[]; more_images?: Flag; move_limit?: number;
};
// The modular computer. shell picks the look ("cli", "desktop" or "mobile") and every shell reads this one snapshot.
// index fields are the values the server expects back; files is present while the Files program is the active one.
export type ComputerModule = { index?: number; slot?: string; slot_label?: string; name?: string; detail?: string; icon?: string };
export type ComputerProgram = { id?: string; name?: string; desc?: string; available?: Flag; reason?: string };
export type ComputerFile = { index?: number; name?: string; size_kb?: number };
export type ComputerStore = { name?: string; used_kb?: number; capacity_kb?: number };
export type ComputerFiles = {
  drive?: ComputerStore | null; list?: ComputerFile[]; open?: { index?: number; name?: string; body?: string } | null;
  disk?: (ComputerStore & { list?: ComputerFile[] }) | null; printer?: { paper?: number } | null; max_chars?: number; max_name?: number;
};
export type ComputerData = {
  draft_reply?: { id: string; status: string };
  name?: string; shell?: string; os_name?: string; os_version?: string; boot_lines?: string[]; powered?: Flag; case_open?: Flag; status?: string;
  // battery: a phone's charge, a whole percent from 0 to 100; absent on every other machine.
  battery?: number;
  // tab: optional; the tab a newly opened window starts on (terminal or hardware).
  tab?: string;
  hardware?: ComputerModule[]; empty_slots?: { slot?: string; slot_label?: string }[];
  programs?: ComputerProgram[]; active?: string; files?: ComputerFiles | null;
  // The network, wired or wireless. lan is present while a network program is the active one, and on every screen of a phone with a network card; a non-empty fault means the machine
  // is off the network and none of the program keys below is sent. Each program key is present only while it is active.
  lan?: { hostname?: string; address?: number; fault?: string } | null;
  net?: ComputerNet | null; mail?: ComputerMail | null; chat?: ComputerChat | null; board?: ComputerBoard | null; factory?: ComputerFactory | null;
  dir?: ComputerDirectory | null; web?: ComputerWeb | null; market?: ComputerMarket | null; registry?: ComputerRegistry | null; smarthome?: ComputerSmartHome | null;
  // The crew programs of a round map with a crew; they need no network. Each key is present only while its program is active.
  manifest?: ComputerManifestDepartment[] | null; messenger?: ComputerMessenger | null;
  // The traitor uplink of a Station Crew round, present only while it is the active program.
  uplink?: ComputerUplink | null;
};
// One department of the crew: colour is a hex colour, head the head's name or null, and crew every member, the head included.
export type ComputerManifestDepartment = {
  id?: string; name?: string; colour?: string; head_title?: string; head?: string | null; crew?: { name?: string; post?: string; head?: Flag; present?: Flag }[];
};
// me is the viewer's crew name, or null when they are not crew. messages are the viewer's own, newest first.
// messenger_send's reply comes back in status.
export type ComputerMessenger = {
  me?: string | null; contacts?: { name?: string; post?: string }[]; messages?: { from?: string; to?: string; text?: string; time?: string; mine?: Flag }[]; max_chars?: number;
};
// crystals is what the viewer can spend. category is free text and groups the items; affordable is 0 when cost is more than crystals.
// uplink_buy takes an item's id and uplink_lock closes the uplink on this computer; each reply comes back in status.
export type ComputerUplink = {
  crystals?: number; items?: { id?: string; name?: string; desc?: string; category?: string; cost?: number; affordable?: Flag }[];
};
// The smart hubs this machine reaches. hub is the chosen hub's id and access the viewer's standing on it; devices are sent
// only to residents and owners. A command is typed text; the hub's reply comes back in status.
export type ComputerSmartHome = {
  hubs?: { id?: string; name?: string; owner?: string; access?: string }[]; hub?: string; access?: string;
  devices?: { label?: string; kind?: string; state?: string }[]; help?: string; max_command?: number;
};
// local: on this machine's own network; otherwise it is reached through a router.
export type ComputerDirectory = { hosts?: { hostname?: string; services?: string[]; local?: Flag; self?: Flag }[] };
// site and page are "" when none is open. pages are names without the prefix; body is plain text, drawn only as text.
export type ComputerWeb = { sites?: string[]; site?: string; pages?: string[] | null; page?: string; body?: string | null; prefix?: string };
export type ComputerMarket = {
  servers?: string[]; server?: string; ads?: { index?: number; title?: string; price?: string; seller?: string; body?: string; mine?: Flag }[];
  // moderator: this machine is the market, so it may remove any listing.
  moderator?: Flag; max_ads?: number; max_title?: number; max_body?: number;
};
export type ComputerRegistry = {
  servers?: string[]; server?: string; books?: string[]; book?: string; query?: string;
  // clerk: this machine is the registry, so it may write and strike entries.
  entries?: { index?: number; book?: string; id?: string; holder?: string; notes?: string }[]; clerk?: Flag; max_field?: number; max_notes?: number;
};
export type ComputerNet = {
  hosts?: { address?: number; hostname?: string; services?: string[]; self?: Flag }[]; machines?: number; capacity?: number;
  // verified: hosting this service needs a Discord-verified account. reason: non-empty when this machine cannot host it.
  services?: { id?: string; name?: string; on?: Flag; verified?: Flag; reason?: string }[]; max_name?: number;
};
export type ComputerMailRow = { server?: string; index?: number; from?: string; subject?: string; unread?: Flag };
export type ComputerMail = {
  servers?: string[]; inbox?: ComputerMailRow[]; open?: { server?: string; index?: number; from?: string; to?: string; subject?: string; body?: string } | null;
  max_subject?: number; max_body?: number;
};
export type ComputerChat = { servers?: string[]; server?: string; lines?: string[]; max_line?: number };
export type ComputerBoard = {
  servers?: string[]; server?: string; threads?: { title?: string; posts?: number; last?: string }[]; thread?: string;
  // moderator: this machine is the board, so it may remove posts.
  posts?: { index?: number; author?: string; body?: string }[] | null; moderator?: Flag; max_threads?: number; max_body?: number;
};
export type ComputerFactory = { monitors?: { where?: string; rows?: { name?: string; state?: string; rate?: number; power?: number; detail?: string }[] }[] };
// Body Status (code/modules/diet/body_status_window.dm). Read-only: calories, stomach, nutrient reserves, bladder and bowels.
export type BodyNutrient = { name?: string; value?: number; max?: number; adequate?: number; plenty?: number; level?: string; trend?: string; sources?: string };
export type BodyUrge = { value?: number; stage?: number; urgent?: number; certain?: number };
export type BodyStatusData = {
  calories?: number; calories_max?: number; calories_marks?: { low?: number; lean?: number; healthy?: number; set_point?: number }; calories_word?: string; work_hours?: number;
  stomach_percent?: number; stomach_max_percent?: number; stuffed?: Flag;
  groups?: BodyNutrient[]; adequate_groups?: number; stamina_bonus?: number; enjoying?: Flag;
  // Well fed, whole percents 0-10: extra practice skill gain, and stamina returned when a mining or chopping action finishes.
  practice_bonus?: number; work_refund?: number;
  malnourishment?: number; malnourish_word?: string | null; scurvy?: string | null;
  bladder?: BodyUrge; bowels?: BodyUrge; kidney_busy?: Flag;
  meals?: { name?: string; kcal?: number; nutrients?: string; minutes_ago?: number }[];
};
// The Inspect Weapon window. Pictures are file names the server already sent ("" for none). x and y place a slot on the
// weapon picture as fractions from its top left. block is why a part cannot be fitted or removed now; preview is what
// fitting or removing it would change. sockets are attachment slots; internals are a modular weapon's own parts.
export type WeaponInspectFact = { label?: string; value?: string; tone?: string };
export type WeaponInspectSlot = {
  id?: string; label?: string; tool?: string; x?: number; y?: number; parent?: string; required?: Flag;
  // ready: the tool this slot needs is at hand (by hand, a carried screwdriver, or a firearm bench next to the player).
  ready?: Flag;
  part?: { name?: string; image?: string; condition?: number; block?: string | null; preview?: string | null } | null;
};
// socket (attachments) or slot (internal parts) is the id of the slot the part goes into. pending is the salvage
// preview while the server waits for the salvage to be confirmed.
export type WeaponInspectPart = {
  ref?: string; name?: string; image?: string; socket?: string | null; slot?: string | null; condition?: number;
  block?: string | null; preview?: string | null; salvage_block?: string | null; pending?: string | null;
};
export type WeaponInspectData = {
  name?: string; image?: string; busy?: Flag; handling?: number; weight?: number; status?: WeaponInspectFact[]; needs?: WeaponInspectFact[];
  sockets?: WeaponInspectSlot[]; iron_sights?: Flag; carried?: WeaponInspectPart[];
  // readonly: the player is not holding the weapon, so nothing can be changed; where says why. Then needs is absent,
  // fitted parts carry no block or preview and no carried parts are listed. bench: the firearm bench next to the player, or null.
  readonly?: Flag; where?: string; bench?: string | null;
  internals?: { slots?: WeaponInspectSlot[]; magazines?: string[]; carried?: WeaponInspectPart[] } | null;
  // view: optional; the view a newly opened window starts on (attachments or internals). The game does not send it; previews do.
  view?: string;
};
import type { FishInfo } from './interfaces/Fishing/pond.ts';
export type { MtgArenaData } from './interfaces/MtgArena/types';
export type { DesignPlannerData } from './interfaces/DesignPlanner/types.ts';
// Fishing: the water a line is in, the fish that show there now, and what the last catch was.
export type FishingData = {
  water?: string; stand?: string; night?: Flag; hair?: string; skin?: string; reel?: Flag;
  fish?: FishInfo[]; skill?: number; hunger?: number; bait?: number; waiting?: Flag;
  reading?: string | null; conditions?: string | null; news?: { number?: number; text?: string } | null;
};
export type ToolWorkbenchData = {
  name?: string;
  domain?: string;
  busy?: Flag;
  selected?: string;
  tray?: Array<{ ref?: string; name?: string }>;
  recipes?: Array<{ id?: string; name?: string; requirements?: string }>;
};
export type GunsmithBenchData = {
  name?: string;
  busy?: Flag;
  steel?: number;
  wood?: number;
  springs?: number;
  archetypes?: Array<{ id?: string; name?: string }>;
  patterns?: Array<{ id?: string; name?: string; allowed?: Flag }>;
  blueprints?: Array<{ ref?: string; name?: string }>;
  bench_items?: Array<{ ref?: string; name?: string }>;
};
// Outbreak: choosing a survivor, and that survivor's sheet in play. points below 0 are a cost.
export type SurvivorWork = { id?: string; name?: string; points?: number; text?: string };
// fixed comes with the occupation; refused is the reason it cannot be taken now.
export type SurvivorTrait = SurvivorWork & { taken?: number; fixed?: number; refused?: string };
export type SurvivorRules = { title?: string; notes?: string[]; rows?: PanelSection['rows'] };
export type SurvivorChoiceData = { occupation?: string; points?: number; problem?: string | null; works?: SurvivorWork[]; traits?: SurvivorTrait[]; rules?: SurvivorRules };
export type SurvivorSkill = { name?: string; level?: number; pace?: string };
export type SurvivorClothes = { part?: string; nails?: number; teeth?: number; holes?: string };
export type SurvivorSheetData = {
  occupation?: string; traits?: { name?: string; text?: string }[]; kills?: number; days?: number; load?: number;
  conditions?: { text?: string; bad?: number }[]; clothes?: SurvivorClothes[]; skills?: { name?: string; skills?: SurvivorSkill[] }[]; rules?: SurvivorRules;
};
