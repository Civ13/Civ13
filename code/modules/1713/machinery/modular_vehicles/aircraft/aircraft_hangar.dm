// Player construction of aircraft: an assembly press like the automobile
// workshop, gated on Powered Flight research. It builds the light planes, and
// with later research the metal planes, jet and helicopters (see
// aircraft_model_node()), in the clear bay northeast of the press with an
// empty fuel tank.

/obj/structure/car_workshop/hangar
	name = "aircraft hangar"
	desc = "An assembly press and jig for light airframes. Feed wood or aluminium for the airframe, steel for the engine, glass, cloth, cable and four unattached wheels. It builds an aircraft in the clear square northeast of the press. Finished aircraft need fuel and room for a takeoff roll."
	icon_state = "hangar"

/obj/structure/car_workshop/hangar/models()
	return aircraft_models().Copy()

/obj/structure/car_workshop/hangar/required_nodes()
	return list("powered_flight")

// Powered Flight (1903) builds the wood-and-cloth trainer and light plane.
// Aviation & Rocketry (1943) builds the all-metal cabin, cargo, twin-engine
// and airliner types of the 1920s and 1930s, the large bombers and transports,
// the jet and the early piston
// helicopter. Rotorcraft (1969) builds the turboshaft helicopter.
/// Returns the research node needed to build the named aircraft model.
/proc/aircraft_model_node(model)
	switch (model)
		if ("Cabin plane", "Cargo plane", "Twin-engine plane", "Airliner", "Jet fighter", "Early helicopter", "Glider", "Troop glider", "Troop transport", "Medium bomber", "Heavy bomber", "Heavy transport")
			return "aviation_rocketry"
		if ("Helicopter")
			return "rotorcraft"
	return "powered_flight"

/obj/structure/car_workshop/hangar/model_missing_research(mob/living/human/H, model)
	. = list()
	var/node_id = aircraft_model_node(model)
	if (node_id in required_nodes())
		return
	if (!H || !map || !research_node_known(H, node_id))
		var/datum/research_node/N = get_research_node(node_id)
		. += N ? N.name : node_id

/obj/structure/car_workshop/hangar/model_size(model)
	return aircraft_model_size(model)

// The hangar only has to fit the light planes where it stands; a twin-engine
// plane needs its larger square clear when it is built, and is too big to
// hangar.
/obj/structure/car_workshop/hangar/largest_model_size()
	return model_size("Light plane")

/obj/structure/car_workshop/hangar/costs(model)
	if (!(model in models()))
		return null
	// Early planes are spruce, fabric and wire; all-metal airframes are
	// light alloy (aluminium.dm). The engine is steel in both.
	switch (model)
		if ("Cabin plane")
			return list("aluminium" = 48, "steel" = 16, "glass" = 8, "cloth" = 8, "cable" = 8, "wheels" = 4)
		if ("Trainer")
			return list("wood" = 28, "steel" = 8, "glass" = 4, "cloth" = 6, "cable" = 6, "wheels" = 4)
		if ("Cargo plane")
			return list("aluminium" = 44, "steel" = 16, "glass" = 6, "cloth" = 2, "cable" = 8, "wheels" = 4)
		if ("Twin-engine plane")
			return list("aluminium" = 64, "steel" = 26, "glass" = 8, "cloth" = 6, "cable" = 14, "wheels" = 4)
		if ("Jet fighter")
			return list("aluminium" = 70, "steel" = 40, "glass" = 6, "cloth" = 2, "cable" = 16, "wheels" = 4)
		if ("Airliner")
			return list("aluminium" = 90, "steel" = 26, "glass" = 14, "cloth" = 12, "cable" = 16, "wheels" = 4)
		// The four "wheels" are its skids.
		if ("Early helicopter")
			return list("aluminium" = 30, "steel" = 20, "glass" = 8, "cloth" = 10, "cable" = 12, "wheels" = 4)
		if ("Helicopter")
			return list("aluminium" = 80, "steel" = 34, "glass" = 12, "cloth" = 8, "cable" = 20, "wheels" = 4)
		// Gliders are spruce and fabric with no engine (aircraft_glider.dm).
		if ("Glider")
			return list("wood" = 24, "steel" = 4, "glass" = 2, "cloth" = 6, "cable" = 4, "wheels" = 4)
		if ("Troop glider")
			return list("wood" = 48, "steel" = 8, "glass" = 4, "cloth" = 12, "cable" = 6, "wheels" = 4)
		// The large planes (aircraft_large.dm).
		if ("Troop transport")
			return list("aluminium" = 150, "steel" = 40, "glass" = 18, "cloth" = 22, "cable" = 24, "wheels" = 4)
		if ("Medium bomber")
			return list("aluminium" = 140, "steel" = 60, "glass" = 20, "cloth" = 8, "cable" = 28, "wheels" = 4)
		if ("Heavy bomber")
			return list("aluminium" = 220, "steel" = 110, "glass" = 26, "cloth" = 10, "cable" = 44, "wheels" = 4)
		if ("Heavy transport")
			return list("aluminium" = 220, "steel" = 80, "glass" = 24, "cloth" = 36, "cable" = 40, "wheels" = 4)
	return list("wood" = 40, "steel" = 10, "glass" = 6, "cloth" = 8, "cable" = 8, "wheels" = 4)

