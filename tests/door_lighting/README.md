# Door and doorway lighting

Run the offline door tests with `python3 tests/door_lighting/test_door_lighting.py`.

Run the wall-frame construction probe with the pinned BYOND tools in an
isolated Cloud environment.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/door_lighting/wallframe_probe.dm 180
```

The probe builds all three bamboo and oriental doorway recipes through the
normal material and menu handlers. It checks the recipe costs, the tile's
opacity cache, and light reaching a shared corner. A solid wall and a doorway
with a separate opaque object still block light. The probe measures lighting
state inside BYOND without inspecting rendered pixels.
