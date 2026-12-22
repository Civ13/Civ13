# Cable grids across a world save/load

`python3 tests/cable_reload/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs Save_World, ClearMap and
Load_World on a 6x5x1 world. It lays a straight cable run with a generator at
one end and a vertical branch joined to it by a secured connector, then saves
the grid with its links already gone (as a live world came back after a load)
and checks that after load:

- each cable is joined to the cables at its ends again (`/obj/structure/cable/after_load`);
- the secured connector joins the two pieces on its tile again (`/obj/item/connector/after_load`);
- the generator rejoins its cable and its supply reaches the far end of the branch.

`--negative-control no-relink` skips relinking cable ends on load and must fail
on the straight run. `--negative-control no-junction-relink` stops the connector
collecting its tile's cables on load and must fail on the junction.

It then unlinks the grid again and checks that `relink_world_wiring()` (the
live repair, cable_shapes.dm) joins it back and carries supply.
`--stream` saves the levels in the stream format live worlds use (builds
`tools/savestream`; Linux needs gcc-multilib).
`--negative-control no-storey-attach` lets the repair attach a machine up on a
storey to the ground cable of its tile and must fail on that check.

The same save holds a tank turret, two machine gun seats (one with its gun
taken) and a motorcycle. After the load each must have its seats, guns, engine
and controls once and linked, and the engine must have its full power.
`--negative-control second-seats` lets the turret build its seats during a load
again and must fail on the seat count.
