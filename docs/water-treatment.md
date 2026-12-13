# Water storage and treatment, and sewage works

Code: `code/modules/1713/water_treatment.dm`. Art: `icons/obj/water_treatment.dmi`
and `icons/obj/water_tower.dmi` from `tests/sprites/create_water_treatment.py`
(drawn by Fable). Tests: `tests/water_treatment/`. The fixtures these feed are
in [mains-fixtures.md](mains-fixtures.md).

| Build | Material | Research | What it does |
| --- | --- | --- | --- |
| Slow sand filter | 6 stone | Sanitation | Inline aqueduct piece. Foul water that runs through comes out clean. Each minute of foul water adds scum; after 120 the bed is choked and foul water runs through. Scrape it with a shovel. |
| Water tower | 20 steel | Factories | 4000-unit water-only holding tank on a pipe network. Pumps fill it like any tank; every network step it also feeds up to 15 units to the sinks, taps, toilets and showers on its network with no pump running. |
| Chlorinator | 6 steel | Public Health | Pipe network member. Charged with chlorine or bleach (poured in, or piped from a tank), it kills the germs an intake draws from a dirty river where they enter the network, spending 0.2 units a unit of germs. |
| Leach field | 3 stone | Public Health | Beside a septic tank, each field (at most two count) adds one to how fast the tank digests. While the tank holds waste, a field fouls wells within 2 tiles. |
| Trickling filter | 8 stone brick | Germ Theory | Beside (or on) a settling tank on a sewer outfall: digests a load of sludge each half hour of real time, and a full tank's overflow runs out treated instead of fouling the river. |
| Aeration basin | 8 concrete | Utilities | As a trickling filter but three times as fast; needs a powered cable under it. Click to start or stop its blowers. |

Digestion counts real time between looks (`world.realtime`), so nothing
ticks. Septic tanks already existed (`sewers.dm`).
