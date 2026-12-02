// Fuels that burn-anything engines (hot bulb, turbine) take. A list literal, so
// type var defaults can use it. Gasoline engines also take "enginefuel" (see
// /obj/structure/engine/internal/New()). heat_source_liquid_fuels() keeps the
// same list spelled out because tests/water_treatment reads it from source.
#define ANY_ENGINE_FUELS list("petroleum", "gasoline", "diesel", "pethanol", "biodiesel", "olive_oil", "fat_oil")

// The least share of its full power a running engine works at, and so burns
// fuel for (engines.dm process_power_output()). A vehicle's engine idles at
// this share whatever gear it drives in.
#define ENGINE_IDLE_POWER_SHARE 0.1
