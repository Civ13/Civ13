# Launcher presence tests (game side)

The launcher shows the player's region and map on Discord. It joins with
`?civ13_presence=<key>`, every region link carries the key on, and the launcher
asks with `?civ13_presence=<sha1 of "civ13-presence:" + key>`.

- `test_launcher_presence.py`: offline source contracts (DME include, the topic
  after the ban list and before the cooldown, the key read before TopicData is
  dropped, no logging, every region link carrying the key, peers seeing only
  hashed ids). CI suite `launcher_presence`.
- `probe.dm`: native probe of join-link keys, carried links, the answer for a
  player here, sent on or seen in a peer answer, and the limiter:

```
python3 tests/ecology_spawning/run_linux.py . tests/launcher_presence/probe.dm 300
```
