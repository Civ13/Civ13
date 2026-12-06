# Cable risers, bus tie switches and ladder pairing

```
python3 tests/cable_risers/run.py --byond-bin <pinned bin> --output <empty directory>
```

Builds the full game source without maps or startup, adds `probe.dm` and runs
it headless on a 32 x 24 x 3 world. It checks that a pair of cable risers joins
the cables on the same x and y of adjacent levels into one grid, that a
consumer on level 3 draws from an engine on level 1 only through risers on all
three levels, that unfastening or destroying a riser and cutting a cable split
the grid without stale cross-level links, that riser links are runtime only,
that a simulated reload (links and grid totals dropped, then each riser's
`after_load` run in three different level orders) rebuilds the same grid,
that a bus tie switch joins two runs on its tile only while closed, and that
ladders pair through `multiz_level_above()` and `multiz_level_below()`.
`power_leads.dm` checks the visible lead a cable draws to a machine dragged
onto it from the next tile, diagonals included, with its matching half on the
machine's tile, and that the lead moves,
disappears and is redrawn after a load with the attachment. `shore_power.dm`
also checks the tether drawn between plugged shore ports.

The modular cases install cables and risers with a human's held tools. They
light a real lamp across two levels, wrench one riser loose and secure it
again, and check that neighboring vehicles and overlapping world wires stay
separate. A fueled modular ship retains its original cables, riser and lamp
through helm turns and a checked step. A light plane retains the same grid
through takeoff. Cutting a cable and moving its frame alone detach the load.

The same runner saves a wired modular ship and restores it in a second fresh
BYOND process. Run just this check with `--restart-only`. The fixture uses
disposable world files, checks the restored frame ownership, wire links and
fuel, then starts the restored engine through the game proc to power its lamp.
`--boathouse-only` saves the same circuit while the boat is in a boathouse.
The fresh process hauls it out and starts the engine after checking the
battery's charge and local lead.

`--aircraft-only` starts two fresh BYOND processes for the unkeyed fixed-wing crossing.
The departure fixture uses the ordinary flight preparation and the arrival
uses the ordinary payload reader and aircraft builder. The pilot retries
after an off-aircraft lead is refused. The arriving lamp works after flight
resumes, with the mounted cables and stored battery energy preserved.
The departure fixture also refuses a wired aircraft with a valid source key,
leaving its working controls and circuit in place.

An unplugged shore inlet travels with an unkeyed fixed-wing aircraft. The fixture checks
the original frame mount, any local lead, and the absence of a live shore
connection on arrival. The aircraft also carries an installed inlet that has
yet to be wired. Shore outlets stay at the dock. Road vehicles keep local shore
power and the existing unwired crossing path.

| Vehicle | Ownership and crossing path | Coverage |
| --- | --- | --- |
| Built surface hull | Hull tiller and built craft, sea-voyage record | `tests/naval_carrier/crossing_probe.dm` checks source refusal, a blocked upper berth, and the restored circuit across two decks. |
| Built airship | Airship helm, single-deck airship voyage record | `tests/airship_hull/voyage_probe.dm` checks source refusal, a wired arrival, and the legacy unwired record. |
| Modular wheeled and tracked vehicles | Car axis and frames, ground gate with the existing unwired vehicle record | The mounted circuit stays aboard during local driving. The ground gate refuses fitted wiring before escrow. `tests/ground_crossing/recovery_probe.dm` exercises the existing unwired travel and refusal paths. |
| Modular fixed-wing aircraft | Aircraft axis and frames, flight gate and shared planar record | The two-process fixture covers fitted travel for unkeyed aircraft. Keyed aircraft keep the existing unwired path. |
| Modular ships and submarines | Ship axis, ship frames and shipwheel. The current controls have no region voyage manifest. | The modular ship covers local motion and a full restart. The submarine keeps its powered lamp through a refused dive, a dive and resurfacing, with a nearby seabed cable kept separate. Boathouse stow and haul-out are separate local storage operations. |

Region fixtures use isolated payloads and simulated responses. Dream Seeker
use, a live region pair, and dug-cave and building-level maps remain open.
Fitted road travel and fitted travel on keyed aircraft remain deferred until an
independent destination can verify the committed ignition-key generation
before source release.
