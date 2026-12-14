# Idle fixture wake

Showers and bathtubs, cooking pots and field kitchens, IV drips and the
punishment frames (noose, gallows, cross, pillory, execution post) join the
object loop only while they have work: running, boiling or lit, attached, or
holding someone. Each leaves the loop through a `PROCESS_KILL` gate in
`process_interval` and comes back through its wake proc (`shower_wake`,
`pot_wake`, `iv_drip_wake`, `punishment_wake`), which state changes and
`after_load` call. Operating tables no longer tick at all.

- `python3 -B -m unittest discover -s tests/idle_fixture_wake`
- `python3 tests/ecology_spawning/run_linux.py . tests/idle_fixture_wake/probe.dm 120`
  checks in a running world that new fixtures start off the loop, wake on use,
  and leave once idle, and that a lit field kitchen still burns out.
