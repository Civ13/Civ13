# Workshop spares

Part 3 of [the industrial bridge](1903-to-1943-industrial-bridge.md): repair
jobs for pumps, engines and vehicles with player-made spares, so parts are
worth stocking even without a [standing request](standing-requests.md).

It reuses the standard machine parts and their slots
([material roles](material-roles.md#machine-slots)); no new part type was added,
since gears, shafts, bearings and springs already serve many machines.

| Machine | Wearing parts | Wears with | Lasts (standard set) |
| --- | --- | --- | --- |
| Combustion engine (every `/obj/structure/engine/internal`: cars, trucks, planes, boats, generators) | bearing, valve spring (steel, precise) | running time | about 22 hours running |
| Land oil well | pump shaft, bearing (wood) | each two-minute pumping stroke | about 13 hours pumping |

- Wear 42 is failing (a 15% chance each start or stroke that it jams: the
  engine does not start, the well loses that batch) and 63 is worn out: the
  engine knocks and dies and will not start; the well stops pumping. A worn
  part (21) does not slow an engine or a well.
- Examine the engine or well to see its parts. Use a matching part on it to fit
  it (four seconds). Engines need precision: a rough part runs at 60% at best,
  so lathe-cut steel springs and bearings are the engine trade's spares. A part
  someone fitted earlier comes back out with its wear; the built-in one is
  scrap.
- Offshore rigs draw on their field and cable power and keep no pump parts.
- Code: `code/modules/materials/machine_slots.dm` (`machine_slot_tables_late`,
  `machine_engine_running_wear`, `machine_engine_worn_out`,
  `machine_pump_batch_allowed`), called from
  `engines/internal_combustion.dm`, `engines/engines.dm` and `production.dm`.
  Probe: `tests/machine_parts/spares_probe.dm`.

Vehicle wheels and broken engines keep their welder repair. Taking an engine or
well apart does not yet hand back fitted parts.
