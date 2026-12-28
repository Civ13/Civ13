# Crafting resources: scoped agent notes

Read only the entries relevant to the paths or behavior being changed.
Code paths and commands below are relative to the repository root unless
shown as Markdown links. These dated notes preserve subsystem contracts
and historical evidence; they are not a task-wide completion checklist.
Use the [PR completion skill](../../../.agents/skills/civ13-pr-completion/SKILL.md) for the finish line.

Explicit restrictions on live actions, held runners, credentials and feature
activation still apply to those actions. Missing native, graphical or
save/load evidence belongs in the report and never blocks a source fix.
Do not turn an evidence limitation into a new approval requirement.

<!-- 2026-11-14: data-driven tools and second materials -->
A stack recipe that needs a tool quality or a second material declares it in
`config/craft_needs.json` by product type (`craft_needs.dm`); do not add
another title-matched block to `produce_recipe()`. Tools and second stacks count
when held, worn in a real slot or at the builder's feet (at most 32 atoms, no
containers). `produce_recipe()` checks before the wait, rechecks with the real
batch size after it and pays only then. The guard reports each line to the
Crafting window and the Atlas reads the same file. Raft (2 rope) and carriage
(20 rope) use it; the remaining legacy hand-checked blocks are unchanged.

<!-- 2026-10-28: portable cloth bedding -->
Portable bedding variants use static rolled/unrolled typepaths; folding must not
convert cloth into leather. Bedrolls refuse the generic wooden-structure hammer
refund. Keep legacy leather recipes and starting equipment unchanged. The bounded
native cloth-bedding fixture checks payment, identity, the use guard and storage.
The paid six-rope hammock is mapped to Weaving and likewise refuses generic wood
recovery. Its ordinary turf placement remains an abstraction of hanging supports;
do not claim ceiling/load simulation. See `docs/rope-hammock-audit.md` for the
reviewed remaining furniture families and historical limits.
Wooden document drawers are a Fine Furniture joinery route using finished planks
and paid pegs, with the existing post-wait joinery guards. Preserve the three
plastic document-cabinet routes and their paper-only handler. See
`docs/wooden-document-drawers-audit.md`; no shared crafting rewrite is needed.
Fixed-art bed/chair sofas reject padding stacks before debit; their no-op padding
handlers must never consume materials. Fixed sofas and nonwood comfy chairs
refuse generic wood recovery. Bed/stool upholstery recovery supplies exact plain
cloth/leather stacks locally; unmapped padding stays installed on removal.
Hammer teardown must recover padding before frame output/deletion or refuse it;
the bed guard runs after its existing wait. Keep unpadded wooden-bed recovery.
See `docs/upholstered-seating-audit.md`; preserve existing costs, gates and art.
Canopy cloth/leather routes already exist. Unfold/fold revalidate the actor,
tile, item and persistence identity after waiting. Folding protects independent
roofs and keeps shared cover until the last canopy leaves. Recompute neighbor
states after retirement. See `docs/canopy-crafting-audit.md`; do not alter shared
roof/area or seasonal-collapse policy as part of a canopy recipe change.

<!-- 2026-10-28: explicit furniture joinery alternatives -->
Namespaced joinery recipes share furniture_joinery.json with Atlas/Help. Preserve
all existing recipes. Peg stock is paid only after retained equipment, secondary
stock, output occupancy, research and persistence epoch pass post-wait checks;
do not reselect a replacement tool or search nested storage. Use the primitive
woodworking shaping predicate for dowels. Its material knives wear 0.25 only on
success; assembly tools are reused. New routes are global only. See the dated
furniture audit and checked-in original-row fixtures. --compile-only explicitly
does not run crafting assertions; native/client and reachability remain separate.
Tools may be equipped or loose at the actor's feet through a bounded scan.
Preset stack subtypes retain actual-material checks. Award joinery XP only after
successful debits; preserve legacy recipe XP ordering.
Wooden shelf, fancy table and coat rack subtypes replace inherited metal
construction/refund fields. The coat rack has no separate tabletop refund.
Keep shared tables, steel racks and wooden frames unchanged; regressions cover
wood-only recovery, frame resurfacing and the existing two-log frame refund.

