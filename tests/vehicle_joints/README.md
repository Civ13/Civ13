# Vehicle joints

`probe.dm` is a native probe for wave 6 of the Space Engineers-style vehicle
plan (`vehicle_joints.dm`). It builds a 3 by 3 car with a closed back, fits a
ramp hinge to its rear row and checks that something solid behind or a moving
vehicle keeps the ramp up, while a building's upper floor over it neither blocks
the ramp nor moves with it; that lowering moves the whole rear row out a tile
with the hinge and everything standing on it, opens the back wall and holds the
car still; that raising puts everything back and shuts the wall; that the hinge
works as a part group; that a ramp saved lowered still holds the car after
a load; and that an extending gangway runs its frame out 1 to 3 tiles with a
deck behind it, stops at a post, takes up deck it no longer needs and leaves
none when drawn in; and that a crane turntable's outriggers need room on both sides, hold the car still while down, and let a vehicle crane swing loads aboard, down beside the car or onto another stopped vehicle (not a moving one).

```
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <byond bin> -Probe tests/vehicle_joints/probe.dm
```
