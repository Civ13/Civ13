# Protected cultivation

A glass roof lets a watered crop grow out of season at half speed if the local
climate suits it. It does not make a desert suitable for a cool-weather crop.
An opaque roof still shelters a plot from weather, but does not extend the
season by itself. Under any roof, water the crop yourself or set up irrigation.

## Powered greenhouses

1. Prepare a ploughed plot. A cave counts as shelter, as does ground under a
   roof. On the surface, glass roofing supplies daylight.
2. Craft a **grow light** (four steel) for caves or plots under opaque roofs.
   Craft a **greenhouse climate controller** (eight steel) if the climate or
   season is wrong for the crop. Both are in Electrical under Utilities.
3. Install the equipment within three tiles of the plot and connect it to a
   working power cable. These use the same fittings as other electric lamps:
   anchor with a wrench if necessary, connect a cable, and replace a missing or
   broken bulb. The light draws 3 units; the controller draws 6.
4. Leave a clear path on the same floor. A closed door, wall or window blocks
   the equipment, and the climate controller also needs a sheltered path. A
   controller is not itself a grow light. No power means no powered bonus.
5. Sow ordinary seeds and keep the crop watered. Equipment supplies light and
   suitable growing conditions, not soil fertility or protection from pollution.

Normal mushrooms do not need a grow light underground. Tree seedlings keep
their existing outdoor rules. Cave wheat and plump helmets are retired; their
old objects are omitted when loading an older world save. Other saved objects
load as before.

Native verification:
`python3 tests/ecology_spawning/run_linux.py . tests/protected_cultivation/probe.dm`.
