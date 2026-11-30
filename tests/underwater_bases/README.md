# Underwater bases

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/underwater_bases/probe.dm
```

On Linux: `python3 tests/ecology_spawning/run_linux.py . tests/underwater_bases/probe.dm 300`.

Production sources run in the shared resource-extraction constructor fixture with ordinary game startup disabled, on a 30x20 sea layer split into the shelf, open water and the deep.

- **Water in habitat modules** (`code/modules/space/habitat_water.dm`, step 2 of the underwater bases plan): a module unfolded on the seabed remembers its depth zone and starts dry at one atmosphere, warm inside and cooling toward the sea; a breach lets the sea in without losing the air, the pocket's pressure rises, and on the shelf the water stops where the squeezed air holds back the sea, while in open water it floods almost to the ceiling; a floor over half flooded slows people; a flooded module cannot be breathed, is as cold as the sea and drowns someone without a sealed suit; a hull rated shallower than its seabed leaks with no breach and one built for its zone holds; a shut hatch holds water back and an open one levels it out; an uncabled pump drains nothing and a powered one drains a patched module back to one atmosphere; water never goes negative and a flooded module keeps a small pocket; under water an electrolyser makes oxygen from the sea without being filled; the moon pool stays dry while its air holds the water down, rises when half the air is lost, floods with none and is pushed dry again when air is pumped back, and leads out to the seabed and back inside; a lock-out airlock pumped down floods when its outer hatch opens, without flooding the base, and is blown dry when pressurised; water, depth zone and hull rating save as plain numbers and the air rebuilds into the pocket the water leaves; a module on dry ground takes no water and still vents through a breach; the moon pool kit and the bilge pump are gated on Sealed Habitats and Life Support.

- **Base plan sheets** (`code/modules/space/seabase_plan.dm`, `seabase_plan_checks.dm`, step 3): every ready-made plan can be built as drawn; a plan travels as a `C13SEABASE/1/<name>/<rating>/<slots>` code that reads back the same; bad ratings, unknown pieces, slots off the grid, doubled slots, other kinds and more than 12 modules are refused; a plan needs one command module, a way in, every module docked and each airlock docked to exactly one module; a base with no quarters is warned; a deeper hull costs 20 steel per module per zone; plans need Sealed Habitats and Life Support; every piece is described; the ship's draught carries base plans and a plan drawn on a sheet reads back.

The checks drive the module step directly; they do not cover a BYOND client, crafting in play, the founding path (a later step) or full-world persistence.
