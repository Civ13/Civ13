// One set of fictional snapshots for every window. The gallery and screenshot
// script and the unit tests read these, so a window's sample data lives in one
// place. Names and text are invented for previews. Node runs this file as it is,
// so it uses only type syntax that can be erased.
import type { AppearanceData, BodyStatusData, CharacterSetupData, ComputerData, DesignPlannerData, HaircutData, ChemistryData, CrewLogData, FarmersAlmanacData, FishingData, KnownLanguagesData, MtgArenaData, PanelData, PeopleRememberedData, PickerData, PromptData, ReligionListData, ShipStocksData, SpawnMenuData, SpellworkComposerData, StorageWindowData, SurvivorChoiceData, SurvivorSheetData, VendingData, WarehouseData, WeaponInspectData } from './data.ts';
import { mtgPocket } from './interfaces/MtgArena/fixture.mts';
import type { HomeView } from './interfaces/MtgArena/types.ts';
import type { Data } from './types.ts';
// Windows with a declared snapshot type; their fixtures are checked against it.
type Typed = {
  'appearance_changer.tmpl': AppearanceData; 'body_status.tmpl': BodyStatusData; 'character_setup.tmpl': CharacterSetupData; 'chem_disp.tmpl': ChemistryData; 'computer.tmpl': ComputerData; 'design_planner.tmpl': DesignPlannerData; 'haircut.tmpl': HaircutData; 'crew_log.tmpl': CrewLogData; 'known_languages.tmpl': KnownLanguagesData;
  'farmers_almanac.tmpl': FarmersAlmanacData; 'fishing.tmpl': FishingData; 'mtg_arena.tmpl': MtgArenaData; 'panel.tmpl': PanelData; 'people_remembered.tmpl': PeopleRememberedData; 'picker.tmpl': PickerData; 'prompt.tmpl': PromptData; 'religion_list.tmpl': ReligionListData; 'ship_stocks.tmpl': ShipStocksData; 'spawn_menu.tmpl': SpawnMenuData; 'spellwork_composer.tmpl': SpellworkComposerData; 'storage_window.tmpl': StorageWindowData; 'survivor_choice.tmpl': SurvivorChoiceData; 'survivor_sheet.tmpl': SurvivorSheetData; 'warehouse_book.tmpl': WarehouseData; 'weapon_inspect.tmpl': WeaponInspectData;
  'vending_machine.tmpl': VendingData; 'vending_machine2.tmpl': VendingData; 'vending_machine_gulag.tmpl': VendingData; 'vending_machine_taotd.tmpl': VendingData;
};
// status: the window's usual server status when it is not 2 (interactive).
export type Fixture = { name: string; template: string; title: string; width: number; height: number; data: Data; status?: number };
export const screens: Fixture[] = [];
// Window sizes as the game opens them (width, height).
const sizes = {
  'appearance_changer.tmpl': [800, 450], 'body_status.tmpl': [520, 720], 'book_reader.tmpl': [625, 650], 'character_flavor.tmpl': [500, 200], 'character_notes.tmpl': [625, 650], 'character_setup.tmpl': [860, 720],
  'chem_disp.tmpl': [390, 655], 'computer.tmpl': [640, 480], 'crafting_atlas.tmpl': [1000, 700], 'crafting_window.tmpl': [940, 680], 'crew_log.tmpl': [500, 520], 'dagger_shuttle_terminal.tmpl': [780, 600], 'design_planner.tmpl': [1180, 760], 'eft_post_raid.tmpl': [640, 520], 'eft_safehouse_terminal.tmpl': [820, 660],
  'farmers_almanac.tmpl': [620, 640], 'faction_creation.tmpl': [620, 900], 'fishing.tmpl': [664, 540], 'frontier_squad_hud.tmpl': [520, 480], 'god_console.tmpl': [720, 560], 'gunsmith_bench.tmpl': [760, 620], 'haircut.tmpl': [800, 660], 'faction_list.tmpl': [420, 520], 'faction_symbol.tmpl': [620, 760], 'known_languages.tmpl': [600, 480],
  'paper_editor.tmpl': [625, 650], 'panel.tmpl': [380, 420], 'people_remembered.tmpl': [620, 640], 'photo_viewer.tmpl': [360, 400], 'picker.tmpl': [470, 550], 'prompt.tmpl': [420, 240], 'recruitment_station.tmpl': [520, 640],
  'religion_list.tmpl': [450, 450], 'research_bench.tmpl': [900, 680], 'research_book.tmpl': [620, 660], 'ship_stocks.tmpl': [500, 520], 'spawn_menu.tmpl': [640, 640], 'spellwork_composer.tmpl': [720, 480], 'storage_window.tmpl': [760, 600], 'survivor_choice.tmpl': [1152, 675], 'survivor_sheet.tmpl': [820, 500], 'tech_tree.tmpl': [900, 680], 'titan_bay_customizer.tmpl': [720, 560], 'tool_workbench.tmpl': [640, 560],
  'vending_machine.tmpl': [540, 600], 'vending_machine2.tmpl': [540, 600], 'vending_machine_gulag.tmpl': [540, 600], 'vending_machine_taotd.tmpl': [540, 600],
  'warehouse_book.tmpl': [400, 500], 'weapon_inspect.tmpl': [720, 760], 'wiremod_circuit.tmpl': [760, 700], 'mtg_arena.tmpl': [1120, 720],
} satisfies Record<string, [number, number]>;
function add<T extends keyof typeof sizes>(name: string, template: T, data: T extends keyof Typed ? Typed[T] : Data, title?: string, size?: [number, number], status?: number) {
  const [width, height] = size ?? sizes[template];
  screens.push({ name, template, title: title ?? name.replace(/-/g, ' ').replace(/^./, c => c.toUpperCase()), width, height, data, ...(status === undefined ? {} : { status }) });
}
const node = (id: string, name: string, status_text: string, extra: Data = {}) => ({ id, name, status_text, cost_ticks: 120, progress_percent: 0, era_tier: 1, min_bench_tier: 1, mode_text: 'Study', ...extra });
add('research', 'research_bench.tmpl', {
  bench_tier: 2, max_tier: 3, bench_faction: 'Dawnward Guild', owns_bench: 1,
  has_faction: 1, viewer_role: 'Researcher', viewer_faction: 'Dawnward Guild', viewer_bench_count: 2, viewer_cap: 4,
  assigned_name: 'Bronze working', assigned_status_text: 'Study in progress - 55%', queue_names: ['Iron working'], can_queue: 1,
  trees: [{ idx: 0, tree_name: 'Craft and industry', layers: [
    { layer_name: 'Foundations', nodes: [node('stone', 'Stone tools', 'Done', { progress_percent: 100 }), node('clay', 'Pottery', 'Done', { grid_col: 3, progress_percent: 100 })] },
    { layer_name: 'Bronze age', nodes: [node('bronze', 'Bronze working', 'Available', { prereq_ids: 'stone', progress_percent: 55, assignable: 1, recipe_names: ['Bronze axe', 'Bronze spear'] }), node('kiln', 'Advanced kilns', 'Available', { grid_col: 3, prereq_ids: 'clay', queueable: 1 })] },
    { layer_name: 'Iron age', nodes: [node('iron', 'Iron working', 'Locked', { prereq_ids: 'bronze', is_era_changing: 1, cost_ticks: 240 }), node('masonry', 'Masonry', 'Locked', { grid_col: 3, prereq_ids: 'kiln' })] },
  ] }, { idx: 1, tree_name: 'Agriculture', layers: [] }],
});
const known = (id: string, name: string, state: string, label: string, extra: Data = {}) => node(id, name, ({ known: 'Done', ready: 'Available' } as Record<string, string>)[state] ?? 'Locked', { state, state_label: label, ...extra });
add('tech-tree', 'tech_tree.tmpl', { tech_tree: 1, book_research: 1, focus: 'pillar', focus_seq: 1,
  trees: [{ idx: 0, tree_name: 'Craft and industry', layers: [
    { layer_name: 'Foundations', nodes: [known('stone', 'Stone tools', 'known', 'You know this'), known('clay', 'Pottery', 'ready', 'Ready to learn', { grid_col: 3 })] },
    { layer_name: 'Building', nodes: [known('masonry', 'Stone masonry', 'ready', 'Ready to learn', { prereq_ids: 'stone', groundwork: [{ id: 'stone', name: 'Stone tools', known: 1 }] }), known('kiln', 'Advanced kilns', 'locked', 'Needs groundwork', { grid_col: 3, prereq_ids: 'clay' })] },
    { layer_name: 'Monuments', nodes: [known('pillar', 'Pillars and columns', 'locked', 'Needs groundwork', { prereq_ids: 'masonry', recipe_names: ['stone pillar', 'monumental stone pillar'], groundwork: [{ id: 'masonry', name: 'Stone masonry', known: 0 }] })] },
  ] }, { idx: 1, tree_name: 'Agriculture', layers: [] }],
}, 'Tech tree');
const grid = Array.from({ length: 1024 }, (_, i) => {
  const x = i % 32, y = Math.floor(i / 32);
  if (x < 2 || x > 29 || y < 2 || y > 29) return '#d8ae58';
  if (Math.abs(x - 15.5) + Math.abs(y - 15.5) < 9) return '#f6d77f';
  return '#193c52';
});
add('faction', 'faction_creation.tmpl', { name: 'Dawnward Guild', motto: 'Build together, discover together', flavour: 'A fictional fellowship for this interface preview.', grid, color: '#f6d77f', tool: 'paint' });
add('chemistry', 'chem_disp.tmpl', { amount: 10, chemicals: ['Water', 'Carbon', 'Hydrogen', 'Oxygen', 'Nitrogen', 'Iron', 'Copper', 'Sulfur', 'Potassium', 'Sodium', 'Chlorine', 'Phosphorus'].map(title => ({ title, id: title.toLowerCase() })), isBeakerLoaded: 1, beakerCurrentVolume: 30, beakerMaxVolume: 100, beakerContents: [{ name: 'Water', volume: 20 }, { name: 'Carbon', volume: 10 }] });
add('warehouse', 'warehouse_book.tmpl', { items: [{ name: 'Oak planks', amount: 120 }, { name: 'Stone blocks', amount: 84 }, { name: 'Iron ingots', amount: 36 }, { name: 'Linen cloth', amount: 52 }, { name: 'Wheat sacks', amount: 18 }] });
// The rest of the windows, so a UI change can be compared before and after.
const craftRow = (id: string, name: string, state: string, extra: Data = {}) => ({ id, name, state, category: 'General', purpose: 'Building', pinned: 0, recent: 0, cost: '4 logs', why: '', tools: '', desc: '', built: 0, one_per_turf: 0, on_floor: 0, time: 140, makes: 1, batches: state === 'ready' ? 1 : 0, atlas: 0, image: '', ...extra });
add('religion-list', 'religion_list.tmpl', { religions: [{ name: 'Sun Wardens', tradition: 'Priests', members: 14 }, { name: 'River Mothers', tradition: 'Shamans', members: 6 }, { name: 'Order of the Ash', tradition: 'Monks', members: 0 }] });
add('spellwork-composer', 'spellwork_composer.tmpl', { title: 'Threshold Chime', trigger: 'door_opened', filters: ['has_talisman'], selector: 'local_object', effect: 'chime', era_mult: 1.15, estimated_cost: 5, stain_risk: 0, code: 'C13SPELL/1/{"v":1}' });
add('farmers-almanac', 'farmers_almanac.tmpl', {
  region: 'Gaia', climate: 'Temperate', season_id: 'WINTER', temperature: 4, sky: 'Snow',
  seasons: [{ id: 'WINTER', label: 'Winter' }, { id: 'SUMMER', label: 'Summer' }],
  crops: [
    { id: 'turnip', name: 'turnip seeds', seasons: ['WINTER', 'SUMMER'], outdoors: 'suitable', hardy: 1,
      harvest: { kind: 'food', product: 'turnip', serving: 'turnip', points: 60 } },
    { id: 'wheat', name: 'wheat seeds', seasons: ['SUMMER'], outdoors: 'suitable',
      harvest: { kind: 'food', product: 'wheat', serving: 'wheat', points: 30, uses: ['Can be milled'] } },
  ],
}, "Farmer's Almanac", undefined, 1);
add('ship-stocks', 'ship_stocks.tmpl', { stocks: ([['Treasury', 1240, 'reales'], ['Wood', 86, 'logs'], ['Cloth', 40, 'sheets'], ['Rope', 22, 'coils'], ['Food', 310, 'doses']] as [string, number, string][]).map(([label, amount, unit]) => ({ label, amount, unit })) });
add('crew-log', 'crew_log.tmpl', { crew: [['Anne Hale', 'Captain'], ['Tom Reed', 'Boatswain'], ['Will Marsh', 'Sailor'], ['Edda Stone', 'Surgeon']].map(([name, job]) => ({ name, job })) });
add('faction-list', 'faction_list.tmpl', { factions: [{ name: 'Dawnward Guild', motto: 'Build together', flavour: 'A fictional fellowship.', members: 4, symbol: '', renamed: '', nation: 'Lantern League' }, { name: 'Ash Company', members: 1, symbol: '', nation: '' }] });
add('known-languages', 'known_languages.tmpl', { current_default: 'Common', languages: [{ name: 'Common', prefix: ',0', description: 'Spoken nearly everywhere.', is_default: 1 }, { name: 'Old Tongue', prefix: ',o', description: 'A scholarly language.' }] });
// A speaker whose people's language split off: the family block under the list.
add('known-languages-family', 'known_languages.tmpl', { current_default: 'Dawnish', languages: [
  { name: 'Dawnish', prefix: ',da', description: 'Mother tongue. A language that grew out of Old Tongue among the Dawnward Guild (Medieval Age).', is_default: 1 },
  { name: 'Old Tongue', prefix: ',o', description: 'Fluent. A scholarly language.' },
  { name: 'Ashen', prefix: 'not yet speakable', description: 'Broken, 22%. Keep listening to people who speak it.' }],
  families: [{ root: 'Old Tongue', members: [
    { name: 'Old Tongue', depth: 0, known: 1 },
    { name: 'Dawnish', parent: 'Old Tongue', nation: 'Dawnward Guild', era: 'Medieval Age', depth: 1, known: 1, mother: 1 },
    { name: 'Ashen', parent: 'Old Tongue', nation: 'Ash Company', era: 'Imperial Age', depth: 1, learning: 1 }],
  links: [{ a: 'Old Tongue', b: 'Dawnish', percent: 80 }, { a: 'Old Tongue', b: 'Ashen', percent: 70 }, { a: 'Dawnish', b: 'Ashen', percent: 60 }] }],
}, 'Known languages');
// A speaker of a formed people: the "Your people" block with its lineage, kin and upbringing.
add('known-languages-people', 'known_languages.tmpl', { current_default: 'Latin', languages: [{ name: 'Latin', prefix: ',l', description: 'Mother tongue. The speech of the Hearthlanders.', is_default: 1 }],
  people: { name: 'Saltmarsh Kin', language: 'Latin', land: 'the Saltmarsh', lineage: [
    { name: 'Hearthlanders', language: 'Latin', formed: 0, year: 0, nation: '', homeland: '', parents: [] },
    { name: 'Saltmarsh Kin', language: 'Latin', formed: 1, year: 58800, nation: 'Iron Pact', homeland: 'the Saltmarsh', parents: ['Hearthlanders'] }],
  kin: [{ name: 'Tidewater Folk', language: 'Latin', formed: 1, year: 58790, nation: '', homeland: 'the Tidewater', parents: ['Hearthlanders'], relation: 'shares your roots' }],
  raised_among: ['Fjordfolk'], welcomed_by: [] },
}, 'Known languages');
add('panel', 'panel.tmpl', { sections: [
  { title: 'Lock', rows: [{ label: 'Dial', value: 35, buttons: [{ label: '-', action: 'decrement' }, { label: '+', action: 'increment' }] }, { label: 'Door', value: 'Open', tone: 'good' }], buttons: [{ label: 'Close the safe', action: 'open' }] },
  { title: 'Contents', items: [{ name: 'Ledger', detail: 'A bound book of accounts.', buttons: [{ label: 'Read', action: 'read', id: 'a' }, { label: 'Take', action: 'retrieve', id: 'a' }] }, { name: 'Silver coins', buttons: [{ label: 'Take', action: 'retrieve', id: 'b' }] }], empty: 'It is empty.' },
] }, 'Iron safe');
add('panel-readings', 'panel.tmpl', { sections: [
  { title: 'Machines', notes: ['Where is east, north of this monitor.'], table: { columns: ['Machine', 'Where', 'State', 'Items/min', 'Notes'], rows: [
    ['feeder arm', '2, 0', { text: 'running', tone: 'good' }, 12, 'only iron ingots'], ['fabricator', '3, 0', { text: 'starved', tone: 'warn' }, 0, 'Nails, 40%'], ['belts', '', { text: 'idle', tone: 'muted' }, 0, '14 belts, 0 carrying items']] } },
  { title: 'Power', rows: [{ label: 'Supply', value: '100 kW' }, { label: 'Demand', value: '62 kW', tone: 'good' }],
    chart: { slots: 60, top: '100 kW', left: 'one minute ago', right: 'now', series: [
      { label: 'supply', tone: 'good', points: Array.from({ length: 60 }, () => 100) }, { label: 'demand', tone: 'progress', points: Array.from({ length: 60 }, (_, i) => 40 + (i * 7) % 30) }] } },
] }, 'Factory monitor', [680, 560]);
add('prompt', 'prompt.tmpl', { message: 'The tide is coming in.', choices: ['Continue'] });
add('picker', 'picker.tmpl', { message: 'What do you want to knap from the flint?', usual: 0, options: [
  { id: 1, name: 'Sharp flake', desc: 'A small piece of sharpened flint rock.', details: ['About 4 s', '10% chance it breaks'] },
  { id: 2, name: 'Three arrowheads', desc: 'A knapped flint point. Attach it to an arrow or bolt shaft.', details: ['About 6 s', '25% chance it breaks'] },
  { id: 3, name: 'Flint knife', desc: 'A knapped flint blade with a wrapped grip. Sharp, but it chips with use.', details: ['About 8 s', '35% chance it breaks'] },
  { id: 4, name: 'Spearhead', desc: 'A long knapped flint point. Use it on a branch to make a spear.', details: ['About 8 s', '30% chance it breaks'] },
  { id: 5, name: 'Hand axe', desc: 'A teardrop of flint knapped sharp on both faces.', details: ['About 10 s'], why: 'Needs a larger flint' },
] }, 'Knapping');
add('picker-colours', 'picker.tmpl', { message: 'Choose a dye for the sleeves. Learning more tailoring brings more dyes.', options: [
  { id: 1, name: 'undyed', swatches: ['#ffffff'], details: ['Current'] },
  { id: 2, name: 'walnut brown', swatches: ['#6e4c30'] },
  { id: 3, name: 'madder red', swatches: ['#a8342c'] },
  { id: 4, name: 'woad blue', swatches: ['#3e5a86'] },
] }, 'Dye', [470, 466]);
// The side pane: a click shows a row there, the pane's button answers. The game sends the figure's sprites as files.
add('picker-roles', 'picker.tmpl', { message: 'Choose an available role. Round duration: 12 minutes. Autobalance: 4 Northmark 3 Southreach.', usual: 0, options: [
  { id: 1, name: 'Northmark Sergeant', desc: '', details: ['Northmark', '1 active', '1/2 slots filled'], swatches: ['#4a6a4a'] },
  { id: 2, name: 'Northmark Rifleman', desc: '', details: ['Northmark', '3 active'], swatches: ['#4a6a4a'] },
  { id: 3, name: 'Northmark Corpsman', desc: '', details: ['Northmark', '0 active', '0/2 slots filled'], swatches: ['#4a6a4a'] },
  { id: 4, name: 'Southreach Marksman', desc: 'Scharfschutze', details: ['Southreach', '1 active', '1/1 slots filled'], swatches: ['#6a4a3a'], why: 'Every slot is filled' },
], detail: { id: 1, confirm: 'Join as Northmark Sergeant',
  views: [{ label: 'Front', layers: [] }, { label: 'Back', layers: [] }],
  notes: ['You are a Northmark Sergeant. Lead your squad across the river and hold the mill.'],
  chips: ['Rifle: good', 'Pistol: good', 'Machinegun: low'],
  groups: [
    { title: 'Worn', items: [{ name: 'steel helmet' }, { name: 'field tunic' }, { name: 'leather gloves' }, { name: 'marching boots' }] },
    { title: 'Carried', items: [{ name: 'service rifle' }, { name: 'sidearm' }, { name: 'ammunition pouches' }, { name: 'field radio' }] },
    { title: 'In the ammunition pouches', items: [{ name: 'rifle magazine', count: 4 }, { name: 'bandage', count: 2 }] }] } }, 'Join round', [860, 720]);
