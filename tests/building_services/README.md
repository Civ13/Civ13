# Building services probe

Native probe for cables and pipes through walls
(`code/game/objects/building_services.dm`).

    python3 tests/ecology_spawning/run_linux.py . tests/building_services/probe.dm 300

It checks that nothing goes into a wall before a chase is cut, that a chisel
does not cut stone, that a coil feeds one straight cable through a chased wall
and it joins the cables on both sides, that a pipe slides into the wall next to
its neighbours, which pipe pieces fit, and that a breaking wall snaps the cable
and bursts the pipe inside while cables outside survive.

The probe world has two levels for floor sleeves. It checks that pipes on two
levels join only through a pair of sleeves, that factory pipes join both ways,
that aqueduct water and drain waste fall through a sleeve but never climb one,
and that taking a sleeve away parts the pipes again.

Storeys: factory pipes, water pipes, taps and fountains on a storey join only
their own storey; a sleeve pair joins two storeys (factory pipes both ways,
water down, and up only as high as the water stands); a stone cistern takes
water from pumped pipes and, holding water up on a storey, feeds the pipes
beside it and the floors below through sleeves, paying for what it fills. A
built storey wall takes a chase from someone standing on its storey; the cable
and pipe in it stay on that storey, join only that storey's runs, and are lost
when the wall comes down, while a ground wall on the same tile keeps to its own.

Fishing from the building plan (`code/modules/multiz/storey_plan_fish.dm`):
a wall is found for fishing and open floor is not; with no chisel or pickaxe
carried nothing happens; with one carried the chase is cut and a cable is fed
through between the cable beside the wall and a wall outlet on the other side,
a lead is laid under the outlet from the same coil, the outlet is fixed down
and fed only when a wrench is carried, a second cable does not fit, a wall out
of reach is refused, and a pipe beside a wall is worked into it and shows on
the plan's SERVICES rows as "p".