<!-- 2026-10-28: gathered manual woodworking -->
Manual woodworking in primitive_woodworking.dm keeps pieces and crude planks
distinct from finished planks. Whittling admits sharpened flint or an actual knife
whose working material is harder than the wood; flattening admits sharpened flint
or sharp verified non-wood working material and charges no tool wear. Wooden
handles on metal blades do not make those blades wooden. Hammer/wedge splitting
is axe-free; the existing plank-to-handle recipes remain unchanged. Ownership is
runtime-only; waits snapshot the shared persistence admission identity and become
invalid when a save/load is admitted, even if it finishes before the wait returns.
The offline source projections and hosted wiring do not establish native gameplay
or savefile acceptance. Keep the sawmill owner's one-finished-plank-per-log contract
separate; no spawn kit, map cache, peg joinery or respawn resource grant is added.
Woodworking Atlas provenance uses `scripts/atlas/woodworking-contract.json` and
the normalized source hash, not Git history. Refresh that reviewed contract when
production source changes; depth-one CI must regenerate the same catalog.

<!-- 2026-10-19: consumed crafting handles -->
Consumed wood handles are selected from hands and real equipment slots, including
shoulder/back, then retained through do_after. Revalidate the exact item and source
before debit; consume only after successful stack.use and clear its actual slot.
Do not recurse through storage or recreate handles on cancellation. Existing
get_equipped_items omits shoulder; use the slot getter with equipment priority.
<!-- 2026-10-21: digging tool and research admission -->
Trench digging uses Field Defenses, matching the trench shovel unlock; ordinary
non-harm dirt collection remains ungated. Rock mining accepts pickaxes only at
both click dispatch and shared action admission. The utensil base includes wood
knives; retain spoons for loose dirt/sand/snow collection, not rock mining.
`tests/test_digging_tools.py` checks source-derived gates offline; it does not
establish connected-client collision or native gameplay acceptance.

<!-- 2026-10-19: collision mining ownership -->
Dense mineable underground rock uses one shared click/bump mining action. Its
explicit optional do_after context owns actor and turf reservations before any
spawn; never queue mining from deferred living.Bump work or switch the player's
active hand. The custom saver must exclude both reservation pointers.

<!-- 2026-11-08: collision tree chopping -->
Walking into a dense tree (`wild/tree`, `wild/jungle`) with a chopping tool in
either hand calls the unchanged click chop in `wild/attackby`. Keep
`tree_chopping_tool()` in step with that gate; `bump_chop_target` is the
runtime-only actor reservation and stays excluded from saves.

<!-- 2026-10-11: crafting validation -->
## Crafting checks

<!-- 2026-11-01: carved sandstone casting molds -->
Sandstone casting molds inherit their matching fired clay shape for pouring,
anvil classes and research-prototype compatibility. Keep their stone flag and
oven preservation guard together. Carving retains actual sandstone, site, tools,
research and persistence admission through the wait; charge before XP/output.
See `docs/sandstone-molds.md` and `tests/stone_molds/test_source.py`. The isolated
crafting fixture's compile-only mode does not execute the new mold assertions.

<!-- 2026-10-29: portable barrel ingredient accounting -->
Portable barrels keep their existing ore/manure conversions. Require actual
open-holder capacity; debit a whole ore unit via stack.use before granting its
three-unit dose. Transfer only a complete manure payload up to ten units and
delete the item only when drained. Preview volumes with no reactions/data copy
to refuse near-capacity trace pruning. Preserve the shared-glass all-suite CI
fallback. See `docs/barrel-ingredient-audit.md`; the separate food barrels probe
does not claim inherited fruit conversion or large-dispenser lock coverage.
The following fixed-dose food extraction slice requires full existing output
capacity in all seventeen glass food branches; cinchona returns on rejection.
Keep the original yields and ordering. See `docs/glass-food-extraction-audit.md`;
variable-dose cotton and lard-candle waits remain outside that bounded fix.
The subsequent cotton slice retains the whole-pile one-to-one conversion but
requires full actual capacity and positive whole cotton stock paid via use.
See `docs/cotton-insertion-audit.md`; candle waits are still separate work.