add('vending', 'vending_machine2.tmpl', { company: 'Dawnward Trading', moneyin: 12, currency_name: 'silver', currency_short: 'sp', mode: 0, products: [{ key: 1, name: 'Bread loaf', price: 2, amount: 8 }, { key: 2, name: 'Iron hatchet', price: 14, amount: 1 }, { key: 3, name: 'Linen shirt', price: 6, amount: 0 }] });
add('recruitment', 'recruitment_station.tmpl', {
  station: 1, bound: 1, supported: 1, faction: 'Dawnward Guild', motto: 'Build together, discover together', summary: 'Open to anyone who speaks Common and has Crafting 3.', expiry_days: 3, can_unbind: 1, can_review: 1,
  queue: [{ id: 4, name: 'Mara Flint', status: 'pending', status_text: 'Waiting for review', submitted: '2 hours', expires: '2 days', intro: 'I can smith and I have my own tools.', results: ['Speaks Common: met', 'Crafting 4/10, needs 3: met'] },
    { id: 5, name: 'Jon Weir', status: 'approved', status_text: 'Approved', submitted: '1 day', expires: '1 day', exception: 1, results: ['Speaks Common: met', 'Crafting 1/10, needs 3: not met'] }],
  policy: { mode: 'manual', open: 1, language: 'Common', nonmatch: 'review', skills: [{ key: 'crafting', label: 'Crafting', level: 3 }, { key: 'farming', label: 'Farming', level: 0 }] },
  audit: ['Leader set Crafting to 3 (1 day ago)'],
});
add('crafting', 'crafting_window.tmpl', { material: 'wood logs', unit: 'log', amount: 6, image: '', makeable_only: 0, categories: ['weapons', 'joinery'], purposes: ['Tools', 'Weapons', 'Building', 'Furniture', 'Other'], working: null, more_images: 0, rows: [
  craftRow('0:1:aaaaaaaa', 'campfire', 'ready', { built: 1, one_per_turf: 1, on_floor: 1, desc: 'A campfire made with wood logs.', atlas: 1 }),
  craftRow('2:1:bbbbbbbb', '3x arrow shaft', 'ready', { category: 'weapons', purpose: 'Weapons', cost: '1 log', makes: 3, batches: 6, time: 40 }),
  craftRow('0:2:cccccccc', 'travois', 'missing', { cost: '8 logs', why: 'Needs 8 logs, you have 6' }),
  craftRow('2:2:eeeeeeee', 'shortbow', 'locked', { category: 'weapons', purpose: 'Weapons', cost: '8 logs', why: 'Needs the Archery manual' }),
] });
add('atlas', 'crafting_atlas.tmpl', { mode: 'graph', query: 'plank', era: '', processor: '', recipe_count: 2, resource_count: 1, recipes: [{ id: 'r2', name: 'Planks', era_label: '0: Stone Age' }, { id: 'r3', name: 'Plank wall', era_label: '0: Stone Age' }], resources: [{ id: 'wood_id', name: 'Wood log' }],
  detail: { id: 'r2', name: 'Planks', kind: 'Material / global', file: 'config/crafting/material_recipes_global.txt', line: 27, conditions: '', era_label: '0: Stone Age', era_basis: 'Research node', inputs: [{ id: '/material/wood', name: 'Log', quantity: '1', image: '' }], outputs: [{ id: '/obj/plank', name: 'Planks', quantity: '4', image: '' }], variants: [] } });

// Windows that had no preview before.
add('appearance', 'appearance_changer.tmpl', { change_gender: 1, genders: [{ gender_name: 'Male', gender_key: 'male' }, { gender_name: 'Female', gender_key: 'female' }], gender: 'female',
  change_hair: 1, hair_styles: ['Bald', 'Short', 'Ponytail', 'Braid', 'Bun', 'Long', 'Topknot', 'Curls'].map(hairstyle => ({ hairstyle })), hair_style: 'Braid',
  change_facial_hair: 1, facial_hair_styles: ['Shaved', 'Moustache', 'Goatee', 'Full beard'].map(facialhairstyle => ({ facialhairstyle })), facial_hair_style: 'Shaved',
  change_eye_color: 1, change_hair_color: 1, change_facial_hair_color: 1 });
add('vending-payment', 'vending_machine2.tmpl', { company: 'Dawnward Trading', moneyin: 2, currency_name: 'silver', currency_short: 'sp', mode: 1, product: 'Iron hatchet', price: 14, message: 'Please insert money to pay for the item.', message_err: 0 });
add('vending-plain', 'vending_machine.tmpl', { mode: 0, coin: 'silver coin', panel: 1, speaker: 1, products: [{ key: 1, name: 'Water flask', price: 0, amount: 6 }, { key: 2, name: 'Hardtack', price: 1, amount: 0 }] });
add('vending-gulag', 'vending_machine_gulag.tmpl', { moneyin: 30, currency_short: 'rub', mode: 0, products: [{ key: 1, name: 'Black bread', price: 10, amount: 12 }, { key: 2, name: 'Tea brick', price: 25, amount: 3 }] });
add('vending-market', 'vending_machine_taotd.tmpl', { moneyin: 5, currency_short: 'usd', mode: 0, products: [{ key: 1, name: 'Coffee', price: 2, amount: 20 }, { key: 2, name: 'Newspaper', price: 1, amount: 9 }] });
add('faction-symbol', 'faction_symbol.tmpl', { grid, color: '#f6d77f', tool: 'paint', has_saved_icon: 1, shapes: screens.find(screen => screen.name === 'faction')?.data.shapes });
add('research-book', 'research_book.tmpl', { name: 'Founding book', author: 'Mira', has_text: 1, held: 1, busy: 0,
  chapters: [
    { id: 'tools', name: 'Basic Toolmaking', state: 'known', era_name: 'Stone Age', discipline: 'Engineering', groundwork: [], study_minutes: 1, recipe_names: ['hatchet'] },
    { id: 'pottery', name: 'Pottery', state: 'study', era_name: 'Stone Age', discipline: 'Engineering', groundwork: [{ id: 'tools', name: 'Basic Toolmaking', known: 1 }], study_minutes: 1, tutor: 'Odo', recipe_names: ['clay pot', 'kiln'] },
    { id: 'bronze', name: 'Bronze Working', state: 'locked', era_name: 'Bronze Age', discipline: 'Natural Science', groundwork: [{ id: 'masonry', name: 'Stone Masonry', known: 0 }], study_minutes: 1.5, recipe_names: [] },
  ],
  unfinished: [{ id: 'masonry', name: 'Stone Masonry', percent: 30, ticks: 30, cost: 100, prototype: 'copper pickaxe', prototype_done: 0 }],
  writable: [{ id: 'fire', name: 'Firemaking', era_name: 'Stone Age', write_minutes: 2, stamina: 15 }],
  viewer: { pen: 'pencil', sheets: 3, stamina: 80, desk: 1, skills: [] } }, 'Book');
// Document windows keep their snapshot exactly as sent, so these are in the server's own shape.
const run = (text: string, bold = 0, italic = 0) => ({ text, bold, italic });
add('character-flavor', 'character_flavor.tmpl', { name: 'Mara Flint', text: 'A tall woman with soot on her sleeves.\nShe carries a smith&#39;s hammer at her belt.' }, 'Mara Flint');
// Notes arrive read-only (status 1). Memories end with a break each; discoveries are the classic page's own lines.
const br = { br: 1 };
const noteSection = (title: string, ...entries: unknown[][]) => ({ title: [run(title)], entries: entries.map(runs => ({ runs })) });
const discoveryHead = [br, br, run('Discoveries', 1), br, br];
const discovery = (label: string, observation: string, ...cautions: string[]) => [run(label, 1), run(`: ${observation}`), ...cautions.flatMap(caution => [br, run(caution, 0, 1)]), br, br];
const notesFull = { character: [run('Mara Flint')],
  sections: [
    noteSection('Role', [run('You are a '), run('Smith', 1), run('. Keep the forge lit and the village in tools.')]),
    noteSection('Birth chart', [run('Born under the Anvil, in early autumn: a smith, mason and toolmaker. Strengths: Crafting +10, Strength +5, Stamina +5. Weaknesses: Swimming -10, Bows -5, Farming -5.')]),
    noteSection('Known Languages', [run('Common')], [run('Old Tongue')]),
  ],
  memory: [run('Owes Tom Reed two iron ingots.'), br, run('The spare tongs are under the bench by the quench trough.'), br, run('Promised Odo a ploughshare before the first frost.'), br],
  discoveries: [...discoveryHead,
    ...discovery('Speckled red berry', 'smells sharp and sour.', 'One sample&#39;s smell. Eat with care.'),
    ...discovery('Pale blue berry', 'smells faintly sweet.', 'One sample&#39;s smell. Eat with care.', 'An old note. The berries may have changed since.'),
    ...discovery('Carrot', 'you enjoy the taste of carrot.')] };
add('character-notes', 'character_notes.tmpl', notesFull, 'Notes', undefined, 1);
add('character-notes-empty', 'character_notes.tmpl', { character: [run('Odo Marsh')], sections: [], memory: [run('No memories stored.')],
  discoveries: [...discoveryHead, run('No discoveries recorded.', 0, 1)] }, 'Notes', undefined, 1);
add('character-notes-narrow', 'character_notes.tmpl', { ...notesFull,
  character: [run('Maximiliana Featherstonehaugh-Cholmondeley of the Dawnward Guild')],
  sections: [...notesFull.sections, noteSection('Guild Mechanics', [run('- Press '), run('C', 1), run(' to bank the forge while holding tongs.'), br, br, run('- A_very_long_unbroken_ledger_reference_that_has_no_spaces_and_must_still_wrap_inside_the_window_0123456789.')])],
  memory: [...notesFull.memory, run('The long road north: three days past the ford, then east at the split oak, then follow the stream until the old kiln; the ore seam is behind it, and Tom Reed must not hear of it before the guild has met.'), br],
  discoveries: [...notesFull.discoveries,
    ...discovery('Grey-capped mushroom from the north wood', 'a long observation about how it smells of wet earth and iron, written down in full so that it wraps over several lines in a small window.'),
    run('Your discovery notes are full (256). New observations will not be written down.', 0, 1), br, run('Some notes are too long or damaged to show.', 0, 1)] }, 'Notes', [340, 480], 1);
