# Cooked dishes: station dishes, seasonings and garnishes

Roadmap milestone `better-cooked-dishes`. Cooking grows past the three pot
stews (`docs/cooked-meals.md`). Code: `code/game/objects/structures/kitchen/cooked_dishes.dm`.

## Station dishes

A grill, griddle, fryer or enclosed oven (oven, wood stove, stove) cooks some
raw foods into their own dish. A campfire or fireplace still roasts them.

| Station | Input | Dish |
|---|---|---|
| Grill | Raw meat | Grilled steak |
| Grill | Raw cutlet | Meat skewer |
| Grill | Salmon fillet | Grilled salmon |
| Griddle | Egg | Fried egg |
| Griddle | Crumbed (flattened) chicken breast | Chicken milanesa |
| Fryer | Fish fillet | Fried fish |
| Fryer | Carrot | Carrot fries |
| Fryer | Crumbed chicken wing | Fried chicken wing |
| Fryer | Crumbed chicken drumstick | Fried drumstick |
| Oven | Potato | Baked potato |
| Oven | Raw pretzel (dough slice dipped in lye water) | Pretzel |

- Inputs match by exact type, so a meat subtype (human or poison frog meat)
  roasts under its own name and never hides inside a dish.
- Rotten or already roasted food is not made into a dish.
- The dish takes the input's reagents with the roasting scale (nutriment x5,
  protein x3), so it never holds more food than roasting gives. Food poisoning
  and germs are removed. Meat, radiation, toxin origin, salting and age carry over.
- Dishes count as roasted, so cooking one again burns it.
- Dishes taste better than plain roasting (satisfaction 8-12; roasted meat is 8).
- All dish art reuses existing food icon states. No new sprites.

The grill (iron, crafting) and the oven are craftable. Griddles and fryers are
placed on maps only.

## Seasonings and garnishes

Use these on cooked food (roasted food, station dishes and fries):

- **Seasonings:** salt, pepper (black pepper, paprika ground from red peppers
  in a mortar, capsaicin hot sauce, or a fresh red pepper used up for 1 unit of
  capsaicin), vinegar or a cooking oil (olive, sunflower or corn), from a
  container whose main contents are that seasoning (1 unit), or a dried herb
  (dried mint, used up). Seawater or soup never counts as salt.
- **Garnish:** fresh mint, parsley, a pickle (including crock-pickled produce),
  roasted sunflower seeds (used up) or 2 units of jam.

Each seasoning counts once and a dish takes one garnish. Food cooked from
salted meat is already salted. A second pinch of salt on a salt-seasoned dish
goes on to the existing meat-salting route. Raw food is never seasoned, so
salting raw meat to keep it is unchanged. The seasoning or garnish goes into
the dish, so its food is eaten with it.

Dish quality is up to two seasonings plus one for a garnish (0-3). Each
seasoning adds 2 satisfaction and a garnish 3. Eating four units of a seasoned
dish's food lifts mood to the prepared-meal floor for that quality (55, 60, 65)
and earns the liked-flavour dish bonus (`docs/balanced-diet.md`), through the
same `credit_prepared_meal` and `diet_credit_dish` calls. No hunger, stamina or
healing rates change. Examining cooked food shows its seasoning, garnish and
quality.

## Hooks

- `oven.dm` `process()` calls `cook_station_dish(I)` before plain roasting.
- `snacks.dm` `attackby()` calls `dish_attackby(W, user)` first; `examine()`
  calls `dish_examine(user)`.
- `cooked_meals.dm` `take_food_bite()` calls `dish_bite_credit()` for food that
  is not a prepared meal.
- `preserves.dm` `pickle_food()` sets `pickled`.
- The Crafting Atlas reads the `station_dish` rows (`scripts/atlas/interactions.py`).

## Tests

- `tests/cooked_dishes/test_cooked_dishes.py` (suite `cooked_dishes`): rows,
  reused art states, lazy global, defines and hooks.
- `tests/cooked_dishes/probe.dm`: native probe of every station rule,
  seasoning, garnish and mood credit:
  `python3 tests/ecology_spawning/run_linux.py . tests/cooked_dishes/probe.dm 300`
