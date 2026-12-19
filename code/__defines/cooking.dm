// Defines shared across files. They live here so civ13.dme compiles in any
// include order, including the alphabetical order the Dream Maker IDE saves.

// Cooking pot states (pot.dm)
#define STATE_EMPTY "empty"
#define STATE_WATER "water"
#define STATE_BOILING "boiling"
#define STATE_STEWING "stew"

// Told to a cook whose held item cannot take a portion of finished stew (pot.dm, cooked_meals.dm).
#define STEW_SERVING_HINT "Take a portion with an empty wooden bowl, snack bowl or fired clay bowl."

// Dish seasonings (cooked_dishes.dm), stored as bit flags in dish_seasoning.
#define DISH_SALT 1
#define DISH_PEPPER 2
#define DISH_HERBS 4
#define DISH_VINEGAR 8
#define DISH_OIL 16