add('photo', 'photo_viewer.tmpl', { name: 'Harbour at dawn', image: '', width: 192, scribble: 'The first ship of the season.' }, 'Photograph');
const ink = (text: string, extra: Data = {}) => ({ text, face: 'times', ink: '#000000', bold: false, italic: false, ...extra });
add('book', 'book_reader.tmpl', { runs: [ink('On the Working of Bronze', { bold: true }), ink('\n\nTin is scarce and copper is not. '), ink('Nine parts copper to one of tin', { italic: true }), ink(' makes a blade that holds its edge.')] }, 'Book');
add('paper', 'paper_editor.tmpl', { lease: 'a'.repeat(32), document_id: 'b'.repeat(32), revision: 1, free_space: 2900,
  languages: [{ id: 'civ13:english:v1', name: 'English' }], default_language_id: 'civ13:english:v1',
  view: { legacy_name: 'Paper', legacy_body_html: '', revision: 1, legacy_policy: 'legacy_unclassified',
    sections: [{ id: 'section-1', kind: 'body', language_id: 'civ13:english:v1', text: 'Delivered: forty oak planks and six iron ingots.', ink: '#000000', tool: 'pen' }] },
  draft_ink: 'black', draft_tool: 'pen', draft_signature: 'Mara Flint', response_serial: 1, result: 'saved' }, 'Paper');
// Character setup. Trait wording here is sample text for previews.
const trait = (name: string, cost: number, desc: string, extra: Data = {}) => ({ name, cost, desc, taken: 0, conflicts: [], ...extra });
const setup: CharacterSetupData = {
  character: {
    name: 'Maren Holt', name_max: 45, random_name: 0, random_body: 0, summary: 'Young adult, tan, female.', gender: 'female', age: 27, age_min: 18, age_max: 80,
    blood: 'O+', blood_types: ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'], skin_tone: 52,
    hair_style: 'Braid', hair_styles: ['Bald', 'Short Hair', 'Ponytail', 'Braid', 'Bun', 'Long Hair', 'Topknot', 'Curls', 'Bob', 'Crew Cut', 'Side Part', 'Undercut', 'Pigtails', 'Bedhead', 'Dreadlocks', 'Mohawk', 'Beehive', 'Parted'],
    facial_style: 'Shaved', facial_styles: ['Shaved'], hair_color: 'Brown', facial_color: 'Brown', eye_color: 'Green',
    hair_colors: [{ name: 'Black', hex: '#090806' }, { name: 'Light Brown', hex: '#6A4E42' }, { name: 'Brown', hex: '#4F3B2E' }, { name: 'Dark Brown', hex: '#3B3024' }, { name: 'Red', hex: '#B55239' }, { name: 'Blond', hex: '#E5C8A8' }, { name: 'Grey', hex: '#808080' }],
    eye_colors: [{ name: 'Black', hex: '#000000' }, { name: 'Brown', hex: '#542A0E' }, { name: 'Green', hex: '#4B7248' }, { name: 'Blue', hex: '#5EA4E7' }],
    previews: [{ label: 'Body' }, { label: 'Clothed' }],
  },
  traits: {
    spent: 5, earned: 3, chosen: ['Green Thumb', 'Agile', 'Light Eater', 'Deaf'], invalid: [], error: 'Your traits are not balanced. The sum must be 0 or less.',
    categories: [
      { id: 'playstyle', title: 'Playstyle', note: 'A way of playing. Each has its own strength and its own price.', pick_one: 1, traits: [
        trait('Green Thumb', 0, 'Playstyle. Farming trains faster and harvests yield a little more. Hunting and combat skills train slower.', { taken: 1 }),
        trait('Tinkerer', 0, 'Playstyle. Better crafting and faster engineering study. Less strength.', { conflicts: ['Green Thumb'] }),
        trait('Wanderer', 0, 'Playstyle. Stamina returns faster on the move. Your mood sinks when you stay in one place.', { conflicts: ['Green Thumb'] })] },
      { id: 'study', title: 'Field of study', note: 'The branch of learning you give yourself to.', pick_one: 1, traits: [
        trait('Naturalist', 0, 'Natural science comes quicker to you and other branches slower.', { note: 'A new field can be chosen 7 days after the last change.' }),
        trait('Physician', 0, 'Medicine comes quicker to you and other branches slower.', { block: 'You can choose again in 5 days.' })] },
      { id: 'body', title: 'Body and build', traits: [
        trait('Agile', 3, 'You move 15% faster.', { taken: 1 }), trait('Slowness', -2, 'You move 15% slower.', { conflicts: ['Agile'] }),
        trait('Tall', 1, 'More strength, less dexterity.'), trait('Short', -1, 'Less strength, better crafting.')] },
      { id: 'health', title: 'Health and diet', traits: [trait('Light Eater', 2, 'You need less food.', { taken: 1 }), trait('Glutton', -2, 'You need more food.', { conflicts: ['Light Eater'] }), trait('Hemophilia', -2, 'You bleed more.')] },
      { id: 'senses', title: 'Senses and speech', traits: [trait('Deaf', -3, 'You cannot hear at all.', { taken: 1 }), trait('Stutter', -1, 'You have a permanent stutter.')] },
    ],
  },
  chart: {
    choice: 'random', verified: 1,
    signs: [
      { id: 'ox', name: 'The Ox', season: 'Early spring', calling: 'Ploughman, hauler and builder', strengths: 'Strength +10, Farming +5, Stamina +5', weaknesses: 'Dexterity -10, Philosophy -5, Swimming -5' },
      { id: 'owl', name: 'The Owl', season: 'Early winter', calling: 'Scholar, researcher and teacher', strengths: 'Philosophy +10, Medical +5, Crafting +5', weaknesses: 'Strength -10, Stamina -5, Swords -5' },
    ],
  },
  martial: {
    choice: 'wrestling', era: 'Stone Age',
    schools: [
      { id: 'wrestling', name: 'Wrestling', era: 'Stone Age', open: 1, style: 'Grappling', desc: 'Holds, throws and pins that bring an opponent to the ground and keep them there.' },
      { id: 'boxing', name: 'Boxing', era: 'Stone Age', open: 1, style: 'Striking', desc: 'Fast, guarded punches and steady footwork.' },
      { id: 'wing_chun', name: 'Wing Chun', era: 'Early Modern Age', open: 0, style: 'Striking and grappling', desc: 'Close-range chained strikes and trapping hands.' },
    ],
  },
  crew: {
    departments: [
      { id: 'service', name: 'Service', colour: '#4c9a50', posts: [
        { name: 'Bartender', value: 'service:Bartender', place: 2 }, { name: 'Cook', value: 'service:Cook', place: 1 }, { name: 'Botanist', value: 'service:Botanist', place: 0 },
        { name: 'Janitor', value: 'service:Janitor', place: 0 }, { name: 'Curator', value: 'service:Curator', place: 0 },
        { name: 'Chaplain', value: 'service:Chaplain', place: 0 }, { name: 'Lawyer', value: 'service:Lawyer', place: 0 }, { name: 'Clown', value: 'service:Clown', place: 0 }, { name: 'Mime', value: 'service:Mime', place: 0 }] },
      { id: 'security', name: 'Security', colour: '#c0392b', posts: [
        { name: 'Security Officer', value: 'security:Security Officer', place: 0 }, { name: 'Warden', value: 'security:Warden', place: 0 }, { name: 'Detective', value: 'security:Detective', place: 1 }] },
      { id: 'engineering', name: 'Engineering', colour: '#d68910', posts: [
        { name: 'Station Engineer', value: 'engineering:Station Engineer', place: 0 }, { name: 'Reactor Operator', value: 'engineering:Reactor Operator', place: 0 }, { name: 'Atmospheric Technician', value: 'engineering:Atmospheric Technician', place: 0 }] },
    ],
  },
  settings: {
    ui_style: 'ConsoleStyle', ui_styles: ['ConsoleStyle', '1713Style', 'NewStyle'], cursor: 'Default', cursors: ['Default', 'Red Crosshair', 'Green Crosshair', 'White Crosshair'],
    client_fps: 60, fps_choices: [30, 60, 100, 120, 144], tutorial: 'in progress (3 of 9 steps done)',
    toggles: [{ key: 'SOUND_LOBBY', label: 'Lobby music', on: 1, on_label: 'Yes', off_label: 'No' }, { key: 'CHAT_OOC', label: 'OOC chat', on: 0, on_label: 'Show', off_label: 'Hide' }],
  },
};
add('character-setup', 'character_setup.tmpl', setup, 'Character Setup');
add('character-setup-traits', 'character_setup.tmpl', { ...setup, tab: 'traits' }, 'Character Setup');
add('character-setup-chart', 'character_setup.tmpl', { ...setup, tab: 'chart' }, 'Character Setup');
add('character-setup-martial', 'character_setup.tmpl', { ...setup, tab: 'martial' }, 'Character Setup');
add('character-setup-settings', 'character_setup.tmpl', { ...setup, tab: 'settings' }, 'Character Setup');
// Haircut: a long-haired, bearded character choosing among shorter styles.
const cuts = (names: string[], lengths: number[], first: number) => names.map((name, i) => ({ name, length: lengths[i], row: first + i, tint: 1 }));
const haircut: HaircutData = {
  sheet: 'civ13_haircut_styles.png', body: 'haircut_sample.png', self: 1, name: 'Tomas Reed', hair: 'Shoulder-length Hair', beard: 'Full Beard', hair_color: '#603818', beard_color: '#603818', seconds: 8,
  hair_styles: cuts(['Bald', 'Skinhead', 'Buzzcut', 'Short Hair', 'Cut Hair', 'Crewcut', 'Quiff', 'Bowl', 'Parted', 'Mohawk', 'Bedhead', 'Combover', 'Fade', 'Undercut', 'Half-banged Hair', 'Spiky', 'Dreadlocks', 'Shoulder-length Hair'], [0, 0, 1, 1, 1, 1, 1, 1, 2, 1, 2, 1, 1, 1, 2, 2, 3, 3], 0),
  beard_styles: cuts(['Shaved', '3 O\'clock Shadow', 'Goatee', 'Chinstrap', 'Mutton Chops', 'Medium Beard', 'Full Beard'], [0, 1, 1, 1, 2, 2, 3], 40),
};
// Fishing: a river bank with a baited rod, a pier over the sea at dusk, and a hole in the ice.
const swims = (id: string, kind: string, size: number, depth: number, strength: number, wary: number) => ({ id, kind, name: kind, size, depth, strength, wary, fight: 1.2 + 2 * strength });
const fishing: FishingData = {
  water: 'river', stand: 'bank', night: 0, hair: '#603818', skin: '#dba982', reel: 1, skill: 0.4, hunger: 1.2, bait: 3, waiting: 0,
  reading: 'The water is alive with fish.', conditions: 'The salmon are running.', news: { number: 1, text: 'You land a trout.' },
  fish: [swims('1', 'salmon', 0.65, 0.45, 0.7, 0.45), swims('2', 'trout', 0.45, 0.5, 0.55, 0.5), swims('3', 'catfish', 0.9, 0.92, 0.85, 0.3), swims('4', 'fish', 0.35, 0.35, 0.35, 0.2)],
};
add('fishing', 'fishing.tmpl', fishing, 'Fishing');
add('fishing-pier', 'fishing.tmpl', { ...fishing, water: 'sea', stand: 'deck', night: 1, reel: 0, bait: 0, conditions: null, news: null, fish: [swims('1', 'cod', 0.6, 0.75, 0.55, 0.25), swims('2', 'herring', 0.2, 0.3, 0.2, 0.2), swims('3', 'tuna', 1, 0.5, 1, 0.45), swims('4', 'squid', 0.4, 0.6, 0.35, 0.5)] }, 'Fishing');
add('fishing-ice', 'fishing.tmpl', { ...fishing, stand: 'ice', conditions: null, news: null }, 'Fishing');
add('haircut', 'haircut.tmpl', haircut, 'Haircut');
add('haircut-barber', 'haircut.tmpl', { ...haircut, self: 0, beard_styles: [] }, 'Haircut');
// Storage window: your things on the left, a basket, a chest and the floor on the right, one move running.
const stor = (id: string, name: string, size_class: number, extra: Data = {}) => ({ id, name, size_class, size: ['', 'tiny', 'small', 'normal', 'large', 'bulky'][size_class], cost: [0, 1, 2, 4, 8, 16][size_class], image: '', ...extra });
const storage: StorageWindowData = {
  hands_id: 'hands:a', hands: [{ side: 'left', active: 0, item: stor('i1', 'flint knife', 2) }, { side: 'right', active: 1 }],
  you: [
    { id: 'worn:b', kind: 'worn', name: 'leather backpack', used: 10, space: 16, slots: null, max_size: 3, can_dump: 1, can_take: 0, items: [stor('i2', 'rope', 3), stor('i3', 'dried meat', 2, { count: 3 }), stor('i4', 'waterskin', 2, { moving: 1 })] },
    { id: 'pockets:a', kind: 'pockets', name: 'pockets', can_dump: 1, unit: 'slots', items: [stor('i5', 'flint', 1)] },
  ],
  near: [
    { id: 'near:c', kind: 'near', name: 'woven basket', focus: 1, used: 6, space: 14, slots: 7, max_size: 3, can_dump: 1, can_take: 1, items: [stor('i6', 'wheat grain', 2, { count: 12 }), stor('i7', 'clay bowl', 2), stor('i8', 'berries', 1, { queued: 1 })] },
    { id: 'near:d', kind: 'near', name: 'hewn log chest', locked: 1, items: [] },
    { id: 'near:h', kind: 'near', name: 'wooden crate', used: 1, slots: 10, unit: 'things', can_dump: 1, can_take: 1, total: 1, items: [stor('i11', 'iron hatchet', 3)] },
    { id: 'body:f', kind: 'body', name: 'hide sling bag', owner: 'Body of Tomas Reed', used: 9, space: 16, slots: null, max_size: 3, can_dump: 0, can_take: 1, total: 5,
      items: [stor('i10', 'bone needle', 1)], search: { size_class: 2, time: 7, done: 3 }, unseen: [3, 1, 2] },
    { id: 'near:g', kind: 'near', name: 'clay storage jar', used: 4, space: 12, slots: 6, max_size: 2, can_dump: 0, can_take: 1, total: 2, items: [], unseen: [2, 2] },
    { id: 'floor:e', kind: 'floor', name: 'Floor', can_take: 1, items: [stor('i9', 'wood log', 4, { count: 2 })] },
  ],
  queue: [{ name: 'waterskin', image: '', to: 'your hands', time: 4, done: 2 }, { name: 'berries', image: '', to: 'leather backpack', time: 5, done: 0 }],
};
add('storage-window', 'storage_window.tmpl', storage, 'Storage');
add('spawn-menu', 'spawn_menu.tmpl', { query: 'rifle', kind: 'obj', matches: 212, limit: 150, types: 41873, max_amount: 50, last: '/obj/item/weapon/gun/projectile/boltaction/mosin', results: [
  { path: '/obj/item/weapon/gun/projectile/boltaction/mosin', name: 'Mosin-Nagant', kind: 'obj' },
  { path: '/obj/item/weapon/gun/projectile/boltaction/singleshot/martini_henry', name: 'Martini-Henry rifle', kind: 'obj' },
  { path: '/obj/item/weapon/gun/projectile/semiautomatic/svt', name: 'SVT-40', kind: 'obj' },
  { path: '/obj/structure/closet/crate/rifles', name: 'rifle crate', kind: 'obj' },
] }, 'Spawn');
// A plain standing figure for portrait previews: backdrop, hair, skin, clothes, legs, shoes.
function figure(hair: string, skin: string, clothes: string, legs: string) {
  const palette = ['#30271e', hair, skin, clothes, legs, '#1c1814'];
  const rows: string[] = [];
  for (let y = 0; y < 32; y++) {
    let row = '';
    for (let x = 0; x < 32; x++) {
      const inside = (left: number, right: number) => x >= left && x <= right;
      let digit = 0;
      if (y >= 3 && y <= 5 && inside(12, 19)) digit = 1;
      else if (y >= 6 && y <= 10 && inside(12, 19)) digit = inside(13, 18) ? 2 : 1;
      else if (y >= 11 && y <= 12 && inside(14, 17)) digit = 2;
      else if (y >= 13 && y <= 21 && inside(10, 21)) digit = y >= 20 && (x <= 11 || x >= 20) ? 2 : 3;
      else if (y >= 22 && y <= 28 && inside(12, 19)) digit = x === 15 || x === 16 ? 0 : 4;
      else if (y >= 29 && y <= 30 && inside(11, 20)) digit = x === 15 || x === 16 ? 0 : 5;
      row += digit.toString(16);
    }
    rows.push(row);
  }
  return { size: 32, palette, pixels: rows.join('') };
}
add('people-remembered', 'people_remembered.tmpl', { note_limit: 1000, refusal: null, people: [
  { id: 'fictionalmira', account: 'fictionalmira', name: 'Mira Ashdown', kind: 'kindly', at: '2026-11-20', note: 'Shared her bread when the stores ran out, and showed me the way back to the ford.', portrait: figure('#5a3a1c', '#d9a77c', '#4d6b3a', '#3b3026') },
  { id: 'fictionaloswin', account: 'fictionaloswin', name: 'Oswin Thatcher', kind: 'poorly', at: '2026-11-18', note: 'Took the faction tools and would not say where they went.', portrait: figure('#2a2420', '#c08a60', '#6b2e2a', '#2f2a3a') },
  { id: 'fictionalhalla', account: 'fictionalhalla', name: 'Halla Brook', kind: 'kindly', at: '2026-11-12', note: '', portrait: figure('#b9903f', '#e2b892', '#3a4f6b', '#4a3a26') },
  { id: 'fictionaltraveller', account: 'fictionaltraveller', kind: 'kindly', at: '2026-10-30', note: 'Guarded the gate all night.' },
] }, 'People you remember');
// A compact remote's circuit: each press rolls a die, multiplies or adds a bonus, reports who
// pressed it and finds a marked key. The texts and colours are the ones the game sends.
const port = (name: string, type: string, ref: string, extra: Data = {}) =>
  ({ name, type, color: ({ any: 'blue', number: 'green', string: 'orange', signal: 'teal', boolean: 'bad', list: 'white', option: 'violet', entity: 'purple' } as Record<string, string>)[type], ref, ...extra });
