# Vehicle maintenance

Plan: component-level maintenance for every vehicle (approved by the maintainer
2026-12-05), built in seven parts. This page records what is built.

## Part 1: part condition (`modular_vehicles/vehicle_wear.dm`)

Parts lose condition only for a reason a driver would expect. Nothing wears
while a vehicle stands still and nothing breaks at random.

| Part | Wears with | Effect | Mend by hand |
| --- | --- | --- | --- |
| Wheels and tracks (`condition`, 0-100) | Each tile driven: firm ground 0.0003, rough ground (grass, dirt, rock, snow) and sand 2x, mud and standing water 3x; about 30 hours of road driving for a set | Under 60 worn: step delay x1.05; under 25 failing: x1.15; 0: gives out (the old `broken` flag) and the vehicle stops | Welding tool on the wheel or its frame, 20 s, back to 100 |
| Fuel tank on a frame (`holes`, 0-3) | Shots on that frame: 10% a hit, 50% for a shell | Each hole lets out 0.5 units for each tile driven, never while parked | One cloth, rubber or plastic per hole, 4 s |
| Walls and glass (wall health) | Hits only (unchanged) | Breach at 0 (unchanged) | Steel with a welding tool in the other hand (walls) or a glass sheet (windows, windshields): 30 a piece, up to what the wall held new |

- `note_wall_full()` (from the frame's `update_icon()`) records each wall
  type's health the first time the frame draws it, in `wall_full`. A breach
  welded shut keeps its record. Vehicles saved damaged before this part
  count their current health as full.
- Hooks: `movementloop()` (axis.dm) calls `wear_running_gear()`;
  `get_speed()` (vehicles.dm) multiplies by `running_gear_delay_factor()`;
  the frame's `bullet_act()`, `attackby()` and `examine()` call `parts_hit()`,
  `parts_attackby()` and `condition_examine()`. The welding repairs in
  `frame.dm` and `movement.dm` now go through `weld_mend()`.
- Probe: `tests/vehicle_wear/probe.dm`.

## Part 2: doors, glass and panels (`modular_vehicles/vehicle_body_parts.dm`)

Plain walls (`c_wall`, `c_thin`), doors (`c_door`, `c_windoweddoor`) and glass
(windows, windshields) on a land vehicle are bolt-on parts. Armour, `sub_`,
`boat_` and a model's own `*_frame` hull sections are not.

- **Off:** a wrench on a frame with an axis; pick the side; 4 s (mechanic
  trade time). A locked vehicle (`has_door_lock()` and not unlocked) unbolts
  only from inside (`door_inside()`). The part comes away as an item that
  keeps the wall list (type, health) and `full`, what it held new.
- **On:** hold the part with a wrench in the other hand and use it on a frame
  with an open outer side (no wall, not facing another frame of the same
  vehicle); 4 s. A bare frame from a vehicle sheet gets its body this way.
- **Benefits follow the wall:** a door gives cover, keeps weather out and is
  the only thing the vehicle's lock works on (`opening_walls()`); with no door
  on a side there is no lock and no cover there. Glass stops light shots and
  lets you see out; a panel is cover with no view.
- **Crafting** (steel or glass, Automobiles): car body panel 2 steel, car door
  3 steel, car window 2 glass, windshield 3 glass, glazed car door 3 glass.
- **Art:** `icons/obj/vehicles/vehicle_maintenance.dmi` by Fable 5.2 from
  `tests/sprites/create_vehicle_maintenance.py`: the five loose parts, a car
  battery, headlight, screw and hydraulic jacks, and overlays for a holed
  tank (`fuel_leak`), worn wheels and tracks (`wheel_worn`, `track_worn`,
  four directions, drawn on the wheel below 60) and a jacked corner.
- Probe: `tests/vehicle_body_parts/probe.dm`.
