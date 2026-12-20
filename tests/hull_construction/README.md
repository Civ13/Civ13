# Hull construction

`python3 tests/hull_construction/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x8
vacuum world with room compartments on. It checks
`code/modules/hull_construction/hull_construction.dm` stage by stage:

- a gap in a hull breaches the room; a lattice over it is a handhold;
- steel on the lattice lays plating; steel on plating raises one girder;
- the girder still lets air out; plating it into a wall closes the room;
- the panel bolts loosen; rods reinforce the wall; prying the cut cover off
  leaves a plain hull wall and its rods;
- cutting the panels leaves the girder and breaches the room again; the girder
  comes apart and the plating pries up into bare lattice over vacuum.

The probe calls the stage procs directly; the tool and timing glue in each
`attackby` needs a player. `--negative-control sealing-girder` makes girders
airtight and must fail on the girder check. `--negative-control
no-reinforcement` leaves rods doing nothing and must fail on the reinforcement
check.
