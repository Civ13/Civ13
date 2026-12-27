# Civ13 Assembly Core Runtime

Civ13 includes `core\core_assembly.dme` from `civ13-core` and binds its game-neutral Assembly Core primitives (`/datum/assembly_blueprint`, `/datum/assembly`, `/datum/assembly_body`, `/datum/component/slot_host`, `/datum/assembly_bus_graph`, `/datum/piece_plan`) to Civ13's vehicles, buildings, single-tile modular items, and bulk industrial lines.

## Modules

- `code/modules/1713/piece_projects.dm` - Reconciles Civ13's `/datum/piece_plan` helpers (`spent()`, `piece_cost_text()`, `piece_material()`, `piece_pay()`, `piece_refund()`) with `core`'s `/datum/piece_plan`, preserving subtype-declared `stages` lists on `/datum/slipway_design/*` and Civ13's `progress_text()` phrasing.
- `code/modules/assembly/assembly_compiler.dm` - Canonical codec/survey wrappers (`assembly_codec_encode()`, `assembly_codec_decode()`, `assembly_survey()`), the Civ13 runtime assembly datum (`/datum/assembly/civ13`), the single world compiler (`civ13_assembly_instantiate(BP, origin, dir, ctx)`), the Civ13 material cost catalog (`assembly_cost_catalog()`), and the lazy declarative `C13ASM/2` Preset Registry (`assembly_presets()`, `assembly_preset()`).
- `code/modules/assembly/assembly_bodies.dm` - Concrete Civ13 `/datum/assembly_body` subtypes:
  - `/datum/assembly_body/civ13_mobile_grid`: Arbitrary-polygon moving body bridging `craft_rigid_begin()`/`craft_rigid_settle()`, `/datum/vehicle_offset`, and `turn_swing_time()`, with dirty-cached total mass and 3D center-of-mass driving `turning_tip_factor`, `aircraft_stall_margin`, `ship_list_deg`, and `ship_drag_factor`.
  - `/datum/assembly_body/civ13_static`: Static building and infrastructure body bridging `C13HOUSE/1` (`/datum/house_plan`) <-> `C13ASM/2`, compiling staged contractor `/datum/piece_plan` jobs, running `structural_load_report()`, and turning `diff_against_blueprint()` into `repair_outlines()`.
  - `/datum/assembly_body/civ13_single_atom`: Single-tile `/datum/component/slot_host` adapter bridging modular furniture (`/obj/structure/bed`), modular computers (`/obj/structure/modular_computer`), and `C13GUN/1` gun blueprints.
- `code/modules/assembly/assembly_buses.dm` - Physical bus runtime (`/datum/assembly_bus_runtime`) over `core`'s Edmonds-Karp `/datum/assembly_bus_graph` covering torque, fuel, power, fluid/coolant, signal, and structural load buses with localized battle-damage cell severing (`apply_cell_damage()`, `repair_cell_buses()`), cross-bus fuel/coolant/drivetrain coupling, control-signal dispatch (`dispatch_signal()`), and live MFD v2 page providers (`/datum/mfd_page_provider/assembly_buses` and `/datum/mfd_page_provider/assembly_diff`).
- `code/modules/assembly/assembly_industrial.dm` - 1:1 bulk industrial mechanics with zero duplicate stat tables:
  - `/obj/structure/assembly_line_bay`: Builds any `C13ASM/2` blueprint in stages from bulk stock through `to_piece_plan()` and emits genuine 1:1 `/datum/assembly/civ13` outputs via `civ13_assembly_instantiate()`.
  - `/obj/item/prefab_subassembly_kit`: Stamped modular sub-assemblies (`powerpack`, `body_kit`, `precast_wall_panel`, `turret_ring`) that bolt into live assemblies in one action while producing ordinary modular parts and bus conduits that can be repaired or salvaged individually (`assembly_salvage_slot_part()`).

## Verification

- Offline source contracts: `py -3 -m unittest tests.assembly_core.test_assembly_core` (registered in `scripts/ci_baseline.py` as `assembly_core`).
- Native DreamDaemon probe: `py -3 tests/assembly_core/run.py --byond-bin "C:\Program Files (x86)\BYOND\bin"`.
