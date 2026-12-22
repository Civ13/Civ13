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
on the way. It takes about a minute. Two live lands and the menus are not covered.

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