/obj/structure/car_workshop/hangar/menu_text()
	return "Stored: [stock["wood"] || 0] wood, [stock["aluminium"] || 0] aluminium, [stock["steel"]] steel, [stock["glass"]] glass, [stock["cloth"]] cloth, [stock["cable"]] cable, [stock["wheels"]] wheels. Costs are airframe/steel/glass/cloth/cable/wheels. Wooden airframes: the light plane (2 seats) costs 40 wood/10/6/8/8/4; the trainer (2 seats, 3x3) costs 28 wood/8/4/6/6/4 and lifts off soonest. Aluminium airframes need Aviation & Rocketry research: the cabin plane (4 seats) costs 48 aluminium/16/8/8/8/4 and needs a slightly longer roll; the cargo plane (pilot and three cargo bays) costs 44 aluminium/16/6/2/8/4; the twin-engine plane (4 seats, two engines) costs 64 aluminium/26/8/6/14/4 and needs the 5x5 square northeast of the press clear; the airliner (pilot and six cabin seats either side of an aisle, two engines) costs 90 aluminium/26/14/12/16/4 and needs a 6x6 square clear; the jet fighter (pilot only, two turbojets burning diesel) costs 70 aluminium/40/6/2/16/4, needs the 5x5 square clear and a long roll, and flies faster than any propeller plane; the helicopter (pilot, co-pilot and five cabin seats, a turboshaft engine burning diesel) costs 80 aluminium/34/12/8/20/4, needs Rotorcraft research and a 7x7 square clear; the early helicopter (pilot and one passenger, a piston engine burning gasoline, slow to climb) costs 30 aluminium/20/8/10/12/4 and needs a 5x5 square clear. Gliders need Aviation & Rocketry and have no engine: the glider (pilot and passenger, 3x3) costs 24 wood/4/2/6/4/4 and the troop glider (pilot and nine soldiers) costs 48 wood/8/4/12/6/4 and needs a 6x6 square clear. Large planes need Aviation & Rocketry and come with flaps: the troop transport (pilot, co-pilot and ten soldiers, two engines) costs 150 aluminium/40/18/22/24/4 and needs an 8x8 square clear; the medium bomber (crew of four, two bomb bays and a bombsight) costs 140 aluminium/60/20/8/28/4 and needs a 7x7 square clear; the heavy bomber (crew of five, four engines, four bomb bays and a bombsight) costs 220 aluminium/110/26/10/44/4 and the heavy transport (pilot, co-pilot and sixteen soldiers, four engines) costs 220 aluminium/80/24/36/40/4, each needing a 9x9 square clear. Use a plane vehicle sheet on the press to build its design; the bay it needs depends on the sheet. Keep the northeast 4x4 bay empty; the plane needs a long clear roll to take off, shorter on a runway. Taxi a landed plane into the bay to hangar it."

/obj/structure/car_workshop/hangar/assembled_message(model)
	if (model == "Early helicopter")
		return "Your early helicopter is assembled. Fill its tank with gasoline and start the engine. Climb spools the rotor up and lifts it straight up; it needs no runway, but its piston engine climbs slowly and the rotor droops at full collective. Descend close to the ground at low speed sets it down on any dry, fairly level ground."
	if (model == "Helicopter")
		return "Your helicopter is assembled. Fill its tank with diesel and start the engine. Climb spools the rotor up and lifts it straight up; it needs no runway, and Descend close to the ground at low speed sets it down on any dry, fairly level ground."
	if (model == "Glider" || model == "Troop glider")
		return "Your [lowertext(model)] is assembled. It has no engine: hitch it with a rope behind a plane, which lifts it when it takes off, or behind a vehicle and press Climb to be pulled up; or push it off a hilltop with Climb. Release Tow Line in the air lets go. It sinks steadily: Descend near the ground at low speed to land."
	var/obj/structure/vehicleparts/axis/aircraft/kind = aircraft_models()[model]
	if (model == "Jet fighter")
		return "Your jet fighter is assembled. Fill both tanks with diesel and taxi it like a car. Its turbojets need a long roll: [initial(kind.takeoff_roll)] tiles of runway at full throttle, or press Climb first and roll [initial(kind.rough_takeoff_roll)] tiles of open ground."
	return "Your [lowertext(model)] is assembled. Fill [length(aircraft_large_model(model)) ? "every engine's" : "its"] tank with gasoline and taxi it like a car. To take off, roll at full throttle along [initial(kind.takeoff_roll)] tiles of runway, or press Climb first and roll [initial(kind.rough_takeoff_roll)] tiles of open ground."

// The light plane comes from the aircraft builder, not a car template, and
// leaves the press with an empty tank like every workshop vehicle.
/obj/structure/car_workshop/hangar/complete_assembly(model)
	if (!has_inputs(model) || !clear_footprint(model))
		return null
	var/turf/origin = locate(x + 1, y + 1, z)
	var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model(model, origin)
	if (!A)
		return null
	// A wooden or aluminium airframe (vehicle_hulls.dm).
	A.set_hull(vehicle_project_hull(costs(model)))
	var/list/engines = A.wing_engines()
	if (A.engine)
		engines += A.engine
	for (var/obj/structure/engine/internal/E in engines)
		if (!E.fueltank)
			continue
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/old = E.fueltank
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/empty = new(old.loc)
		empty.anchored = TRUE
		empty.icon_state = "fueltank_incar"
		SET_LAZY_ON(E, fueltank, empty)
		qdel(old)
	if (!vehicle_key_service.issue_constructed(A, get_turf(src)))
		A.destroy_assembled_vehicle()
		return null
	var/list/required = costs(model)
	for (var/key in required)
		stock[key] -= required[key]
	stock["woolcloth"] = min(stock["woolcloth"] || 0, stock["cloth"])
	return A
