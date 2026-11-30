# Whaling and sealing

Code: `code/modules/naval/whaling.dm`, an on-demand population
(`docs/on-demand-spawning.md`).

Offline checks (the `whaling` suite in `scripts/ci_baseline.py`):

    python3 -m pytest tests/whaling

On the pinned engine, without a client:

    python3 tests/ecology_spawning/run_linux.py . tests/whaling/probe.dm 300

The probe checks that whales keep to open deep salt water and seals to the
shore, that a whale shies from a hull (`hull_near`), blows, takes the harpoon
gun's extra damage once, floats when dead and is cut up onto a tile where the
blubber will not sink, and that the population comes around visitors at sea
and on the beach and is gone once nobody is near.

Sprites: `tests/sprites/create_whale.py` (`icons/mob/whale.dmi`) and
`tests/sprites/create_whaling.py` (`icons/obj/whaling.dmi`), by Fable. Seals
reuse the existing leopard seal art in `icons/mob/animal.dmi`.
