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
