# Orbital stations

Val approved this plan on 2026-11-07. The full design, the review and the
13-step PR plan are in the project's planning document. This page records
what the code does so far and the rules later steps must keep.

## Rules

- **Orbit is its own region**, shard kind `ORBIT`. It is never the mainland,
  and trail markers never offer it. It is reached only by rocket.
- **One level, cut into lots** (Val, 2026-12-14; it replaced the 24 linked
  planes). `maps/space/orbit.dmm` is one 2000 x 2000 level of vacuum, cut
  into lots of `ORBIT_LOT_SIZE` (80) tiles, 25 x 25 of them
  (`code/modules/space/orbit_world.dm`). Nothing resizes the world at
  runtime. Vacuum turfs set `lighting_never`, so the empty level builds no
  lighting overlays (a lit 1000 x 1000 vacuum cost about 500 MB more).
- **The lot registry hands out lots.** The middle lot is the arrival lot,
  owned by `arrival`, holds the registry and is never released. Claims take
  the free lot nearest the arrival lot (by rings, then lot number), or one
  asked for by number. A station owner holds at most
  `ORBIT_STATION_LOT_QUOTA` (6) lots.
- **The chart is the map.** The orbit chart's 100 x 100 squares each cover
  `orbit_chart_tiles()` tiles of the level (20 on the live map), so a
  station's chart spot is where its first lot lies, and a new station is
  founded in the free lot nearest the next spot of a spiral out from the
  beacon.
- **Edges.** Pods and modules may cross a lot line only into another lot of
  the same owner; EVA drifting crosses lot lines freely and stops at the
  map's edge.
- **Decks are storeys.** A station's or spacecraft's decks are storeys over
  and under its main deck (`orbit_decks.dm`), at most `ORBIT_DECKS_UP` (3)
  above and `ORBIT_DECKS_DOWN` (2) below, and every deck module stands right
  over or under a module of the deck toward the main one.
- **Saves.** The level saves sparsely against vacuum (sparse kind `orbit`),
  so empty lots cost almost nothing. The registry's fields are text keys
  with number or text values.
- **Durable profile.** `/obj/map_metadata/nomads/orbit` is listed in
  `durable_nomads_profiles()`.
- The region describes its free lots to its peers (the `free_planes` key),
  so a launch office can refuse before launching into a full orbit.

## Built

