# Away members who carry freight abroad

```sh
python3 tests/faction_away_travel/test_source.py
python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/probe.dm 130
python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/hands_probe.dm
```

One world plays both lands by changing its region id, and a stand-in transfer
agent keeps the real travel record of each crossing. The probe covers the
officer's order, the player's Travel choice, who may be sent, the walk around a
wall and over the border, a player who joins on the way, delivery, the receipt
and deposit, the way to bed, and Travel turned off
on the way. It takes about a minute. The menus are not covered; two
lands that run at once are (below).

`hands_probe.dm` covers full hands and pockets, a locked door on the only way, and
a land that cannot take a trip. It takes about fifteen seconds.

## By truck

Each plays one part of a trip with a truck built from a sheet, on top of
`truck_fixture.dm`, and takes 20 to 45 seconds.

- `truck_probe.dm`: the key, the fuel, loading and the drive over the border; the
  hold comes through with its padlock and contents.
- `truck_far_probe.dm`: the drive to the far depot, both deliveries and the drive back.
- `truck_home_probe.dm`: the receipts, parking and the key.
- `truck_stuck_probe.dm`: a truck that cannot go on, and the rest of the trip on foot.

## Between two running lands

```sh
python3 tests/faction_away_travel/two_lands.py
```

Two DreamDaemon worlds run side by side, each with its own transfer agent, and the
group's coordinator between them (`two_lands_probe.dm`). A member drives a truck out of
one world into the other, hands two bales in, drives home and settles the receipts. The
bridge, the region directory, the vehicle lock hand-over and the shared player records
are the real ones. HTTP to the agent goes through files, since rust_g has no Linux
library here, and the worlds report saves without writing one. It takes about two and a
half minutes.

A truck or plane with a key only leaves a land once the group's operator has done the
one-time lock import in `docs/vehicle-crossing-audit.md`; the test does it at the start.

## By ship

```sh
python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/ship_probe.dm 300
```

`ship_probe.dm` plays a whole trip with a decked sailing boat in about three
minutes: the order at the mooring post, two bales carried over her side, the way
out from a straight quay, North America to the Atlantic to Europe, both deliveries,
the way home, the receipts and the pay. The ship is moved by the probe, since the
scheduler does not run there. The crew's rest after a landfall is skipped.

## By plane

```sh
python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/plane_probe.dm 300
python3 tests/ecology_spawning/run_linux.py . tests/faction_away_travel/plane_far_probe.dm 300
```

Two halves of a trip with a hangar-built plane and two bales, on the shared
`plane_fixture.dm`:

- `plane_probe.dm`: the order, fuel and loading, the taxi to the runway, take-off
  and the autopilot over the border and down on the runway there.
- `plane_far_probe.dm`: both deliveries, the flight home, the receipts and the key.
