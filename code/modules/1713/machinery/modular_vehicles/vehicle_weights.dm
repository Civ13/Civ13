// ============================================================
// What a thing weighs aboard a vehicle
// ------------------------------------------------------------
// A frame weighs what stands on its tile (frame.dm total_weight(), and the
// load factor in vehicle_load.dm). Most things weigh twice their size, but
// some carry more than their size says:
// - an engine weighs by its size in cc, so a big engine is heavy;
// - a barrel or fuel tank weighs the liquid in it, so a full tank is heavier
//   than an empty one;
// - a cargo hold or a crate weighs what is packed in it;
// - a turret weighs the guns fitted inside it, and an emplaced gun its mount;
// - a plane's section weighs the stores hung under or fitted inside it.
//
// The vehicle sheets (craft/vehicle_draught.dm) reckon a drawn vehicle with
// engine_vehicle_weight() and liquid_vehicle_weight(), so a sheet weighs a
// part exactly as the built vehicle does. tests/vehicle_papers/weights_probe.dm
// compares them.
// ============================================================

#define VEHICLE_ENGINE_WEIGHT_PER_LITRE 10
#define VEHICLE_ENGINE_MIN_WEIGHT 5
#define VEHICLE_LIQUID_WEIGHT 0.1
#define VEHICLE_HULL_TILE_WEIGHT 200
#define VEHICLE_AIR_LOAD_WEIGHT 40

/// Returns what an internal combustion engine of cc cubic centimetres weighs on a vehicle.
/proc/engine_vehicle_weight(cc)
	return max(VEHICLE_ENGINE_MIN_WEIGHT, round(cc * VEHICLE_ENGINE_WEIGHT_PER_LITRE / 1000, 0.1))

/// Returns what that many units of liquid (fuel, water) weigh on a vehicle.
/proc/liquid_vehicle_weight(units)
	return max(0, units) * VEHICLE_LIQUID_WEIGHT

// Boats, ships and airships weigh their load in tiles (hull_load.dm,
// air_hull.dm), each against the people aboard: a person is a fifth of a tile
// on a hull, so a tile of hull weighs what 200 does on a frame; on an airship
// a person weighs 1, so 1 there is 40 on a frame. An internal engine weighs a
// tile of hull for each 2000 cc, the slipway's own engine being one tile.

/// Returns what an internal engine of cc cubic centimetres weighs on a hull, in tiles.
/proc/engine_hull_load(cc)
	return max(0.5, round(cc / 2000, 0.1))

/// Returns what that many units of liquid weigh on a hull, in tiles.
/proc/liquid_hull_load(units)
	return round(liquid_vehicle_weight(units) / VEHICLE_HULL_TILE_WEIGHT, 0.01)

/// Returns what a frame weight of w weighs on an airship's lift.
/proc/vehicle_weight_air_load(w)
	return round(w / VEHICLE_AIR_LOAD_WEIGHT, 0.01)

/// Returns what this object adds to the weight of the vehicle frame it stands on.
/obj/proc/vehicle_carried_weight()
	return w_class * 2

/obj/structure/engine/internal/vehicle_carried_weight()
	return engine_vehicle_weight(enginesize)

/obj/item/weapon/reagent_containers/glass/barrel/vehicle_carried_weight()
	return ..() + (reagents ? liquid_vehicle_weight(reagents.total_volume) : 0)

/obj/item/weapon/gun/projectile/automatic/stationary/vehicle_carried_weight()
	return vehicle_weight

/obj/structure/turret/vehicle_carried_weight()
	. = ..()
	for (var/obj/W in weapons)
		if (W.loc == src)
			. += W.vehicle_carried_weight()

/obj/structure/cargo_hold/vehicle_carried_weight()
	. = ..()
	if (storage)
		for (var/obj/item/I in storage)
			. += I.w_class

/obj/structure/closet/vehicle_carried_weight()
	. = ..()
	for (var/obj/item/I in src)
		. += I.w_class

// What rides inside a frame rather than on its tile. Wheels and tracks lie
// inside their frames too and weigh nothing on them.
/// Returns the weight of what rides inside this frame.
/obj/structure/vehicleparts/frame/proc/stores_weight()
	return 0

// Rocket pods and hoppers hung under a wing, the flare dispenser and the
// ejection seat fitted inside (aircraft_arming.dm, air_defence.dm).
/obj/structure/vehicleparts/frame/car/aircraft/stores_weight()
	. = 0
	for (var/obj/item/I in src)
		. += I.vehicle_carried_weight()

#undef VEHICLE_ENGINE_WEIGHT_PER_LITRE
#undef VEHICLE_ENGINE_MIN_WEIGHT
#undef VEHICLE_LIQUID_WEIGHT
#undef VEHICLE_HULL_TILE_WEIGHT
#undef VEHICLE_AIR_LOAD_WEIGHT
