# Boarding Operatives (`code/modules/station_operatives/`)

Two to five raiders come in a boat of their own to blow up the station's
reactor. They are a station threat (`station_crew/station_threats.dm`) built on
the antagonist framework, and end the shift through `station_shift/`.

- Threat: `/datum/station_threat/operatives`, weight 2, from nine crew up: with
  three raiders taken from the crew itself, two are still left for each.
  `operative_count_for(crew)` is three, one more for every five crew above
  nine, five at most. `begin()` offers the role and calls
  `operatives_start(people)`, which needs two people and makes the boat before
  it touches anybody, so a raid that fails leaves nothing behind.
- Roles: `/datum/team/operatives` (`operative_team()`) holds the two shared
  objectives, `scuttle_station` and `raiders_away`; `recruit(H)` dresses a body
  and gives it `/datum/antagonist/operative`, the first one leading. The raid
  counts as won when the station is lost, whoever gets away. The team's block in the
  end of shift report names every raider. An admin's raider from the
  antagonists panel starts aboard the boat with a new body, and a boat is built
  when there is none; Extended refuses.
- Boat (`raider_boat.dm`): `raider_boat_launch(z)` lays her plan
  (`raider_boat_plan()`, one character a tile) as a turf body
  (`craft/turf_body.dm`) at the edge of open space. The map carries nothing of
  her. `raider_boat_places(z)` reads the map for hull she can reach in a
  straight line from the north or south edge with a room behind it, one place
  for each room and side (clear floor behind the wall first, else a loose
  crate), and drops every column within three tiles of the station shuttle's
  dock and lane. The current station has five, all on her south side: solar
  arrays, overhanging decks and the shuttle's lane close the others.
  `fly_to(place)`, `lie_off()` and `status()` are what the flight console uses.
  Something solid in her way holds her for fifteen seconds, then she turns back;
  people are shoved or crushed.
- `craft/turf_body_way.dm` holds what she shares with the station shuttle:
  shoving people out of the way and keeping the cabin's air across a move.
- Contact: `raider_boat.tiles_off()` is null until she is within sixteen tiles
  of the hull. The traffic console then shows a bare blip on a scope of the
  whole station (`station_traffic/station_contacts.dm`) and nothing else warns
  the crew. A radar elsewhere can register her flight console
  (`raider_boat().helm()`) as a craft with no transponder.
- Arming key (`arming_key.dm`): a map with `arming_keys()` gives the joining
  Captain one and puts a spare in the safe in the Captain's Office when the
  shift starts. The Captain is told the combination; anyone else can listen for
  it with a stethoscope in 45 seconds, where any other safe takes five minutes
  (`structures/safe.dm`).
  `arming_key_whereabouts()` tells the raiders. The key is also on the
  traitors' steal list.
- Charge (`scuttling_charge.dm`): loose, clamped (`anchored`, only beside a
  reactor core or where it stood), armed. The key arms it for 4:30 and stops
  it. Without the key a crowbar opens the cover, wirecutters cut the circuit
  and cable splices it, or wires round the lock for a countdown of 9:00.
  Arming again restarts the whole countdown.
- End: `go_off()` sets off `explosion()` on the charge's own storey and four
  seconds later `scuttling_charge_aftermath()` calls the shift's
  `finish(heading, text)`. An armed charge keeps the shift open when the escape
  shuttle leaves; stopping it then ends the shift. `raider_boat_escapees()`
  counts anyone alive aboard the boat, cast off, as escaped.
- The reactor beside the charge is destroyed outright; `explosion()` does the
  rest. A blast leaves the explosion queue before it goes off
  (`code/processes/explosion.dm`): a death in it sleeps, and the scheduler then
  runs the process again, which used to set the whole blast off twice.
- Cost on the real station (`native_probe.py --operatives`): 0.3 to 0.45 s to
  lay the boat, 16 to 20 ms a tile flown (58 ms at most), and 0.9 to 1.2 s of
  work for the blast, once, at the end of the shift. Two thirds of that is the
  power grid, which every cut cable finds again (`rebuild_supply()`).
- Hull walls: `/turf/wall/sub_bulkhead/hull/ex_act()`
  (`hull_construction/hull_construction.dm`) lets explosives open them, one
  charge for a plain wall and two for a reinforced one. Bulkheads never fell to
  a blast before.
- Blasts in open space: `destroyed_turf_type()` (`multiz/explosion_remains.dm`)
  now leaves open space on a map with `open_space_eva()`. Before, a destroyed
  Deck 1 floor became earth.

Tests: `tests/station_operatives/run.py` (focused, in CI) and
`tests/station_crew/native_probe.py --operatives` (the real station).
Sprites: `tests/sprites/create_scuttling_charge.py`.
