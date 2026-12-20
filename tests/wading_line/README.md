# Wading line

Headless probe for the water line slide in
`code/game/mob/living/carbon/human/water_line_slide.dm`. A person who stepped
out of water got their legs back in one frame, on the next Life tick; now the
line moves over the step's glide.

```
bash scripts/cloud_byond_setup.sh   # once, installs the pinned compiler
python3 tests/ecology_spawning/run_linux.py . tests/wading_line/probe.dm
```

It checks, with real steps (`step()`, not `forceMove`):

- dry ground into the shallows: the mask is set on the step, and one filter on
  the mob runs from under the feet to the water's depth;
- shallows to deeper water and back: the deeper mask moves between the two lines;
- out of the water: the line runs from the depth to under the feet, the tile
  stays clickable meanwhile, and afterwards there is no filter and
  `mouse_opacity` is 1 again;
- a redraw part way keeps the line where it has got to, and turning back part
  way carries on from there;
- without a step (a teleport, a Life tick), lying down or drowning, the mask
  changes at once as before.

Exit status 0 means no failures and no runtime errors. The water mask's click
area has its own probe in `tests/swimmer_click/`.

Not established: what a client draws. The probe reads the slide's offsets and
the filter's end value; the moving line itself needs a connected client.
