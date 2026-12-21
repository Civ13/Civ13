# Raw chemical feedstocks

Ways to make the elements and base chemicals that the [reaction bench](chemistry-recipes.md)
and the factory reaction vessel use, from resources players gather. Nothing is
sold by the world. These are simplified game conversions, not laboratory
instructions. Code: `code/modules/reagents/feedstock_routes.dm` and `feedstock_ores.dm`.

## Sources that already existed

| Chemical | Source |
| --- | --- |
| Carbon | Extraction kit on coal |
| Sulfur | Extraction kit on sulphur rock |
| Potassium, nitrogen | Extraction kit on saltpeter; wood ash and the plant nitrary |
| Sodium, chlorine | Centrifuge salt |
| Aluminium | Alumina in the aluminium cell |
| Lye | Oven ash |
| Hydrogen, oxygen | Gas works: electrolysis tank (Galvanic Cells), hydrogen generator, water-gas retort |
| Helium | Helium separator beside a working oil well |
| Ethanol | Distilling |

## Added routes

- **Gasbag into the bench.** Use a gasbag on a reaction bench with a secured
  beaker to bubble ten units of its gas into the beaker. Electrolysis hydrogen
  and oxygen now reach bench recipes, not only pipes.
- **Chlor-alkali brine cell** (steel, Electricity). Pour in salt water or
  seawater, or pipe in water and salt, and cable it (6 power). Each step turns
  2 salt and 2 water into 1 hydrogen, 1 chlorine and 2 sodium hydroxide. Fill a
  gasbag with the hydrogen, draw chlorine or sodium hydroxide into a glass
  container, or pipe them away. It reuses the electrolysis tank sprite.
- **Calcium from quicklime.** An empty extraction kit used on a lump of
  quicklime gives 3 calcium and 2 oxygen, once the character knows Galvanic
  Cells (Davy's electrolysis). Quicklime comes from the lime kiln.

- **Phosphorus from bone ash.** An empty extraction kit used on a bone stack
  chars and grinds one bone into 5 bone ash. At a heated reaction bench,
  4 bone ash, 2 sulphuric acid and 2 carbon make 2 phosphorus.
- **Bromine and iodine from brine** (Pharmacology). At a reaction bench,
  20 salt and 1 chlorine free 1 bromine; 20 salt, 1 chlorine and 1 sulphuric
  acid free 1 iodine. Both stand for the trace halogens in brine.
- **Silicon from sand** (Electricity). Hold coal or charcoal in the other hand
  and use an empty extraction kit on sand: one sand and one coal give 5 silicon.

Bench and reaction-vessel recipes can name a research node
(`/datum/chemical_reaction/var/required_node`); the bench, the vessel and the
reaction investigation only list a recipe to someone who knows it.

- **Feedstock ores.** Mined rock can give fluorite (from 313 B.C.), borax
  (from 1013), wolframite and spodumene (from 1873) and rutile (from 1903), at 1.5 to 2 percent a wall each, and monazite sand and beryl (from 1903) at 1 percent, scaled like other ores by the land
  and the depth. An empty extraction kit purifies one lump into 5 units:

  | Ore | Element | Research |
  | --- | --- | --- |
  | Borax | Boron | Galvanic Cells |
  | Spodumene | Lithium | Galvanic Cells |
  | Wolframite | Tungsten | Steelmaking |
  | Rutile | Titanium | Alloys |
  | Fluorite | Fluorine | Electricity |
  | Monazite sand | Thorium | Nuclear Power |
  | Beryl | Beryllium | Alloys |

  Lithium, beryllium and fluorine mix 2:1:4 into FLiBe salt, and thorium
  with fluorine 1:4 into thorium fluoride, for molten-salt reactor fuel
  (`code/modules/1713/machinery/reactor_salts.dm`).

- **Air separation plant** (25 steel, Electricity, 10 power). It needs no
  input: each step makes 3 nitrogen and 1 oxygen. Fill a gasbag with the
  oxygen, draw nitrogen into a glass container, or pipe either away.
  Code: `code/modules/reagents/feedstock_ores.dm`. Sprites by Fable from
  `tests/sprites/create_chemical_ores.py`.

## Laboratory feedstock dispenser

With every element now made in the world, a newly crafted laboratory feedstock
dispenser starts empty (Val's decision, 2026-11-29). Pour chemicals into it from
reagent containers and fill beakers from it; it is storage, not a supply.
Use a filled gasbag or gas cylinder directly on a chemical dispenser to
transfer its gas to stock, even without a dispensing beaker installed. The
breathing-air reserve in a diving bottle is not a chemical feedstock.
Mapped and saved dispenser stock is unchanged.

Magnesium, arsenic, radium and thorium have no route because no recipe needs
them.

Tests: `tests/chemical_feedstocks/`.