<!-- 2026-10-29: paid cutting-board input -->
Cutting boards retain a live paid food child, with normal decay at exposed-food
rate and existing child save/load. Refuse unsupported subtypes and spoiled food;
transfer original reagents, relative age and salt instead of fresh constructor
nutrition. Knife/scraping waits revalidate the exact slot and persistence
identity; claim the slot before output constructors. Keep quantities/delays and
single parent dispatch. `docs/cutting-board-production-audit.md` distinguishes
full board handler review from barrel recipe triage.
Refuse equal splits whose reagent shares fall below chemistry's existing
minimum; otherwise trace poisons can vanish. Recheck after waits and retain the
shared holder/threshold all-suite CI fallback. Shared chemistry
pruning is unchanged; the native trace fixture demonstrates both loss and guard.
The separate food `--probe cutting` fixture avoids the crafting runner's budget;
`--compile-only` starts no world and establishes no runtime/save acceptance.

<!-- 2026-10-15: Modern processor recipe validation -->
The recipe catalog fixture defaults to era 0. New era-gated machine families
must select their real supported era in tests/crafting/checks.dm; the reactor
fuel processor is Modern despite not inheriting civ_generator. Keep separate
locked-era/node tests so a fixture-era fix cannot bypass production gating.

<!-- 2026-10-11: staged component workbench -->
`scripts/check-component-tools.py` now checks staged bench cancellation,
concurrent assembly, ingredient removal, destruction and nested native saves.
Its consumption/runtime-save negative controls mutate generated source only.
Workbench waits retain their busy lock until returning; runtime actor/wait state
must never be serialized. Bench contents are actual paid items, not stock counters.

tests/crafting/README.md documents scripts/check-recipes.py, a compiled
BYOND recipe-schema/registration and isolated crafting-fixture check. Use the
current research-tree and map-mode gates when testing material registration;
zero legacy thresholds alone do not unlock node-gated or mode-only recipes.
<!-- 2026-10-13: dehydrator native save baseline -->
`tests/food_progression/rack_save.dm` exports the owning turf and rack graph.
The 769ae4911 baseline compiled cleanly but failed exporting runtime `slots`.
Load_Entry replaces constructor contents even for an empty saved record; rack
runtime pointers must be excluded and live internal storage rebound or rebuilt.
Source-only preparation does not establish native candidate or control acceptance.

<!-- 2026-10-17: yeast bread -->
Dough bakes into a sliceable loaf only after yeast (5 `enzyme` units) is kneaded
in and its 5-minute rise deadline passes; otherwise ovens produce flatbread.
`rise_ready_at` is runtime-only and restarted by `after_load()`; `check_risen()`
is lazy so a lost wait cannot strand dough. Oven `process()` ejects products onto
its turf, so fixtures must inspect the turf, not oven contents. `map_storage.Load_Entry`
does not call `after_load()`; isolated fixtures must call it like the world loader.
`tests/yeast_bread/run.py` covers this with five generated-source controls.

<!-- 2026-10-11: automatic crafting atlas -->
`scripts/build-crafting-atlas.py --catalog-only --game-catalog UI/crafting-atlas.json`
refreshes the shared Notes-style game reference before direct local compilation.
Production build scripts do this automatically. The existing api-pages workflow
also emits `crafting/` with isolated BYOND 516.1681 inherited sprite exports.
Missing/transparent defaults use a labeled actual paper DMI source symbol;
constructor graphics and material recoloring remain dynamic. See
docs/crafting-atlas.md; acquisition annotations retain their historical audit SHA.

<!-- 2026-10-15: atlas unlock and processing contracts -->
<!-- 2026-10-23: atlas catalog variants -->
<!-- 2026-10-27: direct atlas resource search -->
Atlas search has separate bounded Resource and Recipe results. Resource matching
uses catalog names and canonical IDs, with case/whitespace/underscore normalization;
IDs and labels stay unchanged. Recipe filters do not hide resource matches; direct
resource navigation reuses atlas_resource/resource(id) and clears recipe filters.
Empty input browses recipes. tests/crafting_atlas/resource-search.test.mjs checks
the production template offline; resource_search.dm is a hosted renderer fixture,
not connected-client or live-server acceptance. Do not add guessed reagent aliases.

`scripts/atlas/variants.py` groups only identical explicit 13-field material rows
with equal extracted semantics. Catalog identity/source IDs stay as variants;
never group by name, canonical ingredients or outputs alone. Counts and legacy
pages use groups; search/system filters must match the same variant and selected
details must use its source. `tests/crafting_atlas/variants.dm` executes selected
source, old-ID, filter and legacy page contracts through the existing bounded
Atlas runner. Verify exact-head hosted renderer/assets results before acceptance.

