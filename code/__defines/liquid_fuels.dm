// Fuels that burn-anything engines (hot bulb, turbine) take. A list literal, so
// type var defaults can use it. Gasoline engines also take "enginefuel" (see
// /obj/structure/engine/internal/New()). heat_source_liquid_fuels() keeps the
// same list spelled out because tests/water_treatment reads it from source.
#define ANY_ENGINE_FUELS list("petroleum", "gasoline", "diesel", "pethanol", "biodiesel", "olive_oil", "fat_oil")

// The least share of its full power a running engine works at, and so burns
// fuel for (engines.dm process_power_output()). A vehicle's engine idles at
// this share whatever gear it drives in.
#define ENGINE_IDLE_POWER_SHARE 0.1

// Real-world fuel economy (docs/vehicle-fuel.md). A tile is a metre and a
// unit of fuel a litre, so a hundred kilometres is a hundred thousand tiles.
// A plain four-stroke gasoline engine burns ENGINE_REFERENCE_BURN at full
// load per litre of displacement; a road vehicle burns ENGINE_ROAD_LITRES
// litres a hundred kilometres for each litre of an engine that thrifty, so a
// 2000cc car burns about 8. Thriftier engines (diesels, efficient engines)
// burn less in the same proportion as their full-load burn.
#define ENGINE_REFERENCE_BURN 0.3
#define ENGINE_ROAD_LITRES 4
#define FUEL_TILES_PER_100KM 100000
// Tracks grind away about four times the fuel of wheels: a Tiger burns about
// 400 litres a hundred kilometres, a Panzer IV about 200.
#define ENGINE_TRACKED_FUEL_FACTOR 4
// Pushing a hull through water or air costs about seven times a road: a
// small motor boat burns about 45 litres a hundred kilometres.
#define ENGINE_HULL_FUEL_FACTOR 7
// An idling engine burns this share of its full-load burn a second: a
// 2000cc car idles on about 0.8 litres an hour.
#define ENGINE_IDLE_FUEL_SHARE 0.00037
// An engine working a load (a generator's cables) burns this many litres an
// hour at full load for each litre of a plain engine's displacement: a real
// petrol engine uses about 0.3 litres a kilowatt-hour, and a litre of engine
// gives about 50 kW flat out. A 1000cc efficient engine (0.2) burns about
// 10 litres an hour at full load; idling it sips about a quarter litre.
#define ENGINE_FULL_LOAD_LITRES_HOUR 15
