# Early helicopter and bow ramp

## Early helicopter

The aircraft hangar builds an early two-seat helicopter, like the 1943 Sikorsky R-4, with Powered Flight (`helicopter_r4.dm`; art from `tests/sprites/create_r4_helicopter.py`).

- **Controls:** it flies with the Huey's controls and instrument panel.
- **Airframe:** 3 by 5 sections in a 5x5 square. The pilot and passenger sit side by side.
- **Engine:** a gasoline aero engine under the rotor mast, with wheels under the cabin and the engine bay.
- **Climb:** it climbs at most one level a step, so at full collective the rotor droops.
- **Cost:** 30 aluminium, 20 steel, 8 glass, 10 cloth, 12 cable and 4 wheels.

## Bow ramp frame

A steel ship frame with a hinged ramp across its front, made from 8 steel with Mechanized Warfare (`ships/landing_ramp.dm`; art from `tests/sprites/create_landing_ramp.py`). Set it in the bow of a hand-built steel boat to make a landing craft.

- **Raised:** it is a 20mm steel wall.
- **Lowered:** people aboard walk straight off the bow.
- **Working it:** use the Raise or Lower Bow Ramp verb from beside it, aboard or ashore.
- **Jamming:** a ramp shot through to no health jams.
- **Beaching:** a boat with a bow ramp frame aboard runs her bow row one tile up onto a beach or other open ground going ahead, then stops. She cannot go further or turn until she backs off into the water again. A boat without one still stops where the water ends.
