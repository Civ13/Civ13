# Click-to-move routing

Headless probe for `code/modules/1713/click_route.dm`, the Ctrl+click route
players walk and agent characters follow with the `walk_to` queue action. The
planner must go round walls without cutting corners, go round a burning
campfire and stop beside it, prefer dry ground over wading when the way round
is short, never plan through deep water, stop next to a goal it cannot stand
on, and refuse far or sealed goals with a reason. It
walks through a shut door, but never a barred one or a shut window, and goes
round a hunting beast in sight. A route must arrive tile by tile, stop when the
walker is hurt or a hostile animal comes close, go on all the same when it is a
flight, and let go of the held movement keys when cancelled.

```
bash scripts/cloud_byond_setup.sh   # once, installs the pinned compiler
python3 tests/ecology_spawning/run_linux.py . tests/click_route/probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/click_route/page_probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/click_route/hands_probe.dm
```

`page_probe.dm` walks somebody who plays from the browser page, with no game
client: a click on far ground, Ctrl+click and "Walk here" follow the route at the
pace of a held key, a held key takes over, and a click that uses what is in hand
stays a click.

`hands_probe.dm` clicks for the same player on what the character wears and holds: a click uses
what is in hand on a worn thing, an empty hand opens a bag and takes gloves off, Shift+click
examines, a drag moves a thing to the other hand, and the Worn tab names the thing, the hand and
the slot these inputs need. Drags take a thing out of a shut bag that the Bag tab shows, but not out of somebody
else's, mark out a wall from tile to tile and take a cable to a machine.
