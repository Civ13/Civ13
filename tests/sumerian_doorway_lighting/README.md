# Sumerian doorway lighting

The offline suite projects the production Doorway menu branch and turf lighting hooks. It checks that the finished doorway clears the blocker cache before refreshing stationary lights and LOS, while another opaque object remains a blocker.

The full-source BYOND probe uses fired clay blocks on an incomplete wall and chooses the real Doorway or Normal prompt through a fixture-controlled character. Run it with the repository's pinned compiler and isolated DreamDaemon runner in a network-contained test environment:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/sumerian_doorway_lighting/probe.dm 120
```

The probe checks a light source's positive contribution to the doorway's shared lighting corner and the opaque-atom cache. It does not inspect rendered pixels.
