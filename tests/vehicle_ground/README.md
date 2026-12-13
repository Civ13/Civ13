# Vehicle ground probe

Native probe for land vehicles under building storeys and on hills
(`code/modules/1713/machinery/modular_vehicles/vehicle_ground.dm`).

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_ground/probe.dm 300

It checks that a car drives on under a building's upper floor without crushing
the floor, its wall, a table or an item up there or running over a person on
it, that a floor over a parked car does not ride away with it, and that a table
on the ground still stops it. With probe terrain heights it checks that a climb
is slower than the flat and slower still with a heavy load, that downhill is a
little quicker but never runs away, that a three-level bank stops a wheeled
car, and that a heavily loaded car can't pull up a two-level grade while the
same car lightly loaded can.