const circuitPart = (id: number, type: string, name: string, category: string, x: number, y: number, description: string, input_ports: Data[], output_ports: Data[], extra: Data = {}) =>
  ({ id, type: `/obj/item/circuit_component/${type}`, name, description, category, x, y, removable: 1, input_ports, output_ports, ...extra });
const operations = ['Add', 'Subtract', 'Multiply', 'Divide', 'Modulo', 'Power', 'Minimum', 'Maximum'];
const circuitParts = [
  circuitPart(1, 'compact_remote', 'Compact Remote', 'General', 20, 40, "The remote's button. Each press sends a signal on Signal, and User becomes the person who pressed it. Wire User into a text input to get their name.",
    [], [port('User', 'entity', 'output-1-1'), port('Signal', 'signal', 'output-1-2')], { removable: 0 }),
  circuitPart(2, 'random', 'Random', 'Math', 230, 40, 'Each signal on Trigger picks a whole number from Minimum to Maximum, both included. Nothing happens if Minimum is above Maximum or either is not set. The bounds are limited to 1,000,000 either side of zero.', [
    port('Minimum', 'number', 'input-2-1', { connected_to: [], current_data: 1 }), port('Maximum', 'number', 'input-2-2', { connected_to: [], current_data: 6 }),
    port('Trigger', 'signal', 'input-2-3', { connected_to: ['output-1-2'], current_data: null })], [port('Result', 'number', 'output-2-1')]),
  circuitPart(3, 'operator/arithmetic', 'Arithmetic', 'Math', 40, 290, 'Works out a number from A and B with the chosen Operation: add, subtract, multiply, divide, modulo (the remainder), power, minimum or maximum. It waits until both A and B are set. Dividing by zero, or a power with no real answer, leaves Result empty.', [
    port('A', 'number', 'input-3-1', { connected_to: ['output-2-1'], current_data: 4 }), port('B', 'number', 'input-3-2', { connected_to: [], current_data: 2 }),
    port('Operation', 'option', 'input-3-3', { connected_to: [], current_data: 'Add', datatype_data: operations })], [port('Result', 'number', 'output-3-1')]),
  circuitPart(4, 'operator/string_concat', 'String Concat', 'String', 490, 40, 'Joins text A and text B end to end. An input that is not set counts as empty text, and a number is joined as its digits. The result is cut at 5,000 characters.', [
    port('A', 'string', 'input-4-1', { connected_to: ['output-1-1'], current_data: 'Mara Voss' }), port('B', 'string', 'input-4-2', { connected_to: [], current_data: ' rolled ' })],
    [port('Result', 'string', 'output-4-1')]),
  circuitPart(5, 'variable/setter', 'Setter: last roll', 'Utility', 440, 250, 'Stores its Input in its variable whenever Input changes. Every getter of that variable then gives the new value.', [port('Input', 'number', 'input-5-1', { connected_to: ['output-3-1'], current_data: 6 })], []),
  circuitPart(6, 'direction', 'Direction', 'Entity', 400, 400, 'Finds Target from where the circuit is: the compass direction to it and the distance in tiles. It looks when Target changes and at every signal on Trigger. A target more than 7 tiles away, on another level or gone leaves both outputs empty. On the same tile Distance is 0 and Direction is empty.', [
    port('Target', 'entity', 'input-6-1', { connected_to: [], current_data: null }), port('Trigger', 'signal', 'input-6-2', { connected_to: [], current_data: null })],
    [port('Direction', 'string', 'output-6-1'), port('Distance', 'number', 'output-6-2')]),
];
add('circuit-editor', 'wiremod_circuit.tmpl', {
  on: 1, display_name: 'Dice roller', grid_mode: 1, screen_x: 0, screen_y: 0, is_admin: 0, components: circuitParts,
  component_catalog: [circuitParts[2], circuitParts[1], circuitParts[3], circuitParts[5]].map(part => ({ id: 0, type: part.type, name: part.name, description: part.description, category: part.category, x: 0, y: 0, removable: 1, input_ports: part.input_ports.map(p => ({ ...p, ref: '', connected_to: [] })), output_ports: part.output_ports.map(p => ({ ...p, ref: '' })) })),
  global_basic_types: ['number', 'boolean', 'string', 'any', 'entity'], variables: [{ name: 'last roll', datatype: 'number', color: 'green', is_list: 0 }],
  examined_name: null, examined_desc: null, examined_notices: [], examined_rel_x: 0, examined_rel_y: 0,
}, 'integrated circuit');
const computer: ComputerData = {
  name: 'minicomputer', shell: 'cli', os_name: 'Unga OS', os_version: '1969 edition', powered: 1, case_open: 0, status: '',
  boot_lines: ['UNGA OS 1969 EDITION', 'MEMORY CHECK OK', 'TAPE DRIVE READY', '1 PROGRAM LOADED'],
  hardware: [
    { index: 1, slot: 'cpu', slot_label: 'Processor', name: 'transistor logic board', detail: 'tier 1', icon: 'cpu_chip' },
    { index: 2, slot: 'drive', slot_label: 'Storage', name: 'tape drive', detail: '16 KB', icon: 'tape_drive' },
    { index: 3, slot: 'media', slot_label: 'Media', name: 'diskette reader', detail: 'data diskette inside', icon: 'disk_reader' },
  ],
  empty_slots: [{ slot: 'expansion', slot_label: 'Expansion' }],
  programs: [{ id: 'files', name: 'Files', desc: 'Write, read, print and copy text files.', available: 1, reason: '' },
    { id: 'ledger', name: 'Ledger', desc: 'Keep accounts in columns.', available: 0, reason: 'Needs a tier 2 processor.' }],
  active: '', files: null,
};
const computerFiles: ComputerData['files'] = {
  drive: { name: 'tape drive', used_kb: 1.2, capacity_kb: 16 },
  list: [{ index: 1, name: 'NOTES', size_kb: 0.4 }, { index: 2, name: 'HARBOUR LOG', size_kb: 0.8 }],
  open: null, disk: { name: 'data diskette', used_kb: 0.4, capacity_kb: 4, list: [{ index: 1, name: 'MAP', size_kb: 0.4 }] },
  printer: { paper: 12 }, max_chars: 4000, max_name: 24,
};
add('computer', 'computer.tmpl', computer, 'Minicomputer');
add('computer-files', 'computer.tmpl', { ...computer, active: 'files', status: 'Saved NOTES.', files: computerFiles }, 'Minicomputer');
add('computer-editor', 'computer.tmpl', { ...computer, active: 'files', files: { ...computerFiles, open: { index: 1, name: 'NOTES', body: 'Grain count, east store: 41 sacks.\nAsk Mira about the second tape.' } } }, 'Minicomputer');
add('computer-hardware', 'computer.tmpl', { ...computer, tab: 'hardware', case_open: 1 }, 'Minicomputer');
// The wired network programs: one fixture per program, and a machine that is off the network.
const computerLan: ComputerData = { ...computer, lan: { hostname: 'HARBOUR-1', address: 2, fault: '' } };
add('computer-net', 'computer.tmpl', { ...computerLan, active: 'net', status: 'Started the mail server.', net: {
  hosts: [{ address: 1, hostname: 'TOWNHALL', services: ['chat server', 'bulletin board'], self: 0 }, { address: 2, hostname: 'HARBOUR-1', services: ['mail server'], self: 1 }, { address: 3, hostname: 'MILL', services: [], self: 0 }],
  machines: 3, capacity: 8, max_name: 16,
  services: [{ id: 'mail', name: 'mail server', on: 1, verified: 0, reason: '' }, { id: 'chat', name: 'chat server', on: 0, verified: 1, reason: '' },
    { id: 'board', name: 'bulletin board', on: 0, verified: 1, reason: '' }, { id: 'terminals', name: 'terminal host', on: 0, verified: 0, reason: '' }],
} }, 'Minicomputer');
add('computer-mail', 'computer.tmpl', { ...computerLan, active: 'mail', mail: {
  servers: ['HARBOUR-1'], open: null, max_subject: 40, max_body: 1000,
  inbox: [{ server: 'HARBOUR-1', index: 4, from: 'TOWNHALL', subject: 'Grain tally due', unread: 1 }, { server: 'HARBOUR-1', index: 2, from: 'MILL', subject: 'Flour ready', unread: 0 }],
} }, 'Minicomputer');
add('computer-mail-open', 'computer.tmpl', { ...computerLan, active: 'mail', mail: {
  servers: ['HARBOUR-1'], max_subject: 40, max_body: 1000,
  inbox: [{ server: 'HARBOUR-1', index: 4, from: 'TOWNHALL', subject: 'Grain tally due', unread: 0 }],
  open: { server: 'HARBOUR-1', index: 4, from: 'TOWNHALL', to: 'HARBOUR-1', subject: 'Grain tally due', body: 'Send the east store count before the next ship.\nForty sacks were promised to the mill.' },
} }, 'Minicomputer');
add('computer-chat', 'computer.tmpl', { ...computerLan, active: 'chat', chat: {
  servers: ['TOWNHALL', 'MILL'], server: 'TOWNHALL', max_line: 200,
  lines: ['TOWNHALL: Chat server is up.', 'MILL: Flour is bagged, who has a cart?', 'HARBOUR-1: Cart leaves the dock at noon.', 'MILL: Good. Twelve sacks.'],
} }, 'Minicomputer');
add('computer-board', 'computer.tmpl', { ...computerLan, active: 'board', board: {
  servers: ['TOWNHALL'], server: 'TOWNHALL', thread: '', posts: null, moderator: 0, max_threads: 20, max_body: 600,
  threads: [{ title: 'Harbour rota', posts: 3, last: 'MILL' }, { title: 'Lost: one brass key', posts: 1, last: 'HARBOUR-1' }],
} }, 'Minicomputer');
add('computer-board-thread', 'computer.tmpl', { ...computerLan, active: 'board', lan: { hostname: 'TOWNHALL', address: 1, fault: '' }, board: {
  servers: ['TOWNHALL'], server: 'TOWNHALL', thread: 'Harbour rota', moderator: 1, max_threads: 20, max_body: 600,
  threads: [{ title: 'Harbour rota', posts: 2, last: 'MILL' }],
  posts: [{ index: 3, author: 'HARBOUR-1', body: 'Night watch on the east dock needs two more hands.' }, { index: 5, author: 'MILL', body: 'I can take the second night.' }],
} }, 'Minicomputer');
add('computer-factory', 'computer.tmpl', { ...computerLan, active: 'factory', factory: { monitors: [{ where: '41, 87', rows: [
  { name: 'ore crusher', state: 'working', rate: 12, power: 3.5, detail: 'iron ore' }, { name: 'smelter', state: 'starved', rate: 0, power: 0.4, detail: 'waiting for crushed ore' },
  { name: 'ingot press', state: 'working', rate: 6, power: 2, detail: '' }] }] } }, 'Minicomputer');
add('computer-lan-fault', 'computer.tmpl', { ...computer, active: 'mail', lan: { hostname: 'HARBOUR-1', address: 0, fault: 'It is not standing on data cable.' } }, 'Minicomputer');
// The 2013 desktop shell; the game opens it larger than the command line.
const desk: [number, number] = [800, 600];
const lanPrograms = [['net', 'Network', 'Name this machine, list the network and host services.'], ['dir', 'Directory', 'Every machine and service you can reach, routers included.'],
  ['mail', 'Mail', 'Send and read mail through a mail server.'], ['chat', 'Chat', 'Talk live in a chat server\'s room.'], ['board', 'Board', 'Read and post on a bulletin board server.'],
  ['web', 'Browser', 'Read the sites other players host.'], ['market', 'Market', 'Read and post listings on a player market.'],
  ['registry', 'Registry', 'Look up permits, plates, deeds and warrants in a registry.'], ['factory', 'Factory', 'Read the factory monitors on the network.'],
  ['smarthome', 'Smart Home', 'Send commands to the smart hubs on the network.']];
const desktop: ComputerData = {
  name: 'desktop computer', shell: 'desktop', os_name: 'Unga OS 94', os_version: '2013 edition', powered: 1, case_open: 0, status: '', boot_lines: ['Unga OS 94', 'Starting the desktop...'],
  hardware: [
    { index: 1, slot: 'cpu', slot_label: 'Processor', name: 'microprocessor', detail: 'tier 2', icon: 'cpu_chip_blue' },
    { index: 2, slot: 'drive', slot_label: 'Storage', name: 'hard drive', detail: '64 KB', icon: 'card_small' },
    { index: 3, slot: 'net', slot_label: 'Network', name: 'network card', detail: '', icon: 'card_ram' },
  ],
  empty_slots: [{ slot: 'media', slot_label: 'Media' }, { slot: 'expansion', slot_label: 'Expansion' }],
  programs: [{ id: 'files', name: 'Files', desc: 'Write, read, print and copy text files.', available: 1, reason: '' },
    ...lanPrograms.map(([id, name, desc]) => ({ id, name, desc, available: 1, reason: '' }))],
  active: '', files: null,
};
const desktopLan: ComputerData = { ...desktop, lan: { hostname: 'QUAY-OFFICE', address: 3, fault: '' } };
add('computer-desktop', 'computer.tmpl', desktop, 'Desktop computer', desk);
add('computer-desktop-hardware', 'computer.tmpl', { ...desktop, tab: 'hardware', case_open: 1 }, 'Desktop computer', desk);
add('computer-desktop-files', 'computer.tmpl', { ...desktop, active: 'files', status: 'Saved WWW-INDEX.', files: { ...computerFiles, drive: { name: 'hard drive', used_kb: 1.9, capacity_kb: 64 },
  list: [{ index: 1, name: 'NOTES', size_kb: 0.4 }, { index: 2, name: 'WWW-INDEX', size_kb: 0.3 }, { index: 3, name: 'WWW-PRICES', size_kb: 0.2 }], disk: null, printer: null } }, 'Desktop computer', desk);