`scripts/atlas/catalog_metadata.py` keeps unlock research tiers/minimum gates
separate from catalog field 12's maximum allowed era. Parse research constructors
with balanced arguments; the enclosing registration call adds another closing
parenthesis. Processor tiers describe station construction, not use restrictions.
`tests/crafting_atlas/run.py --compile-only` never starts DreamDaemon; runtime
navigation and omission controls require the normal isolated runner or CI.

<!-- 2026-10-11: bounded animal harvesting -->
- `code/modules/1713/animal_harvest.dm` centralizes corpse claims and bounded species products. The custom saver enumerates `tmp` fields, so in-progress harvesting/axe locks explicitly opt out via `persistence_runtime_var`.
- `tests/animal_harvest/run.py --byond-bin <516.1681-bin>` executes production yields, cancellation/concurrency, binding conservation and object save/load in temporary offline storage. `preview.py` renders existing DMI states for PR sprite review; it is not a gameplay capture or full-server memory test.

<!-- 2026-10-23: leather tanning accounting -->
Leather processing in `stacks/sheets/leather.dm` uses one eventual leather sheet
per stack unit, with distinct raw/prepared/wet/dry material identities. Never add
unpropagated per-object yield fields: splitting and merging must conserve yield.
Tanning uses explicit paid vessel interactions, since reagent touch callbacks can
see the whole holder volume. The rack preserves actual contents and excludes its
runtime epoch/busy flag from saves. `tests/animal_harvest/test_tanning_sources.py`
is offline evidence; `tanning_probe.dm` requires separate native acceptance.

<!-- 2026-11-01: tanning rack stage appearance -->
Rebuild rack overlays from live wet/dry contents on the empty frame, using the
stored item's icon, state and colour. The full-rack state contains a baked-in
hide and `filled` is false for a completed dry batch. Skip retiring/empty wet
children before drawing the new dry output; refresh load, completion, removal
and `after_load`. [Offline appearance checks](../../../tests/test_tanning_rack_appearance.py)
project the renderer and inspect existing DMI pixels; they are not engine or
savefile acceptance. Exclude derived `overlays` on export and legacy import via
the existing runtime-variable hook; reconstruct them only from saved contents.
The explicit `tanning_rack_appearance` offline baseline
suite runs all five without Pillow or native work; shared source/art changes
retain all-suite fallback. Keep appearance separate from ownership/timer rules.

Rack insertion must transfer held inventory directly with `transfer_held_item_to`,
not stage stacks through a turf. Human `drop_from_inventory` definitions must
forward the parent's result with `return ..()`; keep both organ guards and the
implicit arguments. The parent can still report TRUE after refused/redirected
movement, so destination-sensitive callers must check actual location too.
The #3286 discarded-return control now uses an explicit legacy wrapper adapter
alongside a production-human success assertion. Offline checks and the remaining
native acceptance proposal are in `tests/flax_processing/test_drop_return.py`
and `tests/flax_processing/drop-return-acceptance.md`.
The selected Linux flax runner follows the current manifest and verifies archive
members before each launch; old/mismatched banners fail offline runner contracts.
Its historical 1681 CI rejection is preserved. Existing tanning-fixture edits do
not select the harvest suite; its frozen version gate needs separate admission.
Use the production human subtype in transfer tests, not just a `/mob/living` stub.
Production `stack/Crossed` merges floor pieces
into the arriving stack; clear hand/HUD ownership only after destination admission,
check actual location, and restore the hand on rejection/redirect. Keep nodrop and
persistence movement checks. [Rack transfer regressions](../../../tests/animal_harvest/rack_transfer_probe.dm) cover
human inventory, floor-merge controls, bags, and explicit movement-failure adapters;
those adapters do not establish the exact trigger of an unobserved live failure.
Raw, prepared, wet and dry hides are `processing_only` materials: softness is not
a crafting permission. Clear cached recipes before that guard and mirror it in
Atlas export. [Hide recipe regressions](../../../tests/animal_harvest/hide_recipe_probe.dm) use the actual global catalog plus explicit
research admission; it rejects intermediate utensils while retaining leather/pelt
recipes. [Atlas contracts](../../../tests/test_tanning_atlas.py) check the exported processing-only boundary.

<!-- 2026-10-11: finite fracking verification -->
- `tests/hydraulic_fracturing/probe.dm` checks finite terrain conversion, batch
  costs, replacement cancellation and native contained-input disk saves through
  the resource-extraction launcher. Same-type `ChangeTurf()` can return the
  existing turf; use actual native replacement when testing replacement identity.
