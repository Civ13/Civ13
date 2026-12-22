# Boarding Operatives

`python3 tests/station_operatives/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a small
station in open space with a station shuttle. It checks
`code/modules/station_operatives/`:

- raiders come only against nine crew or more, three to five of them; a raid
  nobody joins, or one person joins, leaves no boat, team or tile behind;
- the boat finds a place for each room and side she can reach, and none across
  the shuttle's dock or lane; she is a sealed cabin with air, flies there with
  the raiders aboard, latches on with a hatch against the hull, never enters the
  shuttle's lane, and keeps her hatches shut on the way;
- the traffic console shows her only near the station, with no name;
- a blast further off leaves a hull wall standing and a charge on it opens it;
- the spare arming key lies in the safe in the Captain's Office and not in the
  one next door; the safe opens to a stethoscope or its combination and to
  nothing else, and spinning the dial locks it;
- cutting the hull joins the room to the boat with no air lost, and the hole
  vents the room when she casts off;
- the charge clamps down only beside the reactor core, needs the arming key,
  counts down, stops for the key or for a crowbar and wirecutters, and can be
  spliced and wired round its lock for a longer countdown;
- an armed charge keeps the shift open when the escape shuttle leaves; the
  blast goes off once though somebody dies in it, destroys the reactor, leaves
  open space and not earth, and ends the shift with the raid in the report;
- the boat comes apart again with nothing left of her.

Work on the charge takes a tenth of its real time in the probe; the real times
are checked.

Negative controls: `lone-raider` (one person is enough), `across-the-lane` (the
shuttle's lane is not kept clear), `clamps-anywhere` (the charge clamps down
away from the reactor), `shuttle-ends-it` (the shuttle ends the shift with the
charge still armed) and `blast-twice` (a blast stays queued while it goes off)
must each fail their own check.
