# Tow lines between vehicles

`probe.dm` is a native probe for `code/modules/craft/vehicle_tow.dm`: two
premade cars in line, the hitch and its refusals, the towed car rolling and
turning where the tug did, the tug pulling both weights, a blocked tow paying
out and snapping, no reversing with a line out, casting off with the rope
returned, and a destroyed car letting go. A truck then tows a light plane on
the ground: the plane rolls after it, cannot take off while hitched, and a plane
in the air cannot take a tow line.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_tow/probe.dm 300

It expects `"failures": 0`. The probe calls the rope's timed action directly
and verifies that a replacement tug stays free and the rope remains in hand.
It then starts a fresh action and hitches the replacement on purpose. No
client connects. Casting off is exercised through `part()`.

Drawbar (`tow_drawbar_checks`): a rigid hitch keeps its gap for saves; the rig rolls; it will not back up in second gear but does in the lowest, pushing the trailer with the gap holding; a blocked trailer holds the tug; uncoupling clears the gap; a saved gap couples again on load unless the trailer has moved; cast off drops the drawbar.

Fuel and power lines (`tow_lines_checks`): lines along a drawbar join two vehicles; a fuel transfer pump on the tug draws from a drum on the tanker; batteries even out; a saved coupling comes back with its lines; cast off drops them.