<!-- 2026-10-11: bounded mining yield comparison -->
- The resource extraction launcher's `tests/mining_yields/probe.dm` option adapts
  only RNG calls in the production mining body. It checks branch/era endpoints
  and finite conversion; fossils yield one (two in special caves), so do not
  claim every destructive resource exceeds two-unit renewable mineral batches.

<!-- 2026-10-11: petroleum save lifecycle -->
- Oil wells preserve barrels in native saved contents and rebuild runtime links after load. Constructors must not claim floor barrels: empty contents restoration can delete those links, while moving a contained barrel to its turf during save can omit it from the turf iteration. `tests/petroleum_lifecycle/probe.dm` checks disk-backed entry/turf round trips and bounded callbacks through the resource extraction launcher.
<!-- 2026-10-11: irrigation propagation -->
Irrigation propagates through cardinally connected channels with temporary local
lists. Ordinary floors and filled-in channels are not water sources; salt reaches
already-wet channels. Source removal does not drain existing channel water.
`tests/irrigation/run.ps1 -ByondBin <516.1681-bin>` checks production procedures,
including the pre-fix baseline; it does not prove map or construction acceptance.

<!-- 2026-10-11: component work tools -->
`scripts/check-component-tools.py` compiles production head/handle assembly and
material stats with isolated startup, then checks rejection, bounded properties,
wear/provenance and current-format native entry save/load. Use BYOND 516.1681.
The legacy `QDELETED` macro reads `gc_destroyed`, while legacy qdel uses
`gcDestroyed`/null locations; ingredient accessibility must also be validated.

<!-- 2026-11-23: hatchet component wear -->
Hafted work hatchets track head and handle separately. A failed handle drops
the head with its remaining condition; an exhausted metal or other nonbrittle
head must be sharpened on a grindstone before refitting. A failed brittle head
leaves only debris. Bound flint retains its existing branch-and-binding recipe.
Native saves keep the part fields, and region travel uses the existing
whole-item codec for these tools. Keep combat axes, adzes and unhafted tools
on their existing wear path.

<!-- 2026-10-11: chemistry verification -->
Chemical recipe IDs do not register reagents: each product needs a matching
`/datum/reagent` ID or mixing can consume inputs without producing the result.
`tests/chemistry/run.py` compiles production sources with normal world startup
disabled and runs bounded reactions in temporary storage. CI also runs its
wrong-feedstock negative control; this does not replace gameplay verification.
Linux DreamDaemon safe mode rejects an absolute `-log` path. Use a relative
log filename with the runtime working directory set to temporary storage.

<!-- 2026-10-11: chemistry recipe acceptance -->
<!-- 2026-10-17: chemical registration -->
`initialize_chemical_reagents()` keys reagents by `id` and skips nameless types:
a subtype without its own `id` silently replaces its parent (cafe latte once
made `"coffee"` resolve to Cafe Latte). Give every concrete reagent an `id` and
abstract parents `name = null`. A proc on a misspelled path creates a phantom
registered type. Never redeclare `/datum/chemical_reaction/` with defaults: its
`required_reagents` were inherited by `kevlar` and `wizard_boy_recipe`. Reactions
only queue in `handle_reactions()`; fixtures call `process_reactions()`.
`tests/chemical_registration/run.py` audits all of this natively.

`tests/chemistry/run.py --probe biochemistry` checks production acquisition,
construction, controlled reactions, heated polymers, gelatin separation and
engine fuel in temporary storage. See docs/chemistry-recipes.md for game yields,
finite supplies and labels. Its isolated error handler and explicit completion
flags are necessary: normal game error infrastructure is unavailable when
global/controller startup is disabled. Parenthesize each `in` expression when
combining membership checks with `&&` in DM.
<!-- 2026-10-11: gasoline precursor regression -->
`tests/chemistry/run.py --probe fuel` verifies precursor registration and real
beaker gasoline mixing; its negative control removes octane registration in a
generated copy. Fuel ratios and engine behavior are separate contracts.

<!-- 2026-10-11: wire power verification -->
`tests/power/README.md` documents isolated cable accounting regressions and an
opt-in full-game capture adapter. `scripts/test-power.ps1` requires an explicit
BYOND bin path; CI also compiles the excluded gameplay adapter. Powerflow and
currentflow are instantaneous capacity and reserved demand, not stored energy.

