# Player submarines

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/submarine/probe.dm
```

Production sources run in the shared resource-extraction constructor fixture with ordinary game startup disabled. The fixture world is 30x30 with two levels: z2 is the surface (land at x 1-3, shallows at x 4, deep ocean beyond) and z1 is solid rock with an old tunnel, standing in for Gaia's surface and caves.

The probe covers `code/modules/1713/machinery/modular_vehicles/ships/sea_layer.dm`, `seabed.dm`, `submarine_air.dm`, `submarine_systems.dm` and `submarine.dm`:

- **Sea layer:** rock under open ocean becomes open sea; rock under land, a one-tile shell under the coast and the rock around an old tunnel stay; a second pass changes nothing; the pass waits a minute after the world is ready (so it does not stack on the end of a save load) and yields in bounded batches.
- **No swimming down:** a mob cannot enter open sea unless a hull frame covers the tile, so crew cannot leave a submerged boat.
- **Depth zones:** every sea cell gets a zone by distance from the nearest rock (shelf up to 6 tiles, open water up to 16, the deep up to 32, then the abyss), the counts add up, open sea has no air and gets colder with depth, and the hull holds air.
- **Divers:** a sealed diver (a stub standing in for a human in a diving dress) walks the open seabed but cannot step straight into or out of a submerged boat; both side hatch sections are lock-out hatches that open onto the seabed beside them, and rock against the hull keeps the hatch shut. Things dropped on the seabed stay there.
- **Torpedo tubes** (`naval/sub_torpedo_tubes.dm`): a tube in a submarine's bow sections fires along her heading whichever way it was trained; submerged it fires onto the surface above her bow, or along the sea layer when something floats there; a loaded tube may fire but takes no diver, an empty one lets a diver out onto the seabed ahead of her bow, it cannot fire with a diver in it, a diver at the shut outer door hammers for the crew at most once every few seconds, and a tube aft of the bow row neither fires nor lets divers out. On a sheet, fitting T belongs in the bow row and costs its 25 steel; anywhere else it is an error.
- **Hatch security and escape trunk:** a new boat's outer hatch is free; dogged from inside it refuses a diver outside, whose hammering reaches the crew at most once every few seconds; freed again it lets divers in. A free ascent through the escape trunk comes up on the surface above the hatch from the shelf and open water, is refused from the deep, and is blocked by something floating above.
- **Hull air:** a submerged boat holds 15 tiles of air for its crew; the blowers keep it fresh by spending the compressed-air bank; with the bank empty the air goes stale and cannot be breathed; blowing the lock-out chamber dry costs bank air and a bottle takes only the oxygen the bank still holds; on the surface the boat airs out and the bank recharges.
- **Submerged systems:** a new boat has a full battery and a hull rated for open water; the floodlights shine from the bow and drain the battery; deeper than its rating the hull springs leaks, and a leaking hull costs the air bank more; a sonar ping reports the depth and the surrounding rock; a flat battery puts out the floodlights, stops the boat and refuses a ping; on the surface the battery charges.
- **Diving gear:** the diving dress, helmet and air bottle are gated by Submarines research; the dress is rated for the shelf and has no heater, and a space pressure suit is not rated for diving. The hard dive suit, its helmet and deep hull plating are gated by Naval Aviation, and the suit is built for the deep. Each piece of diving gear has its own item and worn sprite (`icons/obj/clothing/diving.dmi`, `icons/mob/diving.dmi`, drawn by `tests/sprites/create_diving_gear.py`), and the space pressure suit keeps its own.
- **Build:** a Scout builds fifteen roofed steel hull sections with open hatches amidships, a ship wheel at the bow, the ballast and periscope station, a diesel engine and a tank, and joins the ship registry.
- **Hull:** every hull section draws its own deck and roof tile from `icons/obj/vehicles/submarine_hull.dmi` (drawn by `scripts/draw_submarine_hull.py`); the bow is glass (dense, not opaque); the watertight door to the engine room starts shut, opens and shuts by hand and blocks the way when shut; the stern quarters are sealed; the battery bank, air bank and dive locker are fitted and the fittings read the boat's battery and air.
- **Explorer:** the second model builds 21 hull sections in a 7x7 turning square with two lock-out hatches, two watertight doors, a wheel and an engine; it turns left and right inside its square with every section and roof facing the new heading; a 7x7 square turns by the same rule as the 5x5 table (`vehicle_rotation_target`).
- **Dive and surface:** a moving boat must stop first; a stopped boat over open sea dives with its crew, cargo and machinery; it cannot dive beside the coast or surface under anything floating; surfacing brings everyone back.
- **Submerged movement:** the boat moves through open sea with its crew and stops when rock lies ahead.
- **Periscope and contacts:** the periscope looks at the surface tile straight above; contacts list surface ships and aircraft, and other submerged boats by sonar without naming them; a surface ship never sees submerged boats.
- **Anti-submarine gear** (`naval/anti_submarine.dm`): an unbolted hydrophone hears nothing and one inland has no water to listen to; bolted on the shore it hears a running submerged boat by bearing and rough range, never by name, a stopped one only when close; a depth charge goes over only onto water, and one over the boat springs her leaks on the sea layer below while a far boat is left alone; six tiles wide or over the shallows it does no harm; the stern rack takes a charge, refuses to let go unbolted and, bolted facing the sea, rolls it in next to it.
- **Research and pen:** Submarines research follows Wagons & Ships, Combustion and Electricity and gates the submarine pen, which offers the Scout (5x5 square) and the Explorer (7x7 square, 140 steel), fits wherever a Scout does, launches a Scout with an empty tank and a key into a clear 5x5 square of deep sea and refuses a bay that reaches the shallows.
- **Hand-built boats** (`assembly.dm`, `ships/submarine_assembly.dm`): Submarines research gates the hull section, submarine controls, ballast station, battery bank and air bank recipes; an ordinary rudder axis does not take submarine hull sections; the controls survey a 3x5 hull and ask for a ballast station; assembled bow south it is the pen's Scout tile for tile (hull art, glass bow, watertight door, lock-out hatches, wheel, engine and tank, bolted station and gauges reading the boat); it dives, surfaces and turns, is not taken apart submerged, comes apart with its fittings loose and reassembles bow north but not across its long side; 3x4, 3x6 and 4x5 hulls are refused; a 3x7 hull assembles bow west as an Explorer with two hatches, two doors and the Explorer's speeds.
- **Submarine sheets** (`sheet.dm`, `naval/sub_draught.dm`): the Scout and Explorer example sheets lay out as the pen's boats section for section and cost their sections, controls, tank and fittings; codes read back and refuse a boat 8 long, a hatch amidships, a missing section and a ship code; the rules ask for a wheel, a station and a hatch, keep hatches to the side sections, keep fittings out of the stern and walls off the glass and the tanks, refuse a bulkhead right across her without a door, and re-plan the engine room when she is shortened; the sheet item keeps a submarine apart from a ship; drawing an Explorer's lines gives the Explorer sheet. A sheet clipped to the controls (refused if it has problems or the boat is assembled) lets a 3 by 6 hull assemble to its plan: hatches, bulkheads, door and glass bow where drawn, every section with hull art, a six-row plan and square; two battery banks hold half again a Scout's charge and a boat without banks keeps half of each; she dives, surfaces, turns and draws back to her sheet. Her sheet's figures (`naval/sub_figures.dm`) are her own: battery, air bank, top gear, stern tank and what her diesel burns equal the assembled boat's; a full battery's submerged tiles are its charge over the cost of a tile, fewer with floodlights; fifty minutes of two breathing leave the boat's bank and the sheet's the same; the air lasts two longer than six and less without an air bank; the summary lists the figures, the window's summary leaves them to its Figures panel, and a check notes her endurance.

Negative control: dropping the neighbour checks from `sea_layer_candidate()` opens the coast and tunnel shells and fails 2 checks.

Not covered: a full human through the lock-out timer, the escape trunk's breath and injury cost, the emergency ascent and the suit squeeze below its rating (the fixture cannot construct a full human), a real client at the periscope (eye and perspective), the roof images as a real client sees them from outside and inside the hull, steering from the ship wheel, the sea layer pass on a full Gaia save and load, and a human with a lifejacket (the fixture cannot construct a full human).

## Sea life

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/submarine/sea_life_probe.dm
```

