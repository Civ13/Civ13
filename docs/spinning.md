# Spinning: wheel, jenny and cotton gin

Code: `code/modules/1713/spinning.dm`; loom hook in `code/modules/1713/production.dm`
(`loom_yield()`), power loom feeds in `code/modules/1713/hopper_machines.dm` (`power_loom_yarns()`).
Tests: `python3 tests/spinning/test_source.py`; native probe
`python3 tests/ecology_spawning/run_linux.py . tests/spinning/probe.dm`. Sprites:
`icons/obj/spinning.dmi` from `tests/sprites/create_spinning.py` (Fable).

The hand-loom probe runs with
`python3 tests/ecology_spawning/run_linux.py . tests/spinning/handloom_probe.dm 180`.
It uses the normal weaving interaction to check that raw fibre and yarn retain
their yields and that cloth from a large batch fits into legal stacks.

From the 1713-1899 gap audit: fibre went straight from the field to the loom, with no spinning step.

- Weaving raw cotton, retted fibre or wool still gives one cloth a pile. Spun yarn weaves **two**
  cloth (or wool cloth) a skein, on a hand loom or a power loom. Spinning is the extra work that
  doubles the cloth from a harvest.
- **Spinning wheel** (6 soft wood, Tailoring, 1013): use cotton, ginned cotton, retted fibre or wool
  on it; one spinner spins the whole pile in 3 seconds a skein (faster with dexterity). Cotton and
  ginned cotton give cotton yarn, retted fibre gives linen yarn, wool gives wool yarn.
- **Spinning jenny** (12 soft wood, Fine Garments, 1713): the same, four times as fast.
- **Cotton gin** (8 soft wood, Fine Garments, 1713): cranks picked cotton into ginned cotton, a
  second a pile, and gives back one cotton seed for every five piles. Ginned cotton spins in half
  the time.
- The machines wrench in place and break down for wood with a hammer, like the loom.
  Wait for a spinning or ginning batch to finish before using the wrench.
