# Raw chemical feedstocks

Ways to make the elements and base chemicals that the [reaction bench](chemistry-recipes.md)
and the factory reaction vessel use, from resources players gather. Nothing is
sold by the world. These are simplified game conversions, not laboratory
instructions. Code: `code/modules/reagents/feedstock_routes.dm`.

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

## Still to come

New ores for boron, titanium, tungsten, lithium and fluorine, and an air
separation plant. Once every element has a route, a newly crafted laboratory
feedstock dispenser starts empty and serves as storage.

Tests: `tests/chemical_feedstocks/`.
