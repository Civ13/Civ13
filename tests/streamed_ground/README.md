# Streamed ground

Native probe for [streamed ground](../../docs/streamed-ground.md) on the full game source.

    python3 tests/streamed_ground/run.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir

This compiles the game with `open_country.dmm` and `probe.dm` and runs these parts side by side on a 2048 x 2048 map:

| Part | Checks |
| --- | --- |
| `untouched` | ground loads around a visitor, unloads after them, comes back the same and writes nothing |
| `changed` | walls, things and stacks people changed come back; plain ground is not written |
| `kept` | laid floors, things that go on changing, ground under people and with a vehicle part on it at a restart, a disk that refuses, an arrival on half-made ground and another map's record |
| `person` | a square with a person on it stays |
| `light` | lamps shine across squares, players can see the light, and nothing is left behind |
| `homes` | a home loads while someone who lives there is online; warm ground stays longer |
| `loot` | an emptied container fills again after the map's number of days, and what stops it |
| `safehouse` | the Safehouse display: claiming, asking in, leaving, giving up, and what outsiders read |

By name, with `--part`: `weigh` (bytes per tile), `profile`, `travel` (simulated players, `--params "people=100&seconds=60"`)
and `client_view` (needs a Dream Seeker client; stops at each `want_<name>` file until there is a `got_<name>` file).
`--width 19968 --height 16128` runs any part at full size, which takes 2 GB of memory and about 80 seconds to start.
`--dmb` reuses an earlier build.