Covers `ships/sea_life.dm` in a 30x30 fixture whose level 1 is a sea basin with a rock pillar:

- **Water only:** sea animals swim open sea of their own depth zones and never enter rock or a boat's hull; one carried out of its waters swims back.
- **Senses:** a diver two tiles off, a diver with a lit lamp four tiles off, or a sonar ping (`sea_noise()`, heard for six seconds within its range) scatters a shoal; a diver four tiles off without a lamp does not.
- **Kinds:** darters swim back to their school; a hurt kelp turtle hurries off and stays on the shelf; a reef eel waits hidden in water against rock, bites a diver who comes within two tiles and goes back to its crevice; a drift jelly glows, stings a diver it touches and goes dark when dead.
- **Butchering and art:** a dead shoal shows dead fish and gives raw fish only; every state exists (`icons/mob/sea_life.dmi`, drawn by `tests/sprites/create_sea_life.py`; the shoals use `icons/mob/fish.dmi`).
- **Spawning on demand:** sea animals are never saved; with nobody down in the sea `sea_life_cycle()` (run by the ecology cycle) spawns nothing; around a diver it places a small share of each kind in a ring just out of sight, in open water of their zones, eels against rock, spawns nothing more once the share is full, keeps animals near the diver, removes the living ones once nobody is down in the sea, and stops at `sea_life_cap`.