add('computer-desktop-mail', 'computer.tmpl', { ...desktopLan, active: 'mail', mail: {
  servers: ['HARBOUR-1'], inbox: [{ server: 'HARBOUR-1', index: 4, from: 'MILL', subject: 'Flour is ready', unread: 1 }, { server: 'HARBOUR-1', index: 2, from: 'TOWNHALL', subject: 'Dock fees', unread: 0 }],
  open: null, max_subject: 40, max_body: 1000 } }, 'Desktop computer', desk);
add('computer-desktop-dir', 'computer.tmpl', { ...desktopLan, active: 'dir', dir: { hosts: [
  { hostname: 'QUAY-OFFICE', services: [], local: 1, self: 1 }, { hostname: 'HARBOUR-1', services: ['mail server', 'chat server'], local: 1, self: 0 },
  { hostname: 'TOWNHALL', services: ['bulletin board', 'registry'], local: 0, self: 0 }, { hostname: 'MILL', services: ['web site', 'market'], local: 0, self: 0 }] } }, 'Desktop computer', desk);
add('computer-desktop-web', 'computer.tmpl', { ...desktopLan, active: 'web', web: { sites: ['MILL', 'TOWNHALL'], site: 'MILL', pages: ['INDEX', 'PRICES', 'HOURS'], page: 'INDEX', prefix: 'WWW-',
  body: '# The mill on the east bank\nFlour, bran and feed, ground to order.\n\n* Today\'s list is on [[PRICES]]\n* We are open as on [[HOURS]]\n* Dock fees are posted at [[TOWNHALL/FEES]]\n\nBring your own sacks.' } }, 'Desktop computer', desk);
add('computer-desktop-web-sites', 'computer.tmpl', { ...desktopLan, active: 'web', web: { sites: ['MILL', 'TOWNHALL'], site: '', pages: null, page: '', body: null, prefix: 'WWW-' } }, 'Desktop computer', desk);
const market: ComputerData['market'] = { servers: ['MILL'], server: 'MILL', moderator: 0, max_ads: 40, max_title: 40, max_body: 600, ads: [
  { index: 3, title: 'Twelve sacks of flour', price: '4 silver a sack', seller: 'MILL', body: 'Collect at the east bank before dusk.', mine: 0 },
  { index: 5, title: 'Rope, 30 fathoms', price: '2 silver', seller: 'QUAY-OFFICE', body: '', mine: 1 }] };
add('computer-desktop-market', 'computer.tmpl', { ...desktopLan, active: 'market', status: 'Listed.', market }, 'Desktop computer', desk);
const registry: ComputerData['registry'] = { servers: ['TOWNHALL'], server: 'TOWNHALL', books: ['DEEDS', 'PERMITS', 'PLATES'], book: 'PERMITS', query: '', clerk: 0, max_field: 40, max_notes: 600, entries: [
  { index: 7, book: 'PERMITS', id: 'P-014', holder: 'Mira Vale', notes: 'Fishing, east quay. Runs to midwinter.' },
  { index: 9, book: 'PERMITS', id: 'P-015', holder: 'Oskar Dunn', notes: 'Market stall, two carts.' }] };
add('computer-desktop-registry', 'computer.tmpl', { ...desktopLan, active: 'registry', registry }, 'Desktop computer', desk);
add('computer-desktop-registry-clerk', 'computer.tmpl', { ...desktopLan, lan: { hostname: 'TOWNHALL', address: 1, fault: '' }, active: 'registry', status: 'Entry saved in PERMITS.', registry: { ...registry, clerk: 1 } }, 'Desktop computer', desk);
add('computer-registry', 'computer.tmpl', { ...computerLan, active: 'registry', registry: { ...registry, book: '', query: 'vale', entries: [registry.entries![0], { index: 12, book: 'DEEDS', id: 'D-003', holder: 'Mira Vale', notes: 'Boathouse, east quay.' }] } }, 'Minicomputer');
add('computer-laptop', 'computer.tmpl', { ...desktop, name: 'laptop', empty_slots: [], hardware: [...desktop.hardware!, { index: 4, slot: 'power', slot_label: 'Battery', name: 'laptop battery', detail: '82% charge', icon: 'laptop_battery' }] }, 'Laptop', desk);
// The smart hubs in reach, as a resident sees them; a guest gets no devices.
const smarthome: ComputerData['smarthome'] = {
  hubs: [{ id: 'hub-4f2a', name: 'hearth', owner: 'Mira Vale', access: 'resident' }, { id: 'hub-9c11', name: 'boathouse', owner: 'Tomas Reed', access: 'guest' }],
  hub: 'hub-4f2a', access: 'resident', max_command: 200,
  devices: [{ label: 'kitchen lamp', kind: 'light', state: 'on' }, { label: 'porch lamp', kind: 'light', state: 'off' }, { label: 'kettle', kind: 'plug', state: 'off' }, { label: 'front door', kind: 'lock', state: 'locked' }],
  help: 'Say "hearth" then: status, devices, time, lights on or off, a device name with on or off, lock or unlock a door, lock up, timer 5 minutes, timers, cancel timers.',
};
add('computer-desktop-smarthome', 'computer.tmpl', { ...desktopLan, active: 'smarthome', status: 'Hearth: Porch lamp off.', smarthome }, 'Desktop computer', desk);
// The 2026 phone: the same snapshot in the "mobile" shell, in the 380 x 640 window a smartphone opens.
const phoneSize: [number, number] = [380, 640];
const phone: ComputerData = {
  name: 'smartphone', shell: 'mobile', os_name: 'Unga Mobile', os_version: '2026 edition', powered: 1, case_open: 0, status: '', boot_lines: ['Unga Mobile', 'Looking for a signal...'],
  hardware: [
    { index: 1, slot: 'cpu', slot_label: 'Processor', name: 'multicore processor', detail: 'tier 3', icon: 'cpu_chip_blue' },
    { index: 2, slot: 'drive', slot_label: 'Storage', name: 'solid-state drive', detail: '256 KB', icon: 'card_small' },
    { index: 3, slot: 'net', slot_label: 'Network', name: 'cellular modem', detail: '', icon: 'card_wireless' },
  ],
  empty_slots: [],
  programs: [{ id: 'files', name: 'Files', desc: 'Write, read, print and copy text files.', available: 1, reason: '' },
    ...lanPrograms.filter(([id]) => id !== 'factory').map(([id, name, desc]) => ({ id, name, desc, available: 1, reason: '' }))],
  active: '', files: null, battery: 82,
};
const phoneLan: ComputerData = { ...phone, lan: { hostname: 'PHONE5550142', address: 7, fault: '' } };
add('computer-mobile', 'computer.tmpl', phoneLan, 'Smartphone', phoneSize);
add('computer-mobile-mail', 'computer.tmpl', { ...phoneLan, active: 'mail', mail: {
  servers: ['HARBOUR-1'], inbox: [{ server: 'HARBOUR-1', index: 1, from: 'TOWNHALL', subject: 'Dock fees due', unread: 1 }, { server: 'HARBOUR-1', index: 2, from: 'MILL', subject: 'Flour is ready', unread: 0 }],
  open: null, max_subject: 40, max_body: 1000 } }, 'Smartphone', phoneSize);
add('computer-mobile-market', 'computer.tmpl', { ...phoneLan, active: 'market', market }, 'Smartphone', phoneSize);
add('computer-mobile-smarthome', 'computer.tmpl', { ...phoneLan, active: 'smarthome', status: 'Hearth: Porch lamp off.', smarthome }, 'Smartphone', phoneSize);
add('computer-mobile-no-signal', 'computer.tmpl', { ...phone, battery: 15, active: 'chat', lan: { hostname: 'PHONE5550142', address: 0, fault: 'No signal: no cell tower or access point is in range.' } }, 'Smartphone', phoneSize);
add('computer-mobile-parts', 'computer.tmpl', { ...phone, tab: 'hardware' }, 'Smartphone', phoneSize);
// The crew programs of a round map with a crew, in each shell; they need no network.
const crewPrograms = [{ id: 'manifest', name: 'Crew Manifest', desc: 'Every department, its head and its crew with their posts.', available: 1, reason: '' },
  { id: 'messenger', name: 'Messenger', desc: 'Send short messages to anyone in the crew.', available: 1, reason: '' }];
const manifest: ComputerData['manifest'] = [
  { id: 'command', name: 'Command', colour: '#2b6cb0', head_title: 'Captain', head: 'Mira Vale', crew: [{ name: 'Mira Vale', post: 'Captain', head: 1, present: 1 }, { name: 'Tomas Reed', post: 'Pilot', head: 0, present: 1 }] },
  { id: 'engineering', name: 'Engineering', colour: '#c27c0e', head_title: 'Chief Engineer', head: null, crew: [{ name: 'Ansel Brook', post: 'Reactor technician', head: 0, present: 1 }, { name: 'Odile Marsh', post: 'Waiting for a post', head: 0, present: 0 }] },
  { id: 'medical', name: 'Medical', colour: '#2a7a52', head_title: 'Chief Physician', head: 'Ines Calder', crew: [{ name: 'Ines Calder', post: 'Chief Physician', head: 1, present: 0 }, { name: 'Pell Aster', post: 'Nurse', head: 0, present: 1 }] },
];
const messenger: ComputerData['messenger'] = {
  me: 'Tomas Reed', max_chars: 300, contacts: [{ name: 'Mira Vale', post: 'Captain' }, { name: 'Ansel Brook', post: 'Reactor technician' }, { name: 'Pell Aster', post: 'Nurse' }],
  messages: [{ from: 'Tomas Reed', to: 'Mira Vale', text: 'On my way.', time: '01:14', mine: 1 }, { from: 'Mira Vale', to: 'Tomas Reed', text: 'Bridge in five minutes, bring the docking log.', time: '01:12', mine: 0 },
    { from: 'Ansel Brook', to: 'Tomas Reed', text: 'Reactor two is back on. Hold the burn until the coolant settles.', time: '00:48', mine: 0 }],
};
for (const [slug, snapshot, title, size] of [['computer', computer, 'Minicomputer', undefined], ['computer-desktop', desktop, 'Desktop computer', desk], ['computer-mobile', phone, 'Smartphone', phoneSize]] as const) {
  const crewed = { ...snapshot, programs: [...(snapshot.programs ?? []), ...crewPrograms] };
  add(`${slug}-manifest`, 'computer.tmpl', { ...crewed, active: 'manifest', manifest }, title, size);
  add(`${slug}-messenger`, 'computer.tmpl', { ...crewed, active: 'messenger', status: 'Message sent to Mira Vale.', messenger }, title, size);
}
add('computer-mobile-messenger-guest', 'computer.tmpl', { ...phone, programs: [...(phone.programs ?? []), ...crewPrograms], active: 'messenger', messenger: { me: null, contacts: [], messages: [], max_chars: 300 } }, 'Smartphone', phoneSize);
// The traitor uplink of a Station Crew round, in each shell: 9 crystals, so the dearest items cannot be bought.
const uplinkItems: [string, string, string, string, number][] = [
  ['pistol', 'Compact pistol', 'A small handgun with one loaded magazine.', 'Weapons', 6],
  ['knife', 'Folding knife', 'A sharp blade that fits in a pocket.', 'Weapons', 2],
  ['garrote', 'Garrote', 'A wire for a quiet attack from behind.', 'Weapons', 4],
  ['charge', 'Breaching charge', 'Blows a hole in a wall or a door.', 'Weapons', 10],
  ['id', 'Blank ID card', 'Takes any name and post you write on it.', 'Stealth', 3],
  ['mask', 'Voice mask', 'Hides your face and changes your voice.', 'Stealth', 4],
  ['suit', 'Quiet shoes', 'Your steps make no sound.', 'Stealth', 2],
  ['cloak', 'Cloaking belt', 'Makes you hard to see while you stand still.', 'Stealth', 12],
  ['picks', 'Lockpick set', 'Opens locked doors and lockers.', 'Tools', 3],
  ['cutter', 'Insulated cutters', 'Cuts live wires safely.', 'Tools', 1],
  ['jammer', 'Radio jammer', 'Blocks radios near you for a short time.', 'Tools', 5],
];
const uplink: ComputerData['uplink'] = { crystals: 9, items: uplinkItems.map(([id, name, desc, category, cost]) => ({ id, name, desc, category, cost, affordable: cost <= 9 ? 1 : 0 })) };
const uplinkProgram = { id: 'uplink', name: 'Uplink', desc: 'Spend crystals on equipment.', available: 1, reason: '' };
for (const [slug, snapshot, title, size] of [['computer', computer, 'Minicomputer', undefined], ['computer-desktop', desktop, 'Desktop computer', desk], ['computer-mobile', phone, 'Smartphone', phoneSize]] as const)
  add(`${slug}-uplink`, 'computer.tmpl', { ...snapshot, programs: [...(snapshot.programs ?? []), ...crewPrograms, uplinkProgram], active: 'uplink', status: 'Bought Folding knife for 2 crystals.', uplink }, title, size);
