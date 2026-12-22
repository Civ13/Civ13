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
