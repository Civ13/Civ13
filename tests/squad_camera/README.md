# Squad camera

The picture-in-picture helmet camera inset (`code/modules/1713/squad_camera.dm`).

```
python3 tests/squad_camera/test_sources.py
python3 tests/cm_ports/run.py --byond-bin <pinned bin>
```

`test_sources.py` checks the wiring offline and that the sprite sheets match
`tests/sprites/create_squad_camera.py`. The behaviour is checked natively in
the CM-SS13 ports fixture (`tests/cm_ports/probe.dm`, `squad_camera_checks`):
who is listed and in what order, what the picture copies and what it leaves
out (behind walls, roofs, beyond nine by seven tiles), shading of dark tiles,
stepping through cameras, static with nobody to watch and the ways the inset
closes. A real client is not covered there: how Dream Seeker draws the inset
(the clipping, the half scale and the label's font) is unverified natively.

## Showcase video

```
python3 tests/squad_camera/showcase.py --devtools <byond-devtools checkout> --out <folder>
```

Stages a small scene headless (`showcase_probe.dm`), writes one character-view
dump per tenth of a second and renders them with byond-devtools' in-game
renderer into `squad-camera-showcase.mp4` and a contact sheet. It needs a
byond-devtools checkout whose renderer composes KEEP_TOGETHER insets and
writes maptext. The fixture has no client, so the rest of the HUD is absent.
