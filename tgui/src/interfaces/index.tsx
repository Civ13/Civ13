import type { ComponentType } from 'react';
import type { ScreenProps } from '../types';
import { Appearance, Chemistry, Vending, Warehouse } from './Standard';
import { Faction } from './Faction';
import { Research } from './Research';
import { ResearchBook } from './ResearchBook';
import { KnownLanguages } from './KnownLanguages';
import { ShipStocks } from './ShipStocks';
import { FarmersAlmanac } from './FarmersAlmanac';
import { ReligionList } from './ReligionList';
import { CrewLog } from './CrewLog';
import { FactionList } from './FactionList';
import { CraftingAtlas } from './CraftingAtlas';
import { CharacterFlavor } from './CharacterFlavor';
import { CharacterNotes } from './CharacterNotes';
import { PhotoViewer } from './PhotoViewer';
import { BookReader } from './BookReader';
import { PaperEditor } from './PaperEditor';
import { Picker } from './Picker';
import { Prompt } from './Prompt';
import { RecruitmentStation } from './RecruitmentStation';
import { CraftingWindow } from './CraftingWindow';
import { Panel } from './Panel';
import { CharacterSetup } from './CharacterSetup';
import { StorageWindow } from './StorageWindow';
import { SpawnMenu } from './SpawnMenu';
import { WiremodCircuit } from './WiremodCircuit';
import { Haircut } from './Haircut';
import { Fishing } from './Fishing';
import { Computer } from './Computer';
import { PeopleRemembered } from './PeopleRemembered';
import { BodyStatus } from './BodyStatus';
import { WeaponInspect } from './WeaponInspect';
import { MtgArena } from './MtgArena';
import { SurvivorChoice, SurvivorSheet } from './Survivor';
import { DesignPlanner } from './DesignPlanner';
import { ToolWorkbench } from './ToolWorkbench';
import { GunsmithBench } from './GunsmithBench';
import { GodConsole } from './GodConsole';
import { SpellworkComposer } from './SpellworkComposer';
import { EftSafehouseTerminal } from './EftSafehouseTerminal';
import { EftPostRaid } from './EftPostRaid';
import { DaggerShuttleTerminal } from './DaggerShuttleTerminal';
import { TitanBayCustomizer } from './TitanBayCustomizer';
import { FrontierSquadHud } from './FrontierSquadHud';
// Windows made only for reading: read-only is their normal state, so the app
// shows no read-only warning above them. Every other window keeps it.
export const readers: ReadonlySet<string> = new Set(['character_notes.tmpl', 'farmers_almanac.tmpl']);
export const interfaces: Record<string, ComponentType<ScreenProps>> = {
  'appearance_changer.tmpl': Appearance,
  'chem_disp.tmpl': Chemistry,
  'fishing.tmpl': Fishing,
  'faction_creation.tmpl': Faction,
  'faction_symbol.tmpl': Faction,
  'research_bench.tmpl': Research,
  'research_book.tmpl': ResearchBook,
  'tech_tree.tmpl': Research,
  'vending_machine.tmpl': Vending,
  'vending_machine2.tmpl': Vending,
  'vending_machine_gulag.tmpl': Vending,
  'vending_machine_taotd.tmpl': Vending,
  'warehouse_book.tmpl': Warehouse,
  'known_languages.tmpl': KnownLanguages,
  'ship_stocks.tmpl': ShipStocks,
  'farmers_almanac.tmpl': FarmersAlmanac,
  'religion_list.tmpl': ReligionList,
  'crew_log.tmpl': CrewLog,
  'faction_list.tmpl': FactionList,
  'crafting_atlas.tmpl': CraftingAtlas,
  'character_flavor.tmpl': CharacterFlavor,
  'character_notes.tmpl': CharacterNotes,
  'photo_viewer.tmpl': PhotoViewer,
  'book_reader.tmpl': BookReader,
  'paper_editor.tmpl': PaperEditor,
  'picker.tmpl': Picker,
  'prompt.tmpl': Prompt,
  'recruitment_station.tmpl': RecruitmentStation,
  'crafting_window.tmpl': CraftingWindow,
  'panel.tmpl': Panel,
  'character_setup.tmpl': CharacterSetup,
  'storage_window.tmpl': StorageWindow,
  'spawn_menu.tmpl': SpawnMenu,
  'survivor_choice.tmpl': SurvivorChoice,
  'survivor_sheet.tmpl': SurvivorSheet,
  'people_remembered.tmpl': PeopleRemembered,
  'wiremod_circuit.tmpl': WiremodCircuit,
  'haircut.tmpl': Haircut,
  'computer.tmpl': Computer,
  'body_status.tmpl': BodyStatus,
  'weapon_inspect.tmpl': WeaponInspect,
  'mtg_arena.tmpl': MtgArena,
  'design_planner.tmpl': DesignPlanner,
  'tool_workbench.tmpl': ToolWorkbench,
  'gunsmith_bench.tmpl': GunsmithBench,
  'god_console.tmpl': GodConsole,
  'spellwork_composer.tmpl': SpellworkComposer,
  'eft_safehouse_terminal.tmpl': EftSafehouseTerminal,
  'eft_post_raid.tmpl': EftPostRaid,
  'dagger_shuttle_terminal.tmpl': DaggerShuttleTerminal,
  'titan_bay_customizer.tmpl': TitanBayCustomizer,
  'frontier_squad_hud.tmpl': FrontierSquadHud,
};
