# Spilled water puddles

Puddles from emptied containers (`/obj/effect/flooding`) draw their water and
edges as their own overlays. They used to paint them onto the turf, which wiped
the turf's own edges and left water drawn on dry dirt after the puddle dried or
was scooped up.

```bash
python3 tests/spilled_water/run.py --byond-bin <BYOND bin> --output <fresh dir>
python3 tests/spilled_water/run.py --byond-bin <BYOND bin> --output <fresh dir> --control turf
```

The runner extracts the production puddle body (minus the bucket-scooping
`attackby`) and its two edge helpers into a closed 5x5 world with no drains.
Its 21 checks cover a lone puddle, neighbouring puddles sharing an edge,
two spills merging, and puddles drying beside each other. The turf keeps its
own overlay throughout. `--control turf` restores the old turf drawing and
must leave water on the dry tile.

The fixture records timer registrations and invokes the production callbacks
on demand. It checks the ten-minute delay, cancellation, rescheduling and
the drawn depth after each dry tick. The full-source
[floor drain probe](../floor_drains/README.md) exercises the game scheduler
and connected drains. Client rendering is outside this fixture.