// Body Status: a well-fed settler, and one who is hungry, short of vitamins and needs the privy.
const bodyGroup = (name: string, value: number, level: string, trend: string, sources: string) => ({ name, value, max: 150, adequate: 40, plenty: 100, level, trend, sources });
const bodyMarks = { low: 2000, lean: 4000, healthy: 8000, set_point: 15000 };
add('body-status', 'body_status.tmpl', {
  calories: 8240, calories_max: 20000, calories_marks: bodyMarks, calories_word: 'healthy', work_hours: 41, stomach_percent: 62, stomach_max_percent: 150, stuffed: 0,
  groups: [bodyGroup('carbohydrate', 112, 'plenty', 'rising', 'bread, grain, potatoes, corn or honey'), bodyGroup('protein', 74, 'adequate', 'steady', 'meat, eggs, beans or mushrooms'),
    bodyGroup('fat', 58, 'adequate', 'falling', 'meat, eggs, cheese, coconut or cooking oil'), bodyGroup('vitamins', 27, 'low', 'falling', 'vegetables, fruit, berries, turnips, mushrooms or pine bark tea')],
  adequate_groups: 3, stamina_bonus: 7, enjoying: 1, practice_bonus: 3, work_refund: 3, malnourishment: 0, malnourish_word: null, scurvy: null,
  bladder: { value: 180, stage: 1, urgent: 400, certain: 550 }, bowels: { value: 120, stage: 0, urgent: 450, certain: 550 }, kidney_busy: 0,
  meals: [{ name: 'barley bread', kcal: 420, nutrients: 'Nutrients: mostly carbohydrate.', minutes_ago: 4 }, { name: 'roast mutton', kcal: 610, nutrients: 'Nutrients: mostly protein, some fat.', minutes_ago: 38 },
    { name: 'boiled egg', kcal: 150, nutrients: 'Nutrients: mostly protein, some fat.', minutes_ago: 95 }],
}, 'Body Status');
add('body-status-hungry', 'body_status.tmpl', {
  calories: 1460, calories_max: 20000, calories_marks: bodyMarks, calories_word: 'nearly spent', work_hours: 7, stomach_percent: 118, stomach_max_percent: 150, stuffed: 1,
  groups: [bodyGroup('carbohydrate', 46, 'adequate', 'rising', 'bread, grain, potatoes, corn or honey'), bodyGroup('protein', 131, 'plenty', 'rising', 'meat, eggs, beans or mushrooms'),
    bodyGroup('fat', 22, 'low', 'steady', 'meat, eggs, cheese, coconut or cooking oil'), bodyGroup('vitamins', 6, 'depleted', 'falling', 'vegetables, fruit, berries, turnips, mushrooms or pine bark tea')],
  adequate_groups: 2, stamina_bonus: 4, enjoying: 0, practice_bonus: 2, work_refund: 2, malnourishment: 68, malnourish_word: 'severely malnourished', scurvy: 'You have scurvy. Fruit or vegetables will cure it; pine bark tea helps.',
  bladder: { value: 470, stage: 3, urgent: 400, certain: 550 }, bowels: { value: 420, stage: 2, urgent: 450, certain: 550 }, kidney_busy: 1,
  meals: [{ name: 'salt pork', kcal: 980, nutrients: 'Nutrients: mostly protein, some fat.', minutes_ago: 0 }, { name: 'ship biscuit', kcal: 260, nutrients: 'Nutrients: mostly carbohydrate.', minutes_ago: 190 }],
}, 'Body Status');
// Inspect Weapon: a rifle held at a firearm bench with a bayonet fitted and loose attachments carried, its internal parts, a fitting
// under way, the same rifle away from a bench with a bayonet and a suppressor to fit, and one in someone else's hands (look only).
const inspect: WeaponInspectData = {
  name: 'Harrow carbine', image: '', busy: 0, handling: 87, weight: 3.52, readonly: 0, bench: 'firearm maintenance bench',
  status: [{ label: 'Fires', value: 'Yes', tone: 'good' }, { label: 'Cartridge', value: '7.62x39mm' }, { label: 'Handling', value: '87%' }, { label: 'Weight', value: '3.52 kg' }],
  needs: [{ label: 'Ammunition', value: 'Unloaded', tone: 'good' }, { label: 'Screwdriver', value: 'Not carried', tone: 'muted' }, { label: 'Firearm bench', value: 'Next to you', tone: 'good' }],
  sockets: [
    { id: 'optic', label: 'Optic', tool: 'screwdriver', ready: 0, x: 0.56, y: 0.3 },
    { id: 'rail', label: 'Rail adapter', tool: 'screwdriver', ready: 0, x: 0.46, y: 0.4, parent: 'optic' },
    { id: 'muzzle', label: 'Muzzle', tool: 'by hand', ready: 1, x: 0.9, y: 0.1 },
    { id: 'bayonet', label: 'Bayonet', tool: 'by hand', ready: 1, x: 0.82, y: 0.24, part: { name: 'bayonet', image: '', block: null, preview: 'Without it: handling 87% to 100%, weight 3.52 kg to 3.07 kg' } },
    { id: 'under', label: 'Underbarrel', tool: 'firearm bench', ready: 1, x: 0.72, y: 0.44 },
  ],
  iron_sights: 1,
  carried: [
    { ref: '[0x20000b1]', name: 'red dot sight', image: '', socket: 'optic', block: 'fit a rail adapter first', preview: null },
    { ref: '[0x20000b2]', name: 'foregrip', image: '', socket: 'under', block: null, preview: 'Fits the underbarrel: handling 87% to 92%, weight 3.52 kg to 3.67 kg' },
    { ref: '[0x20000b3]', name: 'rifle suppressor', image: '', socket: 'muzzle', block: null, preview: 'Fits the muzzle: handling 87% to 81%, weight 3.52 kg to 3.92 kg' },
    { ref: '[0x20000b4]', name: 'long scope', image: '', socket: 'optic', block: 'needs a screwdriver', preview: null },
    { ref: '[0x20000b5]', name: 'dovetail rail adapter', image: '', socket: 'rail', block: 'needs a screwdriver', preview: null },
  ],
  internals: {
    slots: [
      { id: 'action', label: 'Action', tool: 'firearm bench', required: 1, ready: 1, x: 0.46, y: 0.5, part: { name: 'Harrow bolt carrier group', condition: 100, block: null } },
      { id: 'barrel', label: 'Barrel', tool: 'firearm bench', required: 1, ready: 1, x: 0.74, y: 0.26, part: { name: 'Harrow barrel (7.62x39mm)', condition: 82, block: null } },
      { id: 'feed', label: 'Feed', tool: 'by hand', required: 1, ready: 1, x: 0.42, y: 0.68, part: { name: 'Harrow magazine well (7.62x39mm)', condition: 100, block: null } },
      { id: 'furniture', label: 'Furniture', tool: 'by hand', required: 0, ready: 1, x: 0.16, y: 0.84 },
    ],
    magazines: ['Harrow magazine (7.62x39mm)', 'Harrow drum (7.62x39mm)'],
    carried: [
      { ref: '[0x20000a1]', name: 'Harrow magazine well (5.45x39mm)', image: '', slot: 'feed', condition: 100, block: 'the feed slot is already filled',
        preview: 'With it fitted: handling stays 100%, would not fire - its barrel and magazine well are for different cartridges', salvage_block: null, pending: null },
      { ref: '[0x20000a2]', name: 'Harrow folding stock', image: '', slot: 'furniture', condition: 64, block: null,
        preview: 'With it fitted: handling 87% to 94%, fires 7.62x39mm', salvage_block: 'take it out of your bag to salvage it', pending: null },
    ],
  },
};
add('weapon-inspect', 'weapon_inspect.tmpl', inspect, 'Inspect: Harrow carbine');
add('weapon-inspect-internals', 'weapon_inspect.tmpl', { ...inspect, view: 'internals', internals: { ...inspect.internals, carried: inspect.internals!.carried!.map((part, i) => i ? part
  : { ...part, pending: 'Salvaging destroys Harrow magazine well (5.45x39mm) (100%) and returns 2 steel, 1 iron.' }) } }, 'Inspect: Harrow carbine');
add('weapon-inspect-busy', 'weapon_inspect.tmpl', { ...inspect, busy: 1 }, 'Inspect: Harrow carbine');
// Away from a bench with no screwdriver: only the by-hand slots are ready, and a bayonet and a suppressor each go to their own slot.
const benchBlock = 'needs a firearm bench next to you and the weapon unloaded in hand';
add('weapon-inspect-field', 'weapon_inspect.tmpl', { ...inspect, bench: null, handling: 100, weight: 3.07,
  status: [{ label: 'Fires', value: 'Yes', tone: 'good' }, { label: 'Cartridge', value: '7.62x39mm' }, { label: 'Handling', value: '100%' }, { label: 'Weight', value: '3.07 kg' }],
  needs: [{ label: 'Ammunition', value: 'Unloaded', tone: 'good' }, { label: 'Screwdriver', value: 'Not carried', tone: 'muted' }, { label: 'Firearm bench', value: 'Not next to you', tone: 'muted' }],
  sockets: inspect.sockets!.map(({ part, ...socket }) => ({ ...socket, ready: socket.tool === 'by hand' ? 1 : 0 })),
  carried: [
    { ref: '[0x20000b6]', name: 'bayonet', image: '', socket: 'bayonet', block: null, preview: 'Fits the bayonet: handling 100% to 87%, weight 3.07 kg to 3.52 kg' },
    { ref: '[0x20000b3]', name: 'rifle suppressor', image: '', socket: 'muzzle', block: null, preview: 'Fits the muzzle: handling 100% to 94%, weight 3.07 kg to 3.47 kg' },
    { ref: '[0x20000b2]', name: 'foregrip', image: '', socket: 'under', block: 'needs a firearm bench', preview: null },
  ],
  internals: { ...inspect.internals, slots: inspect.internals!.slots!.map(slot => ({ ...slot, ready: slot.tool === 'by hand' ? 1 : 0,
    part: slot.part && slot.tool !== 'by hand' ? { ...slot.part, block: benchBlock } : slot.part })),
    carried: inspect.internals!.carried!.map(part => ({ ...part, salvage_block: 'salvage at a firearm bench' })) },
}, 'Inspect: Harrow carbine');
// Someone else holds it: the server sends no needs, no carried parts, and fitted parts without block or preview.
add('weapon-inspect-readonly', 'weapon_inspect.tmpl', { ...inspect, readonly: 1, where: 'Held by Ada. You can look but not change it.', bench: null, needs: undefined,
  sockets: inspect.sockets!.map(socket => ({ ...socket, ready: 0, part: socket.part ? { name: socket.part.name, image: socket.part.image } : undefined })),
  carried: [],
  internals: { ...inspect.internals, carried: [], slots: inspect.internals!.slots!.map(slot => ({ ...slot, ready: 0,
    part: slot.part ? { name: slot.part.name, condition: slot.part.condition } : undefined })) },
}, 'Inspect: Harrow carbine');
// MTGPocket Arena tabletop fixtures, in the shape the game server sends.
const mtgCard = (id: number, name: string, manaCost: string | null, typeLine: string, text = '', power: number | null = null, toughness: number | null = null) =>
  ({ id, name, manaCost, typeLine, text, types: [typeLine.replace(/^Basic /, '').split(' ')[0]], power, toughness, scryfallId: null });
const mtgSample: MtgArenaData = {
  tableName: 'Tavern MTGPocket Table',
  assetBaseUrl: '',
  view: {
    matchId: 'demo1', seq: 18, stage: 'playing', winner: null, turn: 4, activeSeat: 0, step: 'main1', prioritySeat: 0, viewerSeat: 0, waitingOn: [0],
    players: [
      { seat: 0, id: 'ada', name: 'Ada', back: '774519d7-8b63-46cd-98fc-7944b50d762c', life: 19, energy: 2, autoPass: 1, manaPool: { R: 1, G: 2 }, counts: { library: 47, hand: 3, graveyard: 1, exile: 0 },
        hand: [
          mtgCard(21, 'Mountain', null, 'Basic Land - Mountain'),
          mtgCard(22, 'Lightning Bolt', '{R}', 'Instant', 'Lightning Bolt deals 3 damage to any target.'),
          mtgCard(23, 'Craw Wurm', '{4}{G}{G}', 'Creature - Wurm', '', 6, 4),
        ],
        graveyard: [mtgCard(10, 'Llanowar Elves', '{G}', 'Creature - Elf Druid', '{T}: Add {G}.', 1, 1)] },
      { seat: 1, id: 'bram', name: 'Bram', back: '049a6229-ace9-4363-816a-60cb8773e95d', life: 14, poison: 1, autoPass: 1, counts: { library: 48, hand: 3, graveyard: 0, exile: 1 }, graveyard: [] },
    ],
    battlefield: [
      { ...mtgCard(17, 'Grizzly Bears', '{1}{G}', 'Creature - Bear', '', 3, 3), controller: 0, counters: { '+1/+1': 1 } },
      { ...mtgCard(18, 'Forest', null, 'Basic Land - Forest'), controller: 0, tapped: 1 },
      { ...mtgCard(19, 'Prodigal Pyromancer', '{2}{R}', 'Creature - Human Wizard', '{T}: Prodigal Pyromancer deals 1 damage to any target.', 1, 1), controller: 0 },
      { ...mtgCard(31, 'Air Elemental', '{3}{U}{U}', 'Creature - Elemental', 'Flying', 4, 4), controller: 1, sick: 1 },
      { ...mtgCard(32, 'Island', null, 'Basic Land - Island'), controller: 1 },
    ],
    stack: [{ stackId: 5, objectId: 90, label: 'Opt', text: 'Scry 1. Draw a card.' }],
    combat: { attackers: [], blockers: [] },
    legalActions: {
      canPass: 1,
      plays: [{ id: 21, how: '', label: 'Mountain' }, { id: 22, how: '', label: 'Lightning Bolt', castCost: '{R}' }, { id: 22, how: 'kicked', label: 'Lightning Bolt, kicked', castCost: '{4}{R}' }],
      abilities: [{ objectId: 19, index: 0, label: '{T}: 1 damage to any target' }, { objectId: 10, index: 1, label: 'Return Llanowar Elves to your hand' }],
    },
    prompt: { id: 'priority.0.0.0', kind: 'priority', decision: 'priority', text: 'You have priority (Main phase 1).' },
    recentLog: ['Turn 4: Ada.', 'Bram casts Opt.'],
  },
};
// What the game server answers between games, for a player with a starter deck and two battles won.
const mtgHome = (change: Partial<HomeView> = {}): MtgArenaData => ({ tableName: 'MTGPocket Arena', assetBaseUrl: '', tables: [{ matchId: 'open1', stage: 'waiting', joinable: 1, players: [{ name: 'Bram' }] }], pocket: { nr: 1, home: { ...mtgPocket.home, deckHelp: true, ...change } } });
add('mtg-arena-home', 'mtg_arena.tmpl', mtgHome(), 'MTGPocket Arena - Home');
add('mtg-arena-new-player', 'mtg_arena.tmpl', mtgHome({ starter: null, starters: mtgPocket.starters, decks: [], points: 0, wins: 0 }), 'MTGPocket Arena - New player');
add('mtg-arena-won', 'mtg_arena.tmpl', { ...mtgSample, view: { ...mtgSample.view, stage: 'over', winner: 0, practice: 1, prompt: null, battle: { id: 'graves', name: 'The Restless Graves' },
  result: { points: 100, packs: 1, first: 1, done: [{ label: 'Win a game', points: 40 }], unlocked: [{ kind: 'lands', id: 'owls', name: 'Where the Owls Fly' }] } } }, 'MTGPocket Arena - Battle won');
