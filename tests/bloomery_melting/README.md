# Melting in a bloomery

Run the native probe with the pinned BYOND version.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/bloomery_melting/probe.dm 180
```

It drags anvils, a bell and cannons onto a bloomery, fires it and counts the bars, saves and reloads a loaded and a
burning bloomery, melts hand-sized things, and checks that no kind gives back more metal than it costs. Bolted, wooden,
loaded and unpriced things are the refused cases.
