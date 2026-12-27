# Guide to Modular Assemblies

Modular assemblies unify vehicles, aircraft, vessels, buildings, modular furniture, modular computers, and custom firearms under one shared blueprint format (`C13ASM/2`).

## Blueprints and 1:1 Parity

- Every factory preset, hand-built design, and assembly-line product compiles from the same `C13ASM/2` blueprint format.
- A machine or vehicle built on an **Assembly Line Bay** has the exact same frame cells, armour edges, installed components, internal buses, mass, and balance as one assembled by hand.
- Surveying a live assembly produces a `C13ASM/2` code that can be shared, copied, or diffed against the original plan to highlight missing or damaged sections.

## Internal Buses and Battle Damage

Multi-cell assemblies route six physical internal networks through their cells:

- **Torque** links engines, gearboxes, driveshafts, and wheels, tracks, propellers, or screws.
- **Fuel** feeds engines and generators from fuel tanks; severing a fuel line starves the drivetrain.
- **Power** distributes electricity from generators and batteries to consoles, lights, and equipment.
- **Fluid** circulates coolant and ballast; losing coolant triggers an overheating fault.
- **Signal** connects helms, cockpits, and switches to engines, turrets, and part groups.
- **Load** carries upper-storey and turret weight down to foundations and hulls.

Localized damage to a cell can sever any conduit running through it. Display pages for the buses and for comparing an assembly with its plan exist in the game files, but no player can open them yet.

## Assembly Line Bays and Prefab Sub-Assembly Kits

- Load any `C13ASM/2` blueprint or preset into an **Assembly Line Bay**, feed bulk material stacks (steel, wood, planks, iron, aluminium, glass, cable, electronics, cloth, rope) into its hopper, and run the bay through its construction stages.
- **Prefab Sub-Assembly Kits** (powerpack, skinned body kit, precast wall-with-conduit panel, turret ring) can be set in an **Assembly Line Bay** after choosing a blueprint so they are bolted into the next finished product. Once bolted in, every part inside the kit behaves as an ordinary modular component. Fitting kits directly onto an existing vehicle in the world is not wired up yet.

## Getting an assembly line bay and kits

Research **Automobiles**, then craft these from steel:

| Item | Category | Steel | Research |
| --- | --- | ---: | --- |
| Assembly line bay | production | 50 | Automobiles |
| Prefab powerpack kit | vehicle parts | 12 | Automobiles |
| Prefab skinned body kit | vehicle parts | 5 | Automobiles |
| Precast wall-with-conduit panel | construction | 3 | Automobiles |
| Prefab turret ring kit | vehicle parts | 20 | Mechanized Warfare |

- Hit the bay with a stack of material to load it into the hopper.
- Hit the bay with a prefab kit (after choosing a blueprint) to queue it for the next build.
- Use the bay to choose a factory blueprint, paste a `C13ASM/2` code, build the next piece, build it all, take the stock back, clear the blueprint, or open the **ASSEMBLY_LINE** display.
- Examine the bay to see the loaded blueprint, what the next piece needs, waiting kits, and what the hopper holds.
- Finished products come out on the tile north of the bay. If the bay is taken apart, the stock in its hopper is dropped on the floor.

