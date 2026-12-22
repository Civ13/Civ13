# Voice chat tests (game side)

- `test_voice_chat.py`: offline source contracts. These cover the DME include,
  the voice topic sitting after the ban list but before the two-minute topic
  cooldown, the join-link key being read before TopicData is dropped, no
  logging of keys, the roster going only to https or loopback, guests
  being left out, the join-link age (`civ13_age=1`) being read before
  TopicData is dropped, the roster sending `"age": 1` only for confirmed
  players, and the bot's Team OOC notice line (`ckey:::team:::message:::notice`)
  being shown as a plain team line. CI suite `voice_chat`.
- `probe.dm`: native probe of join-link keys and ages, volume by distance, who is heard
  (sight, walls, levels, knocked out, dead, yourself), teams, the bot's
  Discord ID answer, the roster endpoint and the limiter for each voice key.
  Run it with the pinned BYOND from `scripts/cloud_byond_setup.sh`:

```
python3 tests/ecology_spawning/run_linux.py . tests/voice_chat/probe.dm 300
```