| Step | What | Where |
| --- | --- | --- |
| 1-2 | Cable risers and bus tie switches; ladders and stairs through `multiz_level_*` | #3902, `code/modules/1713/machinery/cable_risers.dm` |
| 3 | Orbit world skeleton: kind, vacuum, area, metadata, map, plane registry, seams, sparse saves | #3909, `code/modules/space/orbit_world.dm`, `maps/space/orbit.dmm` |
| 4 | Orbital flight: Orbital Flight node, two-stage rocket, launch pads to orbit, capsule shelter with bunk, deorbit home | #3916, `code/modules/space/orbital_flight.dm`, `lander.dm` |
| 5 | EVA in orbit: handholds, push-off and drift, truss, safety tether, lost drifters at unlinked edges | #3933, `code/modules/space/orbit_eva.dm` |
| 6a | Station hardware: orbital day, module heat, fixed solar wing, fuel cell, radiator, orbital workshop, debris breaches | #3934, `code/modules/space/orbit_station.dm` |
| 6b | Starter stations: launch complex office project, 1969 station founded on a free plane, return capsule hatch, orbit console with lost-drifter recovery | `code/modules/space/orbit_project.dm`, `party_train.dm` |
| 6c | Moon gear: lunar surface kit, sortie reserve and lift-off home from a landed lander | `code/modules/space/lander.dm` |
| 8 | Module pods and docking: release a kit as a pod, RCS steering from the pod or an orbit console, hard dock, fold back, party checks, rams | #3948, `code/modules/space/orbit_pods.dm` |
| 9 | Decks: node modules, deck hatches, building a deck above or below, shared air between decks, console over every deck | #3949, `code/modules/space/orbit_decks.dm` |
| 10a | Upkeep: orbit decay by band, drag heating and strikes, reboost thruster, altitude on the console | #3952, `code/modules/space/orbit_upkeep.dm` |
| 10b | 2013 layout and hardware: tracking solar array, radioisotope generator, bigger starter station | #3956, `orbit_station.dm`, `orbit_project.dm` |
| 10c | Wear: scrubber sorbent beds and cartridges, solar cell wear and glass repairs | #3959, `code/modules/space/orbit_wear.dm` |
| 11 | Sectors outward (2026): sector beacon claims a plane at an edge, edge couplers carry power across the seam, seam margins for modules and pods | #3961, `code/modules/space/orbit_sectors.dm` |
| 12a | Reusable launch (2026): eight-seat crew ship on a booster that lands back, booster wear and steel refurbishment, eight seats home in orbit | #3966, `code/modules/space/orbit_reusable.dm` |
| 12b | 2026 starter station: a second deck above the hub (node, quarters, storage, own life support, riser power, open deck hatches) and a sector beacon in the crate | #3978, `orbit_project.dm` |
| 13 | Wider network: station transceiver (a relay with its own dish), flights from orbit down to the Moon and Mars and back up checked | `code/modules/space/orbit_network.dm` |
| 10d | Cargo freighter (2013): uncrewed rocket with a 20-item hold, lands its crate beside the party's station hatch or launch complex office, comes back when refused; journaled "freight" payloads in the transfer agent, replayed after a reload | `code/modules/space/orbit_freight.dm`, `transfer_bridge.dm`, `tools/transfer_storage/region.py` |
| 14 | Satellites: satellite launcher, ground station, weather (forecast from the season and storm timers), comms (relays need no antenna, half wear), navigation (2013, GPS receiver with waypoints), spy satellite (rival stations, pads, vehicles and people outdoors) and survey orbiter (maps the Moon or Mars for a mission console) | `code/modules/space/satellites.dm`, `radio_relay.dm` |
| 15 | Station visits (2013): docking port on a station plane, owners choose who may dock (only us, guests, everyone), ferry across and home, parcels for the station or its guests | `code/modules/space/orbit_docking.dm` |
| 22 | Rocket berths (1969): a docking airlock in every station, free berths advertised to other worlds, launches choose a free welcoming port, capsules dock against the hatch, bars from inside or outside | `orbit_docking.dm`, `orbital_flight.dm`, `lander.dm`, `station_plan.dm` |
| 19 | Freight routes: freight dispatcher beside a pad loads the freighter there from crates beside it and launches it for its party at a set load, never waking a sleeping world | `code/modules/space/orbit_freight_routes.dm` |
| 18 | Asteroid mining: small asteroids drift onto station planes (hazard clock, max 2), tether to keep, mine with a pickaxe for iron, copper, ice, silver, gold | `code/modules/space/orbit_asteroids.dm` |
| 17 | Station defences: hull armour plates (3 per module, each soaks a strike) and the 2013 point-defence turret (75% intercept within 7 tiles, +15 s per turret, max 2, on forced dockings) | `code/modules/space/orbit_defences.dm` |
| 16 | Zero-g manufacturing: microgravity lab in a sealed, cabled module grows semiconductors, protein crystals and gems | `code/modules/space/orbit_lab.dm` |
| 21 | Orbital artillery: a battery on the party's station fires three-shell salvos at an awake ground world through the agents (`/strike/send`); the target lands it on a spotter's painted mark (30 s warning, 10 min cooldown) or on what the party's spy satellite sees outdoors (60 s, 20 min), or it burns up | `code/modules/space/orbit_artillery.dm`, `tools/transfer_storage/radio.py` |
| 20 | Orbital refinery: electric furnace in a sealed, cabled module smelts asteroid iron into steel (2:1) and copper, silver and gold ore into ingots, no fuel, belt ports | `code/modules/space/orbit_refinery.dm` |
| 12c | Methane-oxygen fuel: methane and methalox chemistry, methalox plant (ice plus CO2 from Martian air or a module's air), reusable booster wears half as much on methalox, one fuel per tank | `code/modules/space/methalox.dm`, `lander.dm`, `orbit_reusable.dm` |
| One level | One level (2026-12-14): the 24 planes become one 2000 x 2000 level cut into 80-tile lots; stations, capsules, sites and the lanes claim lots, the chart square is the map position, decks are storeys over the main deck, sectors are the next lot, couplers retired, vacuum unlit | `orbit_world.dm`, `orbit_decks.dm`, `orbit_sectors.dm`, `spacecraft.dm`, `maps/space/orbit.dmm` |

## Next

7. Live: the first orbit region (Val set it up on 2026-11-07).
A compact fission reactor was dropped: the controlled reactor generator
(2013) already runs in orbit. The 3D printer already works in orbit. Seal
and battery wear wait for a reason to exist (seals already fail through
breaches and strikes).

## Orbital flight

- **Orbit opens in 1969** (age 7), like the Moon. A launch pad may lead to an
  orbit region; trails never do. Orbit needs no survey map.
- **The two-stage rocket** is a crewed lander subtype: 3 seats, 10 cargo
  items, 600 units of propellant, gated on Orbital Flight (after Crewed
  Flight). It flies only to orbit, and a lander cannot reach orbit. It refuses
  to launch when the orbit region last reported no free lot.
- **The capsule** is built by the first arrival of a flight. It claims the
  free lot nearest the arrival lot (owner `capsule:<flight id>`) and sits in
  its middle; when every lot is taken it shares the arrival lot at a clear
  spot away from its edges. It is a landed lander subtype: a 3 x 3 sealed deck, about three
  hours of air and power, one claimable bunk, vacuum cold outside and no dust
  storms.
- **Deorbit.** Crew strap in on the capsule's tile and deorbit; they travel
  home to the mainland as a flight home. A capsule
  will not deorbit while someone else is in its cabin or keeps its bunk as
  home. The capsule is then spent: its deck turns back to vacuum, its bunk
  goes, and its lot is released only when nothing else stands on it.
- **Landing home beside a pad.** A flight home sets down on a clear tile
  beside a launch pad on the mainland: first a pad set to fly back to the
  world the crew left, then any other pad. The first arrival picks the spot
  and the rest of the crew land on it. With no pad, or every pad hemmed in on
  all sides, the crew arrive at the mainland's ordinary arrival point. The
  same holds for a sortie lander's lift-off from the Moon or Mars and for a
  launch from a pad set for the mainland. A modular rocket's capsule comes
  down near its crew as before, so beside the pad too. Docking a capsule to a
  station is step 22.

The arrival lot's `JoinLateCiv` landmark is a fallback for travellers who
arrive with no capsule. A live orbit region still needs Val's rollout step.

## EVA in orbit

- **Handholds.** On vacuum a person moves freely only while something to hold
  is within one tile: any ground that is not vacuum (a capsule deck, a
  habitat floor or hull), a truss, or any anchored or solid structure.
- **Drift.** Stepping away from the last handhold pushes off: the person
  drifts on in that direction one tile every 0.4 seconds, cannot steer, and
  stops when a handhold comes within reach or something blocks them. A drift
  crosses lot lines freely.
- **Lost drifters.** A drift into the map's edge stops there with nothing in
  reach. The drifter stays until recovered or until their air runs out
  (recovery from an orbit console comes with the station step).
- **Truss** (2 steel) is an anchored open frame to hold. The **safety tether**
  (1 steel, belt or hand) clips to a handhold within reach. Clipped, a drift
  stops at seven tiles and pulls back to the clip, and the wearer can haul
  themselves back toward it. Both are gated
  on Orbital Flight.
- Drifting is a process-local loop: it never saves, stops while the world is
  empty and wakes on the next move. A tether's clip is not saved either. A
  person restored mid-drift can push off again, unless lost at an edge.

## Station hardware

- **Orbital day.** Each orbit is 20 minutes of sunlight and 10 of shade. The
  registry keeps whether the station is sunlit and the seconds left as plain
  numbers; the clock only counts while the world has players, and no call
  counts more than 10 seconds at once. Sunrise and sunset are announced in
  orbit.
- **Heat.** A module in orbit cools slowly to the -100 C of space, gains
  0.15 C a second from the sun while sunlit, and gains heat from every
  machine working inside it (its power draw). Heaters carry it through the
  shade; radiators shed what is above room temperature. Orbit has no dust
  storms or cold snaps; solar flares still happen.
- **Solar.** Any solar generator in orbit follows the orbital day and
  ignores the weather. The **fixed solar wing** (20 PU) is the orbit panel.
- **Fuel cell** (15 PU) burns hydrogen and oxygen poured into it and keeps
  the water it makes, which a container can draw off.
- **Radiator**, a cabled life support machine inside a module.
- **Orbital workshop kit**, a 5 x 5 module with two bunks, a workbench and a
  crate: the first module of a 1969 station.
- **Debris** strikes hull modules in orbit as meteorites do on Mars, leaving
  a breach to vacuum that a hull patch kit closes.
- All of it is gated on Orbital Flight.

## Starter stations

- **The launch complex office** (40 steel, Orbital Flight) is a project like
  the party train. Built within 3 tiles of a launch pad approved for an orbit
  region, from 1969, a party starts it and delivers 180 steel, 40 glass, 40
  copper and 60 electronics. One project per party. Members then fly up from
  the office; it refuses when orbit has no free lot, unless the party has
  already flown up.
- **The station** is founded by the first member to arrive: it claims a free
  lot (owner `station:<party>`) and builds the starter layout in the middle:
  a hub with arms and a keel. The hub holds the heater, scrubber and radiator
  in its corners, so with the hatches open it serves every arm one hop away,
  and its doorway tiles stay clear. The workshop arm holds a bench, the orbit
  console, the return capsule hatch and a crate with two pressure suits and
  helmets, two air tanks, two hull patch kits, a suit patch, two tethers,
  cable, two sorbent cartridges, six rations and three canteens. The airlock
  arm points south; outside its outer hatch a truss keel carries the cable
  spine, a cross boom with a solar wing at each end, a fuelled fuel cell (off,
  for the shade) and the reboost thruster at the aft end. Every piece of
  outside hardware stands on or beside the truss, so a suited crew member
  reaches it hand over hand without drifting.
- **In 1969** the hub is the workshop itself (the machines take its top row,
  the bench stands beside the core), quarters with two bunks dock east, the
  wings are fixed and the thruster holds three burns.
- **From 2013** the hub is a node module whose deck hatch is ready for a
  second deck, with the workshop east, a greenhouse west, quarters north and
  the airlock south. Tracking solar arrays replace the fixed wings, a
  radioisotope generator joins the keel, the thruster holds six burns and the
  crate adds a node module kit. The deliveries are the same.
- **The return capsule hatch** takes members home to their office, like a
  train berth. The station is the lots its party owns in the lot registry;
  members keep their party in orbit as they do in the rail yard. Later members
  arrive at the hatch; if no lot is free, they arrive at the orbit's arrival
  point. A free lot with debris in the way is set aside and the next nearest
  is tried.
- **The orbit console** (20 electronics, Orbital Flight) shows the owner, the
  orbital day and each module's pressure, temperature and breaches, and
  recovers lost drifters: anyone stuck at the map's edge is reeled in
  beside it after 10 seconds. A console on a station's lot only lets that
  party recover.
- **From 2026** the station launches two decks tall. A second node sits a
  storey above the hub with quarters west and storage east, over the hub's
  arms, its own heater,
  radiator and scrubber in the node's corners, and power from the deck below
  through a cable riser on both cores. Both deck hatches start open, so the
  decks share air. The crate adds a sector beacon.

## 2013 hardware

- **Tracking solar array** (25 electronics): 35 PU in orbital sunlight,
  nothing in the shade. Runs from 2013.
- **Radioisotope generator** (40 electronics): a steady 10 PU through
  sunlight and shade with nothing to feed. Runs from 2013.
- Both are gated on Orbital Flight.

## Moon gear

- **Sortie.** A crewed lander's tank holds its 300-unit flight plus a
  150-unit ascent reserve. Launched to the Moon or Mars with a full 450, the
  flight is a sortie (payload flag `sortie`): the landed lander keeps the
  ascent, and its crew strap in on its tile and lift off home to the
  mainland, spending it. Without the reserve the landed lander is a shelter
  only, as before. A capsule in orbit uses the same lift-off as its deorbit.
  A spent lander's deck goes back to regolith.
- **Lunar surface kit** (40 steel, Crewed Flight) flies in the hold and
  unpacks into two pressure suits and helmets, four air tanks, a suit patch,
  a rover battery, six rations and four canteens.

## Module pods and docking

- **Pods.** In orbit, using a module kit asks whether to unfold it where you
  stand or release it as a pod. A pod appears three tiles ahead of you and
  answers to your party. It has a 5 x 5 footprint (the module it becomes),
  which it checks itself: it keeps two tiles off the edge of its lot (unless
  the next lot is its party's too), out of other
  pods' footprints and off any hull or solid object.
- **RCS.** A pod moves one tile at a time on rocket propellant, up to 8 tiles
  per burn, steered from the pod itself or from an orbit console within 12
  tiles. Each tile costs one unit; a kit pod starts with 20 and the tank holds
  60. A pod that runs into something stops and its frame takes 25 damage; at
  0 its thrusters are wrecked until two steel sheets brace it. The hull it hit
  is unharmed, so pods are not battering rams. A burn in progress is never
  saved.
- **Docking.** Steer the pod until its centre is four tiles straight out from
  a module core, then hard dock it with a wrench (5 seconds). It unfolds in
  place: the shared wall's middle becomes a hatch, opening it equalises the
  two modules, and cable runs through it as on any module.
- **Folding back** (wrench on the core, 10 seconds) is the undock. Every
  hatch must be shut, nobody else may be inside, no cable may run through the
  module and no bunk in it may be someone's home. Machines, furniture, items
  and air go into the pod; the neighbour keeps the shared wall, sealed. A
  folded pod has an empty RCS tank and does not get new furniture when it
  docks again.
- **Parties.** On a station's lot only that station's party may steer, dock
  or fold. A released pod answers only to the party that released it.

## Decks

- **Node module kit** (70 steel, Orbital Flight): a module with a deck hatch
  in its floor, south-east of the core.
- **A new deck.** Open a node's deck hatch and use a node module kit on it.
  This unfolds a node a storey above or below at the same spot. Decks grow
  outward from the main deck, at most 3 above and 2 below, and only the
  station's party can build them.
- **Deck modules.** A module kit used on an upper or lower deck unfolds
  there, but only right over or under a module of the deck toward the main
  one, so a station's decks never reach past its main deck and nobody on a
  deck stands over open space. Airlocks belong on the main deck. A deck
  module folds back into a kit only when nothing rests on it.
- **The shaft.** Two nodes at the same spot on decks next to each other join through
  their deck hatches. People climb through while both are open, and the two
  modules share their air like modules behind an open side hatch. An open
  deck hatch with nothing beyond it is a breach.
- **Power** crosses decks with cable risers.
- **Folding** a node needs its deck hatch shut and no deck joined through it.
- The orbit console reports the modules on every deck of its station.

## Upkeep

- **Orbit decay.** The registry keeps each station's altitude in km, keyed
  by party. It starts at 400 and falls about 30 km an hour, only while the
  world has players, on the space hazard clock, down to 150 km at worst.
- **Bands.** Below 300 km the station is warned. Below 250 km drag heats
  every module 0.05 C a second and adds a 20% chance a minute of a debris
  strike. Below 200 km the station skims the atmosphere: 0.2 C a second and a
  50% chance a minute. Nothing is ever deleted, and the crew is told each
  time the station crosses a band.
- **Reboost thruster** (25 electronics, Orbital Flight): fill it with rocket
  propellant (tank 200). Each burn takes 20 units and climbs 20 km, up to
  420 km. Only the station's party can fire it. A starter station comes with
  one holding three burns.
- The orbit console shows the altitude and what it means.
- **Sorbent.** In orbit, each CO2 scrubber uses up its sorbent bed as it
  works (one percent per 10 kPa-tiles of CO2 removed, a little under three
  hours of steady scrubbing). An empty bed stops the scrubber. A sorbent
  cartridge (4 plastic, Life Support) refills it; a starter station's crate
  holds two. Ground, Moon and Mars habitats are unchanged.
- **Solar cell wear.** Wings and arrays in sunlight lose 3% output an hour,
  down to half. Two glass sheets replace the worst cells (25 points). Wear
  counts on the hazard clock, so nothing wears while the world is empty.

## Sectors

- **Sectors open in 2026** (age 9). A sector is the lot beside a station's
  lot, north, east, south or west. The station quota of 6 lots counts its
  first lot and its sectors together.
- **Sector beacon** (15 electronics, Orbital Flight): stand within 4 tiles
  of an edge of your party's lot that faces a free lot and use it. After a
  short setup it claims that lot and is used up. Outsiders, a full quota, a
  lot already taken and a running save refuse it.
- **One space.** A station's lots are one stretch of the level: people walk
  and cables run across the line, and modules and pods may stand across it.
  Modules and pods keep two tiles clear of any lot line that faces someone
  else's lot or open space nobody holds. Edge couplers are retired.

## Reusable launch

- **Reusable rocket** (120 electronics, Orbital Flight), from 2026 (age 9):
  a crew ship with eight seats and a ten-item hold on a booster. It fills
  and launches like the two-stage rocket and only flies to orbit.
- **The booster comes back.** After a launch it lands beside the pad with
  an empty tank and 20 points of wear (condition starts at 100). Below 20
  it will not fly. Each steel sheet used on it restores 4 points.
- **Eight seats home.** The crew ship arrives as a capsule that takes all
  eight crew home in one deorbit (the flight's `seats` field, checked on
  arrival).

## Wider network

- **Flights.** A rocket flies up to orbit from the mainland, the Moon or
  Mars. From a station's launch pad a crewed lander flies down to the Moon
  or Mars, and any craft flies home to the mainland.
- **Station transceiver** (20 electronics, researched like the relay): a long-range
  relay with its own dish, so a station needs no antenna on the hull. It
  keys, wears and repairs like any relay.

## Cargo freighter

- **Cargo freighter** (60 electronics, Orbital Flight), from 2013 (age 8):
  an uncrewed rocket with no seats and a 20-item hold that takes what a
  lander's hold takes. It burns 200 units of rocket propellant or methalox
  and is spent on launch.
- **Where it lands.** Whoever launches it sends it for their party. In
  orbit the crate lands beside the party's station hatch; on another world
  beside the party's launch complex office, else at the world's arrival
  point. A refused flight comes back where it left.
- **Fast freight.** The flight is one `freight` payload with the
  freighter's saved id, the party, where it left and the cargo. The
  transfer agent journals it like a character (`FAST_KINDS` in
  `tools/transfer_storage/region.py`), so it arrives in seconds. A reload
  replays a departure by deleting the freighter with that id and replays an
  arrival or return by unpacking the crate again (`transfer_bridge.replay`).

## Methane-oxygen fuel

- **Chemistry.** Carbon dioxide 1 and hydrogen 4 give methane 1; methane 1
  and oxygen 2 give methalox 3.
- **Methalox plant** (50 steel, Local Resources): a propellant plant that
  also needs CO2 for each piece of ice. Outside on Mars it draws it from
  the air; inside a habitat module it takes 1 unit of the module's CO2 per
  batch, so it helps the scrubber. In open orbit and on the Moon outside it
  has none.
- **Uses.** The reusable rocket and the freighter burn it. A tank holds one
  fuel at a time (`fuels` and `fuel_kind` on the crewed lander). On
  methalox the reusable booster wears 10 per flight instead of 20.

## Satellites

- **Launch.** A satellite launcher (50 electronics) takes one satellite and
  150 units of rocket propellant or methalox beside an approved pad. Nothing
  travels to another world: the satellite is recorded in the nearest ground
  station (25 electronics) within 7 tiles, which holds one of each kind.
- **Weather** (1969): the station reads the weather, the next season and
  the minutes until it (the `season_loop` durable timer), and storms
  starting or under way (`blizzard`, `heat`, `sandstorm` timers).
- **Comms** (1969): long-range relays within 7 tiles of the station need no
  antenna and wear half as fast (`satellite_comms_link` in `radio_relay.dm`).
- **Navigation** (2013): GPS receivers (5 electronics) in this world show
  their fix and steer to up to five saved waypoints.
- **Survey orbiter** (1969): flown from a pad pointed at the Moon or Mars
  with a mission console within 7 tiles, it reveals the whole survey map
  and marks up to six new flat landing sites.
- **Spy satellite** (1969, 35 electronics): the station's report lists what
  stands outdoors on its level: other parties' ground stations, launch pads,
  vehicles (the `vehicle_axes` list) and people not of the owner's party,
  counted per 16-tile square. Each list stops at six entries. Indoors and
  underground stay hidden. The imagery is live; nothing is saved.
- **Ownership and raids.** A ground station's satellites belong to the party
  that first launches to it (saved `owner`) and serve only that party: GPS
  fixes, reports and further launches. Another party can break in at its
  desk (30 s, any time, owners online are warned) to take the station over
  or cut one satellite's link. A cut satellite goes on the station's saved
  `lost` list; whoever holds the station reacquires it with 60 s at the desk. Comms stays by place: relays near the dish
  keep the link whoever owns it.

## Station visits

- **Docking port** (30 steel, Orbital Flight), from 2013 (age 8). It
  belongs to the station whose lot it stands on (`orbit_station_party`),
  so nothing about ownership is saved but the welcome mode and guest list
  (up to 10 parties).
- **Ferry.** From any port a player ferries (5 seconds) to another
  station's port that welcomes their party, landing on a free tile beside
  it, and home again to their own port or station hatch.
- **Parcels.** Anyone welcome may leave a held item as a parcel for the
  port's station; the owners may leave parcels for a guest party. Each
  party collects its own parcels there (20 at most per port).
- **Boarding raids.** A party may also force a docking (30 s, owners
  warned) at a port that does not welcome it, only while some of that
  station's owners are online (`crew_aboard`, the train raid rule). Raiders
  land beside the port and ferry home the normal way.
- Visitors keep every other party check: thrusters, pods, decks, sectors
  and consoles stay the owners'.

## Rocket berths

Val, 2026-11-23: every station has at least one docking port, rockets launch
to a station only while one of its ports is free, the crew choose the port,
and either side can bar it.

- **Berth.** A docking port fitted on an airlock's outer hatch has a berth:
  the open space beyond the hatch (`berth_turf()`, two tiles out). Starter
  stations get a docking airlock at the end of the east arm; station plans
  need a docking airlock (`P`, `station-plans.md`). Berths work from 1969;
  ferries, parcels and boarding raids still open in 2013.
- **Advertising.** The orbit world's shard status carries
  `docking_ports` (`orbit_docking_advertisements()`): each free berth's id,
  station party and name, who it welcomes and its guests, 24 at most. Other
  worlds clean it with `orbit_docking_clean_advertisements()`.
- **Launch.** A rocket or crew ship pointed at orbit offers the free berths
  that welcome the crew's party, and open orbit while a lot is free. A full
  orbit with a free berth still launches. The chosen port rides as the
  `port` payload field (whitelisted, orbit flights only); a berth no longer
  advertised refuses the launch.
- **Docking.** The capsule is built at the berth with its deck against the
  hatch, in the station's lot (no lot claimed). An open outer hatch onto
  a docked capsule's deck counts as sealed. A berth taken meanwhile sends the
  capsule to open orbit. Deorbiting spends the capsule and frees the berth.
- **Bars.** Standing beside the port, the station side may bar it from
  inside (nobody crosses the hatch from the berth) and the capsule side from
  outside (nobody crosses from the station). Saved on the port.

## Freight routes

- **Freight dispatcher** (20 electronics, Orbital Flight). A party member
  sets it up as a route for their party (saved `party`, `by`, `load`,
  `paused`). Each process tick it finds a freighter at a pad within 2 tiles,
  moves what the hold takes from closed crates within 1 tile into it, and
  once the hold carries `load` items with a full tank, calls
  `launch_freight(pad, null, party, by)` from a `waitfor = FALSE` proc.
- It waits (shown on examine) while the pad is closed, the world saves, or
  the destination is asleep: unlike a crew, a route never wakes a world.

## Asteroid mining

- On each hazard step with a roll, a station with fewer than two asteroids on
  its lots has a 4% chance per minute of one arriving on a clear orbit
  tile at least 4 tiles from the lot's edge (`orbit_asteroid_step` from
  `orbit_upkeep_step`); its crew is told.
- An untethered asteroid drifts on after 1800 hazard-clock seconds (saved
  `drift_left`); a safety tether used on it holds it for good.
- A pickaxe or jackhammer (3 s a swing) frees 1-3 lumps of iron (10-16),
  copper (4-8), water ice (6-10), silver (0-3) or gold (0-2) until it
  crumbles. Ore left is a saved list.

## Station defences

- **Hull armour plate** (15 steel). Used on a habitat core, up to three per
  module (saved `armour`). `barren_meteor_strike` asks
  `habitat_strike_blocked` first, so a plate soaks one debris strike in
  orbit or meteorite on Mars and the Moon.
- **Point-defence turret** (45 electronics, from 2013, cabled, 30 power).
  Stops 75% of strikes on modules within 7 tiles and adds 15 s per ready
  turret (two at most) to a forced docking at a port within 7 tiles.

## Zero-g manufacturing

- **Microgravity lab** (40 electronics, Orbital Flight). Works only in
  orbit, inside a sealed habitat module, cabled to power (20), and only
  while players are online. Feedstock (exact stack types, up to 200 each)
  and progress are plain saved numbers.
- One batch per 30 work ticks (about a minute):
  - semiconductor crystals: 6 glass + 1 copper -> 3 electronics;
  - protein crystals: 5 bruise packs -> 5 advanced bruise packs;
  - gem crystals: 20 coal -> 1 rough diamond.
- Changing programme resets the batch in progress, not the feedstock.

## Orbital refinery

- **Orbital refinery** (35 electronics, Orbital Flight), a subtype of the
  microgravity lab, so it has the same rules: orbit only, sealed module,
  cabled (30), players online. It takes no fuel.
- Ore up to 100 of each kind (exact stack types). One batch per 10 work
  ticks smelts up to 4 outputs of the first kind with enough ore: iron
  2 -> 1 steel sheet; copper, silver and gold 1 -> 1 ingot.
- Belts and arms feed it ore and take its metal (`factory_accepts`,
  `factory_insert`, `factory_offer`). Ice is refused: ice melters and
  electrolysers already take it.

## Orbital artillery

- **Orbital battery** (60 electronics, Orbital Flight). It works only on a
  station lot of the user's party (`orbit_station_party`) while cabled, and
  holds up to six **orbital shells** (15 steel each). A salvo fires three.
- The crew picks an awake ground world (peers in state UP, not orbit, the
  Rail Yard, TDM or raid worlds), how to aim, and X and Y. The strike goes to
  the local agent's [durable action queue](../tools/transfer_storage/README.md),
  and the coordinator hands it only to the region it names. Examining the
  battery shows whether the last salvo is queued, scheduled, rejected,
  expired, or unconfirmed.
- The target world polls `/orbit-actions/inbox` every 5 s, claims an action
  once, and aims it itself (`orbit_artillery_aim`):
  - **spotter**: a mark of the firing party within 3 tiles, painted with a
    **target designator** (10 electronics, a rangefinder subtype) in the last
    5 minutes, outdoors. 30 s warning, 1-tile scatter; battery cooldown 600 s.
  - **imagery**: a ground station on that world owned by the party holds a
    spy satellite and the spot is outdoors on its level. 60 s warning, 3-tile
    scatter; cooldown 1200 s.
  - anything else burns up and is logged.
- Everyone within 15 tiles is warned on arrival and again 10 s out; each
  shell is `explosion(T, 0, 1, 3, 4)`. Shells and cooldown are saved numbers;
  marks use world.time and are runtime only.

## Tests

`python3 tests/orbit_world/run.py --byond-bin <pinned bin> --output <empty directory>`
checks the lot registry, claims and quotas, lot geometry, the chart, the lot
pool, the sparse save kind, the durable profile, release, orbital flight
(rocket, capsule arrival, deorbit refusals and spending) and EVA (handholds,
push-off, drift across lot lines, catching hold, the map's edge, the tether's
pull, haul and clip) and station hardware (the
orbital day, solar and fuel cell output, module heat, radiators, the
workshop's furnishing and debris breaches) and starter stations (office
placement, era and delivery, full-orbit refusal, founding, power, supplies,
boarding, the hatch home and console recovery), Moon gear (the sortie
reserve and payload flag, lift-off and spending, the lunar kit) and module
pods (release, footprint, steps, rams, party checks, hard dock, fold refusals,
folding back and docking again, console steering) and decks (the node's
hatch, building a deck above, pairing, breaches, shared air, refusals,
console reports and risers) and upkeep (decay, the hazard clock, bands,
drag heating, floor and ceiling, the thruster and the console) and the 2013
layout (four sealed modules, tracking arrays, the isotope generator in sun
and shade, six burns, the node kit and the era gate).
