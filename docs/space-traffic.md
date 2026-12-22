# Space traffic control

Code: `code/modules/space_traffic/`. It works in the orbit region and on round
maps whose open space surrounds a station (`open_space_eva()`), with the
radar station, the scope and the control tower console that already serve
aircraft (`docs/radar-station.md`).

| File | What it holds |
| --- | --- |
| `traffic_contacts.dm` | what a radar or a console asks of anything that flies, and the list of craft in open space |
| `traffic_radio.dm` | a console's call to a craft and her pilot's answers, for aircraft and spacecraft alike |
| `spacecraft_transponder.dm` | the transponder box on an orbital helm or a module pod; the station shuttle's own set |
| `space_tower.dm` | the console's calls in space and which craft holds which port |
| `docking_beacon.dm` | the docking beacon, the corridor, the needles, the ports' short names |
| `dock_autopilot.dm` | the autopilot that flies a corridor: line up, approach, latch, back off, hold, depart |
| `spacecraft_autodock.dm` | that autopilot for a ship with an orbital helm |
| `space_freighter.dm` | that autopilot for the uncrewed freighter, and who sends one |
| `space_traffic_page.dm` | the TRAFFIC page of a helm or a pod, with its collision warnings |

## Transponders and radar

An aircraft transponder used on an orbital helm or a module pod fits it; a
screwdriver takes it out. Its switch is on the TRAFFIC page and in the helm's
menu. A craft with it on shows her name, type, range and closing speed on the
scope, the console and other craft's TRAFFIC pages. Any other craft is a bare
blip. Freighters and the station shuttle have a set that is always on.

The array sees 160 tiles in orbit and 100 on a round map. Range and closing
speed come from the radar's own track of the contact. A ship crossing the
region stands where her token is on the orbit chart.

Another kind of craft joins with `space_traffic_register(S)` and leaves with
`space_traffic_unregister(S)`. Without a `transponder()` of its own it is a bare
blip.

## The traffic console

The control tower console on a station links the station's own radars. Its
calls in space are fixed: use this port, cleared to dock, hold, wave off, slow
down, cleared to depart, say intentions, keep clear. A port is given to one craft at a time,
and a taken port to none. The craft's TRAFFIC page shows the call and answers
wilco, unable or say again; her pilot can also ask to dock or to leave.

A craft on her autopilot does as she is told by the station she lies off or is
bound for; a console of another station only asks. A freighter answers by herself.
A port is given back when the craft docks there or leaves the picture.
A call binds nobody who flies by hand. A hold ends after five minutes, and
orders stand only while the console runs.

## The corridor

A docking beacon (`/obj/structure/ils/docking_beacon`) on a powered cable
within four tiles of a docking port, on its storey, lights a corridor 24 tiles
long straight out of the port. `approach_guidance()` gives anything that flies
in:

- `cross`: tiles off the centre line, to the right as she comes in;
- `along`: tiles out from the tile her hatch docks on;
- `closing`, with the safe `limit` there: 2 m/s beyond 10 m, 1 m/s from there to
  3 m, then 0.5 m/s;
- `in`, `off` and `fast`: inside the corridor, outside it, too fast.

The docking view and the DOCK page draw them as a centre-line needle and a
closing-speed gauge, and warn when she is off the line or too fast.

## The autopilot

`/datum/dock_autopilot` finds a clear way to the corridor (a search over a
grid read once), joins the centre line, comes in at the safe speed, latches,
and leaves the same way. Before each tile she looks again. She breaks off and
backs out along the line when the port is taken, shut or dark, when something
stands in the next four tiles, when she closes faster than the corridor
allows, or when traffic control waves her off. Any order from the pilot ends it.

From the helm's menu a ship can also fly to a station on the chart and dock
there. A ship needs a lit beacon; module pods dock to module cores and have no
autopilot.

A new kind of craft makes a subtype and fills in `hatch_at()`, `hull()`,
`tile_blocked()`, `step_craft()` and, where it applies, `latch()`, `unlatch()`,
`port_refusal()`, `docked()`, `departed()` and `broke_off()`.

## Freighters

`/obj/structure/space_freighter`, five tiles by three, flies in to a free port,
unloads, and leaves the way she came. Without a lit beacon she comes in at
1 m/s at most.

- **In orbit** cargo for a station with a free docking port on its main deck
  comes this way when a player is within 40 tiles of the port. The crate goes
  in through the hatch.
- **On a round map** the freighter the cargo desk calls comes into sight a
  minute before she is due and docks near the cargo pads. The pads are worked
  when she docks.

The cargo never depends on her. With no free port, nobody near, or after four
minutes kept out, it arrives as it did before; the round map's pads are worked
90 seconds after she was due at the latest. A freighter saved in flight
delivers her crate after the load. She waits for people in her way and keeps
out of the station shuttle's lane (`lane_box()`).

## Cost and saves

A radar sweeps every five seconds while it is on. An autopilot runs one timer
while it flies. Pages are read only while someone looks at them. Saved: the
transponder box and its switch, the beacon, and a freighter with her cargo.
Calls, orders, tracks and a running autopilot are not.

Tests: `tests/space_traffic/`.