Not covered: a full human diver (bites through armour, suit tearing, hard suit against stings), Life() pacing on a live server, and a real client seeing the animals in the dark.

## Sea predators

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/submarine/sea_predators_probe.dm
```

Covers `ships/sea_predators.dm` in a 40x30 fixture whose level 1 is a sea basin with zones set by hand (open water, the deep, the abyss) and submerged-boat stand-ins (a submarine axis with ship frames):

- **Hunter sharks:** never saved; two divers side by side cover each other and the pack only circles them; a lone diver is closed on and bitten; a sonar ping draws a shark in; it keeps out of the abyss; a badly hurt shark bolts.
- **Deep ray:** glows, large art centred on its tile; ignores a dark diver away from its home but goes after one with a lit lamp; ignores a dark, quiet boat; follows a lit boat and rams her (one leak a ram); leaves her after two rams and rests; her lights draw it back later; dark and quiet, it loses interest; it swims back into its territory.
- **Abyssal hunter:** keeps to the abyss, hunts any diver it sees, rams a lit boat.
- **Bone crab:** picks a dead sea animal clean, nips a diver who keeps still beside it, leaves a moving diver alone.
- **Art and spawning:** every state exists (`icons/mob/sea_predators.dmi`, `sea_predators_large.dmi`, drawn by `tests/sprites/create_sea_predators.py`); the four predators are in the sea's on-demand table; rare kinds are only tried now and then.

Not covered: a full human diver (bleeding, armour, suit tearing), a real built submarine or dived built hull being rammed under way, and Life() pacing on a live server.

## Personal submersible

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/submarine/submersible_probe.dm
```

Covers `naval/personal_submersible.dm` with bare humans (the fixture cannot build a full human) over a sea basin with shelf, open water and the deep:

- **Surface:** it floats (never sinks), runs over water but not land, seats two, the first aboard pilots it, the pilot's keys drive it and draw on the battery, a passenger's keys do nothing.
- **Diving:** it dives below open sea; under water nobody gets in or out; the crew are not divers in the water, do not drown and breathe the cabin air, which the scrubbers and the oxygen flask keep good; it moves through open sea and will not go deeper than open water.
- **Lamps and predators:** its lamps light the water and scare shoals; a lit submersible is a boat to a large predator; a ram dents it but rams alone never wreck it, and a battered hull is fit only for the shelf; a flat battery puts the lamps out and stops it.
- **Surfacing and charging:** it cannot surface under something, surfaces under open sky, where the hatch opens; a powered charger nearby recharges it.
- **Moon pool bay:** a submerged moon pool is a bay that holds one submersible; it docks up into the pool, the hatch opens there and the crew climb out into the module, a charger in the module recharges it, and it launches back out into the sea.
- **Research and art:** the submersible and charger are gated on Naval Aviation; every state exists (`icons/obj/vehicles/submersible.dmi`, drawn by `tests/sprites/create_submersible.py`).

Not covered: a real client steering it (movement relay, eye), boarding through the timed hatch, a save and load with crew aboard, and the dived built hull's deck bay (built separately).