const mtgAsked = (prompt: NonNullable<NonNullable<MtgArenaData['view']>['prompt']>, change: MtgArenaData['view'] = {}): MtgArenaData => ({ ...mtgSample, view: { ...mtgSample.view, ...change, prompt } });
add('mtg-arena', 'mtg_arena.tmpl', mtgSample, 'MTGPocket Arena');
// One card for each thing a card on the table can show about itself.
add('mtg-arena-marks', 'mtg_arena.tmpl', { ...mtgSample, view: { ...mtgSample.view, stack: [], battlefield: [
  { ...mtgCard(17, 'Grizzly Bears', '{1}{G}', 'Creature - Bear', '', 3, 3), controller: 0, counters: { '+1/+1': 1 }, printedPower: 2, printedToughness: 2 },
  { ...mtgCard(18, 'Forest', null, 'Basic Land - Forest'), controller: 0, tapped: 1 },
  { ...mtgCard(19, 'Prodigal Pyromancer', '{2}{R}', 'Creature - Human Wizard', '{T}: Prodigal Pyromancer deals 1 damage to any target.', 1, 1), controller: 0, tapped: 1, printedPower: 1, printedToughness: 1 },
  { ...mtgCard(41, 'Goblin', null, 'Token Creature - Goblin', '', 1, 1), controller: 0, token: 1, sick: 1, printedPower: 1, printedToughness: 1 },
  { ...mtgCard(31, 'Air Elemental', '{3}{U}{U}', 'Creature - Elemental', 'Flying', 4, 4), controller: 1, tapped: 1, keywords: ['Flying'], counters: { stun: 2 }, damage: 1, printedPower: 4, printedToughness: 4 },
  { ...mtgCard(33, 'Hill Giant', '{3}{R}', 'Creature - Giant', '', 2, 2), controller: 1, tapped: 1, frozen: 1, counters: { '-1/-1': 1 }, printedPower: 3, printedToughness: 3 },
  { ...mtgCard(34, 'Wall of Runes', '{U}', 'Creature - Wall', '', 0, 4), controller: 1, counters: { shield: 1, charge: 2 }, shields: 1, suspected: 1, goadedBy: 0, printedPower: 0, printedToughness: 4 },
  { ...mtgCard(32, 'Island', null, 'Basic Land - Island'), controller: 1 },
] } }, 'MTGPocket Arena - Marks');
add('mtg-arena-choice', 'mtg_arena.tmpl', mtgAsked({
  id: 'mulligan.0.0.0', kind: 'mulligan', decision: 'mulligan', text: 'Keep this hand, or shuffle it away and draw a new seven?',
  buttons: [{ value: '#keep', label: 'Keep this hand' }, { value: '#mulligan', label: 'Draw a new hand' }],
}, { stage: 'mulligan' }), 'MTGPocket Arena - Mulligan');
add('mtg-arena-targets', 'mtg_arena.tmpl', mtgAsked({
  id: 'priority.0.0.ab', kind: 'choose', decision: 'priority', text: 'Choose a target for Lightning Bolt.', min: 1, max: 1, cancel: 1,
  options: [{ value: 'o:31', label: 'Air Elemental', objectId: 31 }, { value: 'p:0', label: 'Ada', seat: 0 }, { value: 'p:1', label: 'Bram', seat: 1 }],
}), 'MTGPocket Arena - Targets');
add('mtg-arena-block', 'mtg_arena.tmpl', mtgAsked({
  id: 'block.0.0.0', kind: 'block', decision: 'block', text: 'Choose who blocks which attacker.', min: 0, max: 2,
  options: [{ value: '17', label: 'Grizzly Bears', objectId: 17, detail: '3/3', canBlock: [31, 33], most: 1 }, { value: '19', label: 'Prodigal Pyromancer', objectId: 19, detail: '1/1', canBlock: [33], most: 1 }],
}, {
  activeSeat: 1, step: 'blockers', stack: [], combat: { attackers: [{ id: 31, target: 'p:0' }, { id: 33, target: 'p:0' }], blockers: [] },
  battlefield: [...(mtgSample.view?.battlefield ?? []), { ...mtgCard(33, 'Merfolk Looter', '{1}{U}', 'Creature - Merfolk Rogue', '', 1, 1), controller: 1, tapped: 1 }],
}), 'MTGPocket Arena - Blocking');
add('mtg-arena-combat-damage', 'mtg_arena.tmpl', mtgAsked({
  id: 'combat_damage.0.4.0', kind: 'damage', decision: 'combat_damage', text: 'Divide the 4 combat damage of Charging Rhino.', total: 4,
  options: [{ value: 'o:31', label: 'Air Elemental', detail: '2 is enough to destroy it', lethal: 2 }, { value: 'p:1', label: 'Bram', seat: 1 }],
}, { step: 'damage', stack: [] }), 'MTGPocket Arena - Combat Damage');
add('mtg-arena-commander-4p', 'mtg_arena.tmpl', mtgAsked({ id: 'none.0.0.0', kind: 'wait', text: '' }, {
  activeSeat: 2, waitingOn: [2],
  players: [
    ...(mtgSample.view?.players ?? []),
    { seat: 2, id: 'cleo', name: 'Cleo', life: 34, counts: { library: 80, hand: 5, graveyard: 0, exile: 0 } },
    { seat: 3, id: 'dov', name: 'Dov', life: 0, lost: 1, counts: { library: 79, hand: 0, graveyard: 0, exile: 0 } },
  ],
}), 'MTGPocket Arena - Commander 4P');
add('mtg-arena-tables', 'mtg_arena.tmpl', {
  tableName: 'MTGPocket Arena', view: null,
  tables: [
    { matchId: 'open1', stage: 'waiting', players: [{ name: 'Bram' }], yourSeat: null, joinable: 1 },
    { matchId: 'mine1', stage: 'playing', players: [{ name: 'Ada' }, { name: 'Practice Bot' }], yourSeat: 0 },
    { matchId: 'busy1', stage: 'playing', players: [{ name: 'Cleo' }, { name: 'Dov' }], yourSeat: null },
  ],
}, 'MTGPocket Arena - Tables');
add('mtg-arena-offline', 'mtg_arena.tmpl', {
  tableName: 'MTGPocket Arena', offline: 1, isGuest: 1, statusMessage: 'The card game is not available on this server right now.',
}, 'MTGPocket Arena - Offline');