<!-- 2026-10-11: medicine regression isolation -->
`tests/survival/run.py` checks production disease courses, oral metabolism,
ingredient acquisition and timed fermentation/distillation in temporary storage.
Its fixture materializes the global-controller `vars` name list before union:
BYOND 516.1681 otherwise logs Bad ref during initialization on the historical
baseline too. Runtime errors/engine diagnostics invalidate evidence. Direct
`del()` of live test atoms triggers the production GC error; use `qdel()`.

<!-- 2026-10-11: trace resource extraction -->
`tests/resource_extraction/run.ps1` compiles production extraction types with
normal startup disabled and temporary storage. It checks bounded output, drill
power/callback lifecycle, construction costs, gathering guards and shortened
production action waits and serialized drill entries. It does not establish
graphical menus or full-world save round trips. Custom saves require explicit
exclusion of transient extraction locks. The fixture closes its port at startup and rejects reopening;
`-close` alone does not prevent a Windows DreamDaemon listening port.

<!-- 2026-10-11: food fertility save regression -->
- Turfs use a persistence allowlist rather than all changed vars. Dirt adds `soil_nutrition` through its parent-calling `get_saved_vars()` override; do not serialize its live soil recovery token.
- `tests/food_progression/run.py --soil-negative-control` proves omission is detected. The full-game world-save probe checks crop/soil and nested seed stock; its frozen crop does not establish post-load growth or season transitions.

<!-- 2026-10-11: trench save progress -->
- Trench types reconstruct depth/flooring and neighbor edges, but construction
  progress requires explicit turf save fields: trench_filling and dirt/sand
  trench_stage. Do not persist cooldowns, overlays or recovery registries.
- tests/trench_save/run.py runs production whole-world disk round trips with
  isolated startup and independent filling/digging omission controls.

<!-- 2026-10-12: era-dependent research prototypes -->
Established factions retain their founding research baseline when another faction
advances the world era. Prototype recipes must remain obtainable afterward:
Digital Computing needs the cold-war camera subtype, not its modern camera parent.
The compiled crafting fixture checks two-faction era advancement and the paid
recipe; --camera-prototype-negative-control restores its obsolete era cap in
isolated runtime data and must detect exactly the lost recipe.

<!-- 2026-10-12: finite digging completion -->
Loose snow/dirt/sand stock must be checked after the action wait, because another actor may consume the last unit. Underground pickaxe actions use one wait/completion path. `tests/resource_extraction/digging_probe.dm` runs production handlers with competing completion and cancellation adapters.

<!-- 2026-10-31: abstract chip batches and equal oven fuel -->
<!-- 2026-10-31: global grinder acquisition -->
The global-only constructed grinder uses 20 electronics, a scaled 120-ds base
time and exact Electricity mapping. Standard admission needs 20 even when
Production debits 18. Circuits have their existing crafting coefficient >= 2.2
and held copper/iron prerequisites; costs are nominal with bulk discounts.
No new grinder skill gate. The subtype disables dismantling/structural salvage
while retaining relocation; mapped Wizard Boy is unchanged. Preserve inherited
transaction procedures. Offline menu/build windows are limited projections,
not native construction, post-wait generic admission or map-reachability proof.

The grinder pays five logs per nonmaterial chip batch; a stack holds ten batches.
Held chips use only the oven-family fuel path, paying before equal fuel/residue
credits of five per batch. No wood-material alias, reverse conversion or pulp
recipe is added. Existing grinder guards stay intact. Tests/grinder projects the
production branches offline; native inventory, burn and save round trips remain
separate acceptance. Reuse the existing small-wood sprite.

<!-- 2026-10-15: paid wood residue and plant nitrary -->
Wood-fuel residue uses a saved scalar ledger shared by existing ovens, furnaces
and factories; unknown legacy fuel earns no ash. The existing compost bin's
optional nitrary mode stores paid feedstock and remaining active-server time,
excluding its runtime clock. Feedstock uses stack.use without a human argument:
Production religion otherwise discounts consumption and breaks conservation.
See docs/wood-ash-compost.md and tests/wood_ash_compost/run.py for isolated
production-path/native-save checks and generated-source mutation controls.

<!-- 2026-11-02: generated crafting files -->
Recipe, constructor or atlas metadata changes must ship a regenerated
`UI/crafting-atlas.json` and refreshed counts in
`docs/crafting-recipe-audit-index.json`; CI fails on either being stale. Run
`python3 scripts/agent_preflight.py generated --write`. On a merge conflict in
either file, take one side and regenerate on the merged tree; never hand-merge.

