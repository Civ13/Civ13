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

Localized damage to a cell can sever any conduit running through it. Open the **BUS_NET** and **BLUEPRINT_DIFF** MFD pages to locate broken conduits and repair targets.

## Assembly Line Bays and Prefab Sub-Assembly Kits

- Load any `C13ASM/2` blueprint or preset into an **Assembly Line Bay**, feed bulk material stacks (steel, wood, planks, iron, aluminium, glass, cable, electronics, cloth, rope) into its hopper, and run the bay through its construction stages.
- **Prefab Sub-Assembly Kits** (powerpack, skinned body kit, precast wall-with-conduit panel, turret ring) bolt a matched cluster of modular parts and conduits into an assembly in one step. Once installed, every part inside the kit behaves as an ordinary modular component that can be repaired, upgraded, or salvaged individually.

## Getting an assembly line bay and kits

Research **Automobiles** and **Electricity**, then craft these from steel at a workbench:

| Item | Category | Steel |
| --- | --- | ---: |
| Assembly line bay | production | 50 |
| Prefab powerpack kit | vehicle parts | 12 |
| Prefab skinned body kit | vehicle parts | 5 |
| Precast wall-with-conduit panel | construction | 3 |
| Prefab turret ring kit | vehicle parts | 20 |

The turret ring kit also needs **Mechanized Warfare**. Hit the bay with a stack of material to load it into the hopper, and examine it to see what the next piece needs. A kit is used on an assembly it fits, and the **BLUEPRINT_DIFF** page shows what is still missing.