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

## Still to come

Phosphorus (bone ash), iodine and soda (kelp ash), bromine (brine and chlorine),
magnesium (seawater electrolysis), silicon (arc furnace), then new ores for
boron, titanium, tungsten, lithium and fluorine, and an air separation plant.
Once every element has a route, a newly crafted laboratory feedstock dispenser
starts empty and serves as storage.

Tests: `tests/chemical_feedstocks/`.