<!-- 2026-11-04: balanced diet -->
- Diet (`code/modules/diet/diet.dm`, `docs/balanced-diet.md`) credits only metabolized nutrition after hunger; keep `nutriment`/drink `affect_ingest` hunger lines first. New edible flavours need a `diet_descriptor_profiles` entry, and taste-category flavours must stay reachable (`tests/balanced_diet`). Stamina refill goes through `diet_recover_stamina()`; penalties stay off until per-map availability is shown.

## Melting

A bloomery melts made things back into bars (`code/game/objects/structures/blacksmithing/melting.dm`).
`melted_bars(path)` gives a hand-sized thing's bars, `/obj/structure/proc/melts_into()` a big thing's.
Both take three quarters of `metal_cost()`, the cheapest way to make the thing, so a new recipe that makes
something from less metal lowers what it melts into. A new big metal thing needs only its own `melts_into()`.
`tests/bloomery_melting/probe.dm` checks that nothing melts for a profit.

## Sand casting

`code/game/objects/structures/blacksmithing/sand_casting.dm` casts big things: a pattern in a molding box, rammed sand,
molten metal from fired pots and jugs, a wait, and a hammer. `sand_castings()` is the only table: a new row needs a
`/obj/item/weapon/casting_pattern/<pattern>` with a wood recipe, a `laid_<pattern>` and `pattern_<pattern>` state from
`tests/sprites/create_sand_casting.py`, and a tool row in `config/craft_needs.json`. The Atlas reads the table too.

- `/datum/craft_guard/must_be_cast` refuses the bar recipe for a table row's result in persistent worlds; "recipe" is
  the material that bar recipe supplies, or "kept" where it stays. Rounds keep it. `metal_cost()` still reads the bar recipe, so a cast thing
  melts down for the same as before: keep "units" at or above that cost.
- The wait is counted in `wait_left`, not as a `world.time` stamp, so a mold goes on where it was after a save.
- A spoiled casting gives all its metal back as `/obj/item/stack/ore/casting_scrap`, which pots and jugs melt, or its
  `/iron` kind, which a blast furnace takes.
- Two metals can share a pattern (the cannon). `take_metal()` settles the row at the first pour.
- A blast furnace taps its pig iron into the rammed boxes beside it (`tap_into_molds()`) before it drops the rest.
- Two pig iron refine into one wrought iron, so cast iron things melt into pig iron: `cast_iron` on a cannon and
  `/obj/structure/anvil/cast`. A machine frame has a bar recipe too (8 iron), so a frame can always be made.

- "count" is how many pieces one mold gives. Machine parts come out in the "cast iron" material.

## Cupola and cast iron

`code/game/objects/structures/blacksmithing/cupola.dm` melts pig iron in bulk. The cupola is a `/obj/structure/steel_works`
with coke only, a blast check in `start_problem()` and no solid output: `molten` waits to be tapped with
`/obj/item/weapon/foundry_ladle`, and the ladle fills a mold through `take_metal()`.

- Both count the time the iron stays molten in `hold_left`, saved, and drop pig iron when it runs out. No iron is lost.
- `cast_iron_units()` is what a loose thing melts into. Keep it under what casting the thing takes ("units" / "count").
- `/material/cast_iron` has no stack: only castings are made of it. Pipes are `/obj/item/stack/pipe_lengths`, which lays
  `pipe_type` in `pipe_material`.

## Casting foundry

The tools are in `dedicated_workbenches.dm`; `casting_foundry.dm` adds iron castings and working by itself.

- `iron_castings()` is the table: result, "metal" per pour, "count" per pour. The foundry's `tool_recipes()` is the toolsmith's
  table plus this one, so the bench's own procs read `tool_recipes()`, never `toolsmith_recipes()`.
- `draw_iron()` takes molten iron from a cupola right beside it, only while an iron casting is selected.
- `start_line()` checks what the player knows once; the saved `by_itself` then stands for that until the choice changes.
  Each piece is one `addtimer` step, and `line_problem()` says why it waits.
- `pay_for_cast()` and `make_cast()` serve both the worker and the line.

`python3 tests/ecology_spawning/run_linux.py . tests/sand_casting/probe.dm 300` checks all three parts.
