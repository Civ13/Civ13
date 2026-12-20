# Dream Seeker glide probe

Small worlds that show how Dream Seeker 516.1688 draws free-movement pulses.
They are not compiled by CI; run them by hand on Windows.

- `glidetest_legacy.dme` / `glidetest_pixel.dme`: a fixed camera watching three
  movers under each `world.movement_mode`. Red moves 2px per tick with step
  offsets (free movement), green adds an animated `pixel_w` counter-offset,
  blue takes ordinary tile steps with `glide_size` 8.
- `camtest_*.dme`: the player's own mob walks with free-movement pulses
  (16 x 2px per 13 ticks) and the camera follows it. `camtest_raw` is plain
  pulses, `camtest_smooth` is `human_subtile_smooth_pulse` as shipped,
  `camtest_pixel` is `PIXEL_MOVEMENT_MODE` with `glide_size` set to the pace,
  and `camtest_smooth3/4/5` are rejected variants.

Run: compile with `dm.exe`, start `dreamdaemon.exe <name>.dmb 5191 -trusted`,
connect `dreamseeker.exe byond://127.0.0.1:5191`, size the map to 800x600 and
record the "glidetest" window with
`ffmpeg -f gdigrab -framerate 100 -draw_mouse 0 -i "title=glidetest" -t 5 -c:v libx264rgb -crf 0 -preset ultrafast out.mkv`.
`python3 analyse_camera.py out.mkv` and `python3 frame_motion.py out.mkv`
measure the camera from the checkerboard and the red mob.

Results (2026-11-11, 800x600 client, ~70 fps capture):

| world | new frames/s | 50 Hz frames with no camera motion |
| --- | --- | --- |
| camtest_raw | 25 | 52% |
| camtest_pixel | 25 | 52% |
| camtest_smooth (shipped) | 44-45 | 26-27% |
| camtest_smooth3 (zero-time chain) | 50 | 52% |
| camtest_smooth4 (relative) | 53-55 | 54% |

In legacy mode an atom with a step offset is never glided, and
`PIXEL_MOVEMENT_MODE` did not glide the camera either. Setting the offset and
animating it back with `ANIMATION_PARALLEL` is the only variant that moved the
camera between ticks; the mob stays locked to the camera. It still shows an
occasional 2-4px catch-up when an update reaches the client early or late.

## The real game

`walk_client_check.py` runs the same measure in the real game: it builds a
temporary copy of `civ13.dme` with `walk_client_probe.dm`, starts the daemon on
a free loopback port in a fresh folder, connects one Dream Seeker client through
`tests/probe_support/client_desktop.py` and holds each arrow key for five
seconds at walk and at run on a staged checkerboard, with the body painted
magenta. ffmpeg grabs the client window by handle, so the client runs in
`visible` mode (offscreen PrintWindow reached only about 15 fps).

```
py -3 -I tests/human_subtile/glide_probe/walk_client_check.py --byond-bin "C:/Program Files (x86)/BYOND/bin" --output <fresh folder>
```

`--clips` picks what to record: `walk`, `run`, `camtest` (static and animated
camera offsets while standing), `camtest2` (an animated camera offset across a
step), and `hop<kind>[-modifier]` (a mover steps one tile every 8 ticks next to
a still camera; kinds `obj`, `mob`, `human`). `hop_series.py <run>/series.json`
reports how each hop step was drawn; `walk_reanalyse.py <run>` re-measures the
lossless clips of an earlier run.

Results (2026-12-20, BYOND 516.1693, 1024x768 window, 70-75 fps capture, 4
directions each; the body swing is its largest distance from where it stood):

| build | new frames/s | 50 Hz frames with no camera motion | body swing |
| --- | --- | --- | --- |
| smooth draw off | 24-25 | 50-51% | under 1.5px |
| smooth draw on, before the fix | 53-57 | 50-54% | 20-27px walking, 41-42px running |
| smooth draw on, fixed | 51-58 | 8-21% | 1.8-4.9px |

Before the fix the camera never moved between ticks: `animate()` sets the end
values on the server at once, so the camera read the body's `pixel_w` as 0 and
animated from 0 to 0 while the body animated. Parallel sequences, started every
pulse, also drew the body several pixels off the camera; one sequence each
(replaced by the next pulse) keeps them together.

Gliding of whole-tile steps: on 516.1693 no tile step glided, whatever its
`glide_size` (1 or 4). A plain `/obj`, a plain `/mob` and a clientless human in
the game all crossed a tile in about 0.05 s and then held, and so did the blue
mover of `glidetest_legacy.dme` (also at `client.fps` 25 and at world fps 10).
The LOS presenter, the watcher's step offsets and its smoothing glide made no
difference, so the hop is not caused by Civ13's movement code.

Agent walkers: clips `agent-<walk|run>-<fixed|follow|followold|anchor>` walk a clientless human
8 tiles with `agent_walk_step` in each direction, watched from a still camera on
a turf (`fixed`) or with `client.eye` on the walker (`follow`);
`agent_series.py <run>/series.json` reports them. With the tile slide the walker
glides (frames with no motion while walking: 10-18%, running 8-18%; largest
frame jump 6px walking, 7-13px running). The first step used to jump about 24px
back for one tick: Dream Seeker applies an `animate_movement` change a tick
late, so `NO_STEPS` set with that step still let the engine tween it under the
-32px offset. The agent's character spawn now sets it. A following camera moves
whole tiles (it follows the walker's turf, not its pixel offset), so the walker
swings 36-38px on screen each step.

Following camera (2026-12-20, 516.1693, two runs of 4 directions each).
`follow` is `client.eye` on the walker with its camera slide redrawn every
tick (`human_tile_follow_resync`), `followold` the one-shot client-offset
slide per step it replaced, `anchor` the eye on an invisible helper moved
every tick by step offsets. A stall is a drift of the walker over 10 px from
the screen centre, summed over the 4 directions.

| mode | walker swing | camera still at 50 Hz | camera backward frames | stalls |
| --- | --- | --- | --- | --- |
| walk follow | 3.2-5.4px | 17-23% | 0 | 0 |
| walk followold | 12.0-31.6px | 21-45% | 8-10 | 6-9 |
| walk anchor | 4.3-7.6px | 50-57% | 0 | 0 |
| run follow | 5.4-8.7px | 13-24% | 1-4 | 0 |
| run followold | 2.7-29.3px | 10-35% | 6 | 4-7 |
| run anchor | 7.7-11.0px | 49-52% | 0 | 0 (peaks 10.3-11px) |

Dream Seeker drops the client-offset animation on some steps of a camera that
follows another body; with one animation per step that step's camera jumped
the tile. Redrawing the remaining slide each tick (each animate still runs to
the slide's end) lets the next tick recover a dropped one. Chaining short
one-tick animations instead was worse: more were dropped, several in a row.
The anchor never drops but moves only on server ticks (25 Hz), so the camera
stair-steps.