// Unified DesignPlanner: one fixture per reusable viewport plugin.
add('design-planner-grid', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'SHIP', title: 'Ship draught', viewport: 'grid', code_prefix: 'C13SHIP/1', code_max: 8000, width: 10, height: 10,
    decks: [{ id: -1, label: 'Hold' }, { id: 0, label: 'Main deck' }, { id: 1, label: 'Deck above' }],
    categories: [{ id: 'Floors', label: 'Floors' }, { id: 'Drive', label: 'Drive' }, { id: 'Cabin', label: 'Cabin' }],
    marks: [{ id: 'blocks', name: 'blocks the way', order: 10 }],
    skins: [{ id: 'oak', name: 'Oak timber', color: '#8a623c' }, { id: 'steel', name: 'Riveted steel', color: '#6b757d' }],
    parts: [
      { key: 'w', name: 'plank floor', category: 'Floors', color: '#8a6b43', cost: { wood: 2 } },
      { key: 'T', name: 'tiller', category: 'Drive', color: '#c9983f', cost: { wood: 10 }, marks: ['blocks'] },
      { key: 'M', name: 'ship mast', category: 'Drive', color: '#a87d43', cost: { wood: 15 }, marks: ['blocks'] },
      { key: 'W', name: 'plank wall', category: 'Cabin', layer: 'edges', color: '#6e5032', cost: { wood: 2, planks: 4 }, marks: ['blocks'] },
    ],
    help: {
      w: { what: 'A plank floor.', use: 'Forms the hull.', how: 'Paint on the main deck.' },
      T: { what: 'A tiller on its post.', use: 'Steers the ship.', how: 'Place one at the stern.' },
    },
    presets: [{ id: 'sloop', name: 'Coastal sloop', code: 'C13SHIP/1/sloop/1,1,w,-,1,0' }],
    domain_actions: [{ id: 'mfd_preview', label: 'MFD Preview' }],
  },
  state: {
    name: 'Dawnward sloop', code: 'C13SHIP/1/Dawnward_sloop/2,2,w,T,1,0', active_deck: 0, skin: 'oak',
    grid: { width: 10, height: 10, decks: { '-1': {}, '0': { '2,2': { base: 'w', piece: 'T', dir: 1 }, '2,3': { base: 'w', piece: 'M' } }, '1': {} } },
  },
  figures: [{ label: 'Hull tiles', value: 2, unit: 'tiles' }, { label: 'Size class', value: 'Boat', tone: 'info' }],
  checks: [{ level: 'note', text: 'Ready for the slipway.', cells: ['2,2'], deck: 0, part: 'T' }],
}, 'Ship draught');
add('design-planner-consist', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'TRAIN', title: 'Train sheet', viewport: 'consist', code_prefix: 'C13TRAIN/1', code_max: 3600,
    consist: { max_cars: 16, max_tiles: 120, custom_lengths: [4, 8], stock_cars: [{ key: 'loco_steam', name: 'Steam locomotive', length: 6 }, { key: 'coach', name: 'Coach', length: 4 }] },
    parts: [{ key: 'w', name: 'plank deck', category: 'Floors', color: '#8a6b43' }, { key: 'S', name: 'seat', category: 'Fittings', layer: 'slots', color: '#4d6b8a' }],
  },
  state: {
    name: 'Valley local', code: 'C13TRAIN/1/Valley_local/loco_steam;coach',
    consist: { cars: [{ id: 'c1', kind: 'loco_steam', name: 'Steam locomotive', length: 6 }, { id: 'c2', kind: 'custom', name: 'Workshop van', custom: 1, length: 4, grid: { width: 3, height: 4, cells: {} } }], selected_car: 1 },
  },
  figures: [{ label: 'Cars', value: 2 }, { label: 'Length', value: 10, unit: 'tiles' }],
  checks: [],
}, 'Train sheet');
add('design-planner-stack', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'ROCKET', title: 'Rocket sheet', viewport: 'stack', code_prefix: 'C13ROCKET/1', code_max: 120,
    stack: { max_pieces: 20, max_sections: 16, storey_sections: 4, frames: [{ key: 'a', name: 'aluminium' }, { key: 't', name: 'titanium' }], booster_options: [0, 2, 4, 6] },
    parts: [
      { key: 'E', name: 'sea-level engine', category: 'Engines', height: 1 },
      { key: 'N', name: 'nuclear thermal engine', category: 'Engines', height: 1 },
      { key: 'T', name: 'propellant tank', category: 'Tanks', height: 1 },
      { key: 'D', name: 'decoupler', category: 'Stages', height: 1 },
      { key: 'C', name: 'crew capsule', category: 'Payload', height: 1 },
      { key: 'R', name: 'parachutes', category: 'Fittings', height: 0 },
    ],
  },
  state: {
    name: 'Dawnstar I', code: 'C13ROCKET/1/Dawnstar_I/a/2/ETTDNTC',
    stack: { frame: 'a', boosters: 2, pieces: ['E', 'T', 'T', 'D', 'N', 'T', 'C', 'R'], stages: [{ label: 'Stage 1', dv: 4.5, twr: 1.45 }, { label: 'Stage 2', dv: 5.2, twr: 0.65 }], legs: [{ id: 'liftoff', name: 'Liftoff', ok: 1, dv_need: 0, dv_have: 9.7, twr: 1.45 }, { id: 'orbit', name: 'Reach orbit', ok: 1, dv_need: 7.0, dv_have: 9.7 }] },
  },
  figures: [{ label: 'Total delta-v', value: '9.7', unit: 'km/s', tone: 'good' }],
  checks: [],
}, 'Rocket sheet');
add('design-planner-graph', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'MECH', title: 'Contraption plan', viewport: 'graph', code_prefix: 'C13MECH/1', code_max: 1024,
    graph: { mode: 'contraption', max_nodes: 24, max_edges: 32, can_forecast: 1 },
    parts: [{ key: 'L', name: 'Lever', role: 'trigger' }, { key: 'W', name: 'Gate winch', role: 'actuator' }],
  },
  state: {
    name: 'Gatehouse rig', code: 'C13MECH/1/Gatehouse_rig/1,1,L;4,1,W/1,1,4,1',
    graph: { nodes: [{ id: '1,1', key: 'L', label: 'Lever', role: 'trigger', x: 40, y: 80 }, { id: '4,1', key: 'W', label: 'Gate winch', role: 'actuator', x: 240, y: 80 }], edges: [{ id: 'e1', from: '1,1', to: '4,1', bus: 'signal' }], active_bus: 'signal' },
  },
  figures: [{ label: 'Nodes', value: 2 }, { label: 'Cords', value: 1 }],
  checks: [],
}, 'Contraption plan');
add('design-planner-route', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'WATER', title: 'Waterworks plan', viewport: 'route', code_prefix: 'C13WATER/1', code_max: 600,
    route: { kind: 'water', side: 5, max_steps: 24, modes: [{ id: 'A', label: 'Aqueduct' }, { id: 'S', label: 'Sewer' }] },
    parts: [{ key: 'I', name: 'aqueduct intake', role: 'start' }, { key: 'C', name: 'aqueduct channel', role: 'run' }, { key: 'U', name: 'public fountain', role: 'end' }],
    domain_actions: [{ id: 'survey_site', label: 'Survey Site' }, { id: 'peg_out', label: 'Peg Out' }],
  },
  state: {
    name: 'Mill aqueduct', code: 'C13WATER/1/Mill_aqueduct/A/1,1,I;2,1,C;3,1,U',
    route: { mode: 'A', steps: [{ x: 1, y: 1, part: 'I' }, { x: 2, y: 1, part: 'C' }, { x: 3, y: 1, part: 'U' }], survey: { site_label: 'Mill bank', tiles: { '1,1': { terrain: 'shallow', elevation: 2, los: 1 }, '2,1': { terrain: 'land', elevation: 1, los: 1 }, '3,1': { terrain: 'land', elevation: 1, los: 1 } } } },
  },
  figures: [{ label: 'Stone', value: 12 }],
  checks: [],
}, 'Waterworks plan');
add('design-planner-slots', 'design_planner.tmpl', {
  revision: 1,
  catalog: {
    kind: 'GUN', title: 'Gun blueprint', viewport: 'slots', code_prefix: 'C13GUN/1', code_max: 240,
    slots: { root_label: 'Custom rifle' },
    parts: [
      { key: 'Rifle Wooden Stock', name: 'Rifle Wooden Stock', slot: 'stock', capabilities: ['shoulder_stock'] },
      { key: 'Bolt-Action', name: 'Bolt-Action', slot: 'receiver', capabilities: ['manual_action'] },
      { key: 'Long Rifle Barrel', name: 'Long Rifle Barrel', slot: 'barrel', capabilities: ['long_range'] },
    ],
  },
  state: {
    name: 'Harrow rifle', code: 'C13GUN/1/Harrow_rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Long_Rifle_Barrel/a762x39/-',
    slots: {
      root_name: 'Harrow rifle',
      nodes: [
        { id: 'stock', label: 'Stock', slot_type: 'stock', required: 1, installed: { key: 'Rifle Wooden Stock', name: 'Rifle Wooden Stock', condition: 100, capabilities: ['shoulder_stock'] } },
        { id: 'receiver', label: 'Receiver', slot_type: 'receiver', required: 1, installed: { key: 'Bolt-Action', name: 'Bolt-Action', condition: 100, capabilities: ['manual_action'] }, children: [{ id: 'barrel', label: 'Barrel', slot_type: 'barrel', required: 1, installed: { key: 'Long Rifle Barrel', name: 'Long Rifle Barrel', condition: 100, capabilities: ['long_range'] } }] },
      ],
    },
  },
  figures: [{ label: 'Steel', value: 15 }, { label: 'Wood', value: 10 }],
  checks: [],
}, 'Gun blueprint');
add('gunsmith-bench', 'gunsmith_bench.tmpl', {
  name: 'Gunsmithing Bench',
  steel: 12,
  wood: 6,
  springs: 2,
  archetypes: [{ id: 'bolt_rifle', name: 'Bolt-Action Rifle' }],
  patterns: [{ id: 'kar98k', name: 'Kar98k', allowed: 1 }],
  blueprints: [{ ref: 'bp1', name: 'Field Carbine Blueprint' }],
  bench_items: [{ ref: 'g1', name: 'Worn Rifle' }],
}, 'Gunsmithing Bench');
add('tool-workbench', 'tool_workbench.tmpl', {
  name: 'Toolmaker Bench',
  domain: 'toolmaker',
  selected: 'pickaxe',
  tray: [{ ref: 't1', name: 'Iron pickaxe head' }],
  recipes: [{ id: 'pickaxe', name: 'Pickaxe', requirements: '1 head, 1 handle' }],
}, 'Toolmaker Bench');
add('god-console', 'god_console.tmpl', {
  god_name: 'Fictional Patron',
  mode: 'hybrid',
  reserve: 120,
  reserve_cap: 800,
  might: 1,
  tab: 'today',
  rows: [],
  actions: [],
  notes: [],
}, 'Divine Console');
const outbreakRules = {
  title: 'The usual', notes: ['Slow and fast dead, scarce goods, and mains that fail within weeks.', 'Survivors can hurt each other here.', 'The world goes on while you are away. Your character leaves a minute after you log out and comes back where you left them.'],
  rows: [
    { label: 'Speed of the dead', value: 'mixed' },
    { label: 'Strength of the dead', value: 'normal' },
    { label: 'Toughness of the dead', value: 'normal' },
    { label: 'How long the dead remember', value: 'normal' },
    { label: 'Sight of the dead', value: 'normal' },
    { label: 'Hearing of the dead', value: 'normal' },
    { label: 'What infects', value: 'bites and wounds' },
    { label: 'Game days an infection takes to kill (0 for never)', value: '3' },
    { label: 'How many dead (1 is the usual)', value: '1' },
    { label: 'How many times as many dead after 28 game days', value: '1.5' },
    { label: 'Share of the killed who are replaced each game day where nobody goes (0 for never)', value: '0.1' },
    { label: 'When power and water stop', value: 'usual' },
    { label: 'Aircraft and far noises stir up the dead', value: 'yes' },
    { label: 'How much is left to find (1 is the usual)', value: '1' },
    { label: 'People need sleep', value: 'yes' },
    { label: 'Survivors can hurt each other', value: 'yes' },
    { label: 'Safehouses can be fought over', value: 'no' },
    { label: 'Music follows the danger', value: 'yes' },
  ],
};
add('survivor-choice', 'survivor_choice.tmpl', {
  occupation: 'Carpenter', points: -6, problem: 'You are 6 points short. Take a bad trait, or leave out a good one.', rules: outbreakRules,
  works: [
    { id: 'Out of work', name: 'Out of work', points: 8, text: 'No trade, and the most points to spend on traits.' },
    { id: 'Police officer', name: 'Police officer', points: -4, text: 'Used to handguns and to trouble. Pistols +3, hand weapons +1, fitness +1.' },
    { id: 'Firefighter', name: 'Firefighter', points: -2, text: 'Strong, fit and good with an axe. Strength +1, fitness +2, hand weapons +1.' },
    { id: 'Soldier on leave', name: 'Soldier on leave', points: -8, text: 'Good with rifles, and does not panic. Rifles +3, automatic guns +2, fitness +1. Comes with steady nerves.' },
    { id: 'Security guard', name: 'Security guard', points: -2, text: 'Long nights have taught them to go with little sleep. Fitness +1, hand weapons +1. Comes with light sleeper.' },
    { id: 'Doctor', name: 'Doctor', points: 0, text: 'Knows wounds, stitches and medicines. First aid +5.' },
    { id: 'Nurse', name: 'Nurse', points: 2, text: 'First aid, and quiet on their feet. First aid +3, quiet movement +1.' },
    { id: 'Carpenter', name: 'Carpenter', points: -2, text: 'Boards up a house faster, and the boards hold longer. Carpentry +4, making things +1, weapon care +1.' },
    { id: 'Builder', name: 'Builder', points: -2, text: 'Strong, and handy with wood, stone and heavy tools. Carpentry +1, making things +1, strength +1, hand weapons +1.' },
    { id: 'Handyman', name: 'Handyman', points: -4, text: 'A little of every trade, and looks after tools. Carpentry +1, mechanics +1, electrical work +1, making things +1, weapon care +2.' },
    { id: 'Electrician', name: 'Electrician', points: -2, text: 'Gets more parts out of appliances, and knows generators. Electrical work +5.' },
    { id: 'Engineer', name: 'Engineer', points: -4, text: 'Good at making things, from traps to machines. Making things +3, electrical work +1, mechanics +1.' },
    { id: 'Mechanic', name: 'Mechanic', points: -2, text: 'Gets more metal out of a wreck, and keeps cars running. Mechanics +5, making things +1.' },
    { id: 'Metalworker', name: 'Metalworker', points: -6, text: 'Cuts and welds, and knows how plate armour is made. Mechanics +2, making things +2, strength +1.' },
    { id: 'Gunsmith', name: 'Gunsmith', points: -6, text: 'Keeps guns in order, and makes them. Making things +3, weapon care +2, pistols +1.' },
    { id: 'Tailor', name: 'Tailor', points: 0, text: 'Mends clothes so that they stop teeth, and makes new ones. Tailoring +5.' },
    { id: 'Farmer', name: 'Farmer', points: 0, text: 'Knows crops and hard work. Farming +4, strength +1.' },
    { id: 'Rancher', name: 'Rancher', points: -2, text: 'Lives with animals and a rifle. Farming +1, hunting and tracking +1, rifles +1, strength +1.' },
    { id: 'Fishing guide', name: 'Fishing guide', points: 0, text: 'Feeds themselves from any water. Hunting and tracking +3, swimming +2.' },
    { id: 'Lumberjack', name: 'Lumberjack', points: 0, text: 'Strong, and at home with an axe. Hand weapons +2, strength +2, weapon care +1.' },
    { id: 'Park ranger', name: 'Park ranger', points: -4, text: 'Reads tracks, moves quietly and lives outdoors. Hunting and tracking +3, quiet movement +1, hand weapons +1, first aid +1.' },
    { id: 'Cook', name: 'Cook', points: 2, text: 'Good with knives, and sure of what is fit to eat. Making things +1, hand weapons +1. Comes with iron stomach.' },
    { id: 'Burglar', name: 'Burglar', points: -6, text: 'Quiet, quick, and not easily noticed. Quiet movement +3, dexterity +2.' },
    { id: 'Fitness coach', name: 'Fitness coach', points: -6, text: 'Runs far, and tires late. Fitness +4, strength +1, dexterity +1.' },
  ],
  traits: [
    { id: 'Brave', name: 'Brave', points: -4, text: 'Panics a third as much.' },
    { id: 'Thrill seeker', name: 'Thrill seeker', points: -4, text: 'Runs faster while in a panic.' },
    { id: 'Light on their feet', name: 'Light on their feet', points: -4, text: 'The dead hear their steps from half as far.', taken: 1 },
    { id: 'Easily overlooked', name: 'Easily overlooked', points: -4, text: 'The dead notice them from less far.' },
    { id: 'Keen ears', name: 'Keen ears', points: -5, text: 'Hears the dead come, and from where.' },
    { id: 'Athletic', name: 'Athletic', points: -9, text: 'Fitness +4.' },
    { id: 'Fit', name: 'Fit', points: -5, text: 'Fitness +2.' },
    { id: 'Strong', name: 'Strong', points: -9, text: 'Strength +4.' },
    { id: 'Sturdy', name: 'Sturdy', points: -5, text: 'Strength +2.' },
    { id: 'Pack mule', name: 'Pack mule', points: -4, text: 'Carries a third more before it slows them.' },
    { id: 'Fast reader', name: 'Fast reader', points: -2, text: 'Reads skill books a third faster.' },
    { id: 'Crafty', name: 'Crafty', points: -3, text: 'Learns every trade a third faster.' },
    { id: 'Handy', name: 'Handy', points: -6, text: 'Carpentry +1, making things +1, weapon care +1.' },
    { id: 'Weekend mechanic', name: 'Weekend mechanic', points: -3, text: 'Mechanics +2.' },
    { id: 'Tinkers with radios', name: 'Tinkers with radios', points: -3, text: 'Electrical work +2.' },
    { id: 'Sews', name: 'Sews', points: -3, text: 'Tailoring +2.' },
    { id: 'First aid course', name: 'First aid course', points: -2, text: 'First aid +1.' },
    { id: 'Keeps a garden', name: 'Keeps a garden', points: -2, text: 'Farming +1.' },
    { id: 'Hunter', name: 'Hunter', points: -7, text: 'Hunting +1, rifles +1, quiet movement +1, hand weapons +1.' },
    { id: 'Ball player', name: 'Ball player', points: -4, text: 'Hand weapons +1, throwing +1.' },
    { id: 'Brawler', name: 'Brawler', points: -6, text: 'Hand weapons +1, bare hands +2.' },
    { id: 'Gymnast', name: 'Gymnast', points: -5, text: 'Quiet movement +1, dexterity +2.' },
    { id: 'Tough hide', name: 'Tough hide', points: -7, text: 'One in three scratches, cuts and bites does not break the skin.' },
    { id: 'Fast healer', name: 'Fast healer', points: -5, text: 'Wounds close on their own.' },
    { id: 'Iron stomach', name: 'Iron stomach', points: -2, text: 'Rarely sick from bad food.' },
    { id: 'Light sleeper', name: 'Light sleeper', points: -3, text: 'Needs a third less sleep, and wakes at a noise.' },
    { id: 'Cowardly', name: 'Cowardly', points: 3, text: 'Panics twice as much. Goes after putting down 60 of the dead.' },
    { id: 'Clumsy', name: 'Clumsy', points: 3, text: 'The dead hear their steps from half as far again.', refused: 'It does not go with light on their feet.' },
    { id: 'Hard to miss', name: 'Hard to miss', points: 4, text: 'The dead notice them from further away.' },
    { id: 'Fear of blood', name: 'Fear of blood', points: 4, text: 'Panics near bodies and when bleeding.' },
    { id: 'Fear of open places', name: 'Fear of open places', points: 4, text: 'Panics outdoors, away from walls.' },
    { id: 'Fear of small rooms', name: 'Fear of small rooms', points: 4, text: 'Panics indoors.' },
    { id: 'Restless sleeper', name: 'Restless sleeper', points: 5, text: 'Sleep does them half as much good.' },
    { id: 'Sleepyhead', name: 'Sleepyhead', points: 4, text: 'Tires a third faster.' },
    { id: 'Bad dreams', name: 'Bad dreams', points: 2, text: 'Often wakes in a panic.' },
    { id: 'Slow reader', name: 'Slow reader', points: 2, text: 'Reads skill books a third slower.' },
    { id: 'Cannot read', name: 'Cannot read', points: 7, text: 'Skill books are of no use to them.' },
    { id: 'Out of shape', name: 'Out of shape', points: 6, text: 'Fitness -2. Goes with exercise.' },
    { id: 'Weak', name: 'Weak', points: 6, text: 'Strength -2. Goes with hard work.' },
    { id: 'Heavy', name: 'Heavy', points: 4, text: 'A little slower, but lives long on what they ate before.' },
    { id: 'Thin', name: 'Thin', points: 4, text: 'Starts underfed, and hits less hard.' },
    { id: 'Badly packed', name: 'Badly packed', points: 4, text: 'Carries a third less before it slows them.' },
    { id: 'Thin-skinned', name: 'Thin-skinned', points: 7, text: 'Scratches more often go deep.' },
    { id: 'Slow healer', name: 'Slow healer', points: 4, text: 'Is sore for twice as long.' },
    { id: 'Smoker', name: 'Smoker', points: 3, text: 'Without cigarettes, stress builds up. Goes after 20 game days without one.' },
    { id: 'Easily bored', name: 'Easily bored', points: 2, text: 'Gets bored twice as fast.' },
    { id: 'Gentle', name: 'Gentle', points: 3, text: 'Learns to fight and shoot a quarter slower.' },
    { id: 'All thumbs', name: 'All thumbs', points: 4, text: 'Dexterity -2.' },
  ],
}, 'New survivor');
add('survivor-sheet', 'survivor_sheet.tmpl', {
  occupation: 'Carpenter', kills: 17, days: 9, load: 118, rules: outbreakRules,
  traits: [{ name: 'Light on their feet', text: 'The dead hear their steps from half as far.' }, { name: 'Smoker', text: 'Without cigarettes, stress builds up.' }],
  conditions: [{ text: 'Bleeding', bad: 3 }, { text: 'Very tired', bad: 2 }, { text: 'Hungry', bad: 1 }, { text: 'Heavy load', bad: 1 }],
  clothes: [
    { part: 'Head', nails: 0, teeth: 0 },
    { part: 'Chest', nails: 20, teeth: 10 },
    { part: 'Groin', nails: 20, teeth: 10 },
    { part: 'Left arm', nails: 20, teeth: 10 },
    { part: 'Right arm', nails: 20, teeth: 10 },
    { part: 'Left hand', nails: 0, teeth: 0 },
    { part: 'Right hand', nails: 0, teeth: 0 },
    { part: 'Left leg', nails: 15, teeth: 5 },
    { part: 'Right leg', nails: 0, teeth: 0, holes: 'jeans' },
    { part: 'Left foot', nails: 30, teeth: 20 },
    { part: 'Right foot', nails: 30, teeth: 20 },
  ],
  skills: [
    { name: 'Body', skills: [{ name: 'Strength', level: 0 }, { name: 'Fitness', level: 0 }, { name: 'Dexterity', level: 0 }, { name: 'Swimming', level: 0 }, { name: 'Quiet movement', level: 2 }] },
    { name: 'Fighting', skills: [{ name: 'Hand weapons', level: 0 }, { name: 'Bare hands', level: 0 }, { name: 'Throwing', level: 0 }, { name: 'Weapon care', level: 1 }] },
    { name: 'Shooting', skills: [{ name: 'Pistols', level: 0 }, { name: 'Rifles', level: 0 }, { name: 'Automatic guns', level: 0 }, { name: 'Bows', level: 0 }] },
    { name: 'Trades', skills: [{ name: 'Making things', level: 1 }, { name: 'Carpentry', level: 5, pace: 'learns fast' }, { name: 'Mechanics', level: 0 }, { name: 'Electrical work', level: 0 }, { name: 'Tailoring', level: 0 }] },
    { name: 'Survival', skills: [{ name: 'First aid', level: 0 }, { name: 'Farming', level: 0 }, { name: 'Hunting and tracking', level: 0 }] },
  ],
}, 'Nora Harrow');
add('eft-safehouse', 'eft_safehouse_terminal.tmpl', {
  state: 'home',
  house_level: 1,
  stash_count: 2,
  stash_cap: 16,
  raid_level: 1,
  total_xp: 0,
  scav_standing: 0,
  fuel: 10,
  fuel_max: 30,
  scav_ready: true,
  scav_wait: 0,
  map_title: 'Factory Extraction',
  rooms: [{ id: 'racks', name: 'Storage racks', level: 1, max: 3, cost: 5 }],
  jobs: [],
  mail_count: 0,
  mail_entries: [],
  range_targets: [{ name: 'Range target', meters: 10, hits: 1, total_damage: 30, last_damage: 30 }],
}, 'Private Safe House', [820, 660]);
add('eft-post-raid', 'eft_post_raid.tmpl', {
  outcome: 'Survived',
  alive: true,
  was_scav: false,
  map_title: 'Factory Extraction',
  raid_level: 2,
  total_xp: 120,
  xp_lines: [{ label: 'Extracted alive', xp: 100 }],
  skills_learned: [],
  scav_standing: 0,
  health: 90,
  max_health: 100,
  heal_cost_rub: 0,
  scav_loot: [],
}, 'Post-Raid Report', [640, 520]);
add('dagger-shuttle', 'dagger_shuttle_terminal.tmpl', {
  active_tab: 'helm',
  shuttle_name: 'West Dagger Shuttle',
  captain: 'Pilot Alpha',
  state: 'docked',
  status_text: 'Docked in safehouse berth.',
  fuel: 6,
  fuel_max: 20,
  clearance: 'rear cars',
  remaining_text: '55:00',
  has_jumpkit: true,
  tactical_mode: 'grapple',
  boost_charges: 2,
  market_items: [{ id: 'fuel_cell', name: 'Shuttle Fuel Cell (+2 fuel)', price: 1, desc: 'Refuels the Dagger helm.' }],
  range_targets: [{ name: 'Range target', meters: 20, hits: 2, total_damage: 60, last_damage: 30 }],
}, 'Dagger Shuttle', [780, 600]);
add('titan-bay', 'titan_bay_customizer.tmpl', {
  chassis: 'atlas',
  warpfall: false,
  titan_meter: 100,
  pilot_primary: 'r201',
  pilot_antititan: 'charge_rifle',
  pilot_ordnance: 'arc_grenade',
  pilot_tactical: 'grapple',
  has_active_titan: false,
  chassis_options: [{ id: 'atlas', name: 'Atlas (Medium)', hull: 500, shield: 200, dashes: 2, core: 'Salvo Core' }],
  tactical_options: ['grapple', 'stim', 'cloak'],
  primary_options: ['r201'],
  antititan_options: ['charge_rifle'],
  ordnance_options: ['arc_grenade'],
}, 'Titan Bay Customizer', [720, 560]);
add('frontier-squad-hud', 'frontier_squad_hud.tmpl', {
  current_order: 'form_up',
  titan_meter: 50,
  members: [{ callsign: 'Vanguard', role: 'leader', rank: 'Lead', hp: 100, max_hp: 100, cover: 'Full', overwatch: false, suppressed: false, downed: false, order: 'form_up' }],
  mission: { contract_id: 'sabotage', title: 'Sabotage Power Conduits', description: 'Destroy 2 IMC power conduits.', primary_done: 0, primary_target: 2, primary_complete: false, evac_unlocked: false, secondary: [] },
}, 'Frontier Squad Command', [520, 480]);
