// What lies on the ground and what stands on it, for a view turned to any angle (free_view.dm).
//
// A turned view turns the ground: floors, walls, doors, tables, rugs and rails lie on it and turn with it. People and
// free-standing things stay upright on the screen. Everything asks atom.view_stands(), so the 2.5D view sorts the same way.
//
// Structures and machines stand unless they are listed here, cover several tiles or are drawn under other objects.
// List a new one when its picture joins its neighbours, fills its tile as a wall does, or is seen from above.

/// Returns the types that turn with the ground although their parent type stands.
/proc/view_flat_types()
	return list(
		/obj/item/weapon/bedsheet,
		/obj/machinery/conveyor,
		/obj/structure/air_alarm,
		/obj/structure/airlock_panel,
		/obj/structure/aqueduct,
		/obj/structure/aqueduct_bath,
		/obj/structure/aqueduct_intake,
		/obj/structure/barbwire,
		/obj/structure/barricade,
		/obj/structure/barter_mat,
		/obj/structure/bed,
		/obj/structure/berth,
		/obj/structure/boards,
		/obj/structure/boathouse,
		/obj/structure/broken_ice,
		/obj/structure/cable,
		/obj/structure/camonet,
		/obj/structure/canal_lock,
		/obj/structure/cannon,
		/obj/structure/cargo_hatch,
		/obj/structure/cargo_pad,
		/obj/structure/castle_gate,
		/obj/structure/castle_overhang,
		/obj/structure/castle_trapdoor,
		/obj/structure/cave_floodwater,
		/obj/structure/cave_guano,
		/obj/structure/cave_lava,
		/obj/structure/cellar_window,
		/obj/structure/concert/barrier,
		/obj/structure/concert/cable_ramp,
		/obj/structure/concert/light/panel,
		/obj/structure/concert/truss,
		/obj/structure/culvert,
		/obj/structure/curtain,
		/obj/structure/deck_hatch,
		/obj/structure/engine,
		/obj/structure/factory_belt,
		/obj/structure/farming,
		/obj/structure/feast_mat,
		/obj/structure/flood_platform,
		/obj/structure/flood_wall,
		/obj/structure/floor_sleeve,
		/obj/structure/flower_bed,
		/obj/structure/fluid_pipe,
		/obj/structure/gate,
		/obj/structure/grille,
		/obj/structure/huey,
		/obj/structure/hull_armour,
		/obj/structure/hull_bulkhead,
		/obj/structure/hull_girder,
		/obj/structure/hull_lattice,
		/obj/structure/hvac_duct,
		/obj/structure/ice_hole,
		/obj/structure/inductive_pad,
		/obj/structure/kanna_channel,
		/obj/structure/keel_blocks,
		/obj/structure/lander_hull,
		/obj/structure/lander_leg,
		/obj/structure/launch_rail,
		/obj/structure/lift_platform,
		/obj/structure/loft,
		/obj/structure/loft_stairs,
		/obj/structure/loose_liquid,
		/obj/structure/medical_divider,
		/obj/structure/mosaic_floor,
		/obj/structure/multiz,
		/obj/structure/murder_hole,
		/obj/structure/optable,
		/obj/structure/outbreak_car,
		/obj/structure/orbit_pod,
		/obj/structure/orbit_truss,
		/obj/structure/pelt_rug,
		/obj/structure/phonecable,
		/obj/structure/plane,
		/obj/structure/rail_bed,
		/obj/structure/railing,
		/obj/structure/rails,
		/obj/structure/rock_face,
		/obj/structure/rover_cabin_panel,
		/obj/structure/rubble,
		/obj/structure/simple_door,
		/obj/structure/slipway,
		/obj/structure/slipway_frame,
		/obj/structure/sluice_gate,
		/obj/structure/stairs,
		/obj/structure/table,
		/obj/structure/table_frame,
		/obj/structure/canopy,
		/obj/structure/canopy_anchor,
		/obj/structure/canopy_rope,
		/obj/structure/tent,
		/obj/structure/train_buffer_stop,
		/obj/structure/train_catenary,
		/obj/structure/train_part,
		/obj/structure/train_turntable,
		/obj/structure/trains,
		/obj/structure/tripwire_alarm,
		/obj/structure/turret,
		/obj/structure/vehicle,
		/obj/structure/vehicle_joint,
		/obj/structure/vehicle_stairs,
		/obj/structure/vehicleparts,
		/obj/structure/wallframe,
		/obj/structure/window,
		/obj/structure/window_frame,
		/obj/structure/woven_rug)

/// Returns the types that stand although their parent type lies on the ground.
/proc/view_standing_types()
	return list(
		/obj/effect/bee_swarm,
		/obj/effect/effect,
		/obj/effect/expl_particles,
		/obj/effect/explosion,
		/obj/effect/falling_paper,
		/obj/effect/fire,
		/obj/effect/fire_smoke,
		/obj/effect/sparks,
		/obj/structure/bed/chair,
		/obj/structure/vehicleparts/shipwheel)

var/global/list/view_stands_cache = null // lazy: type = TRUE when it stands

/// Returns TRUE when things of this type stand up in a turned view: the most exact of the listed types decides, else its kind.
/proc/view_type_stands(kind)
	LAZYINITLIST(view_stands_cache)
	. = view_stands_cache[kind]
	if (!isnull(.))
		return
	. = ispath(kind, /mob) || ispath(kind, /obj/structure) || ispath(kind, /obj/machinery) || ispath(kind, /obj/item)
	var/nearest = null
	for (var/flat in view_flat_types())
		if (ispath(kind, flat) && (!nearest || ispath(flat, nearest)))
			nearest = flat
			. = FALSE
	for (var/standing in view_standing_types())
		if (ispath(kind, standing) && (!nearest || ispath(standing, nearest)))
			nearest = standing
			. = TRUE
	view_stands_cache[kind] = .

/// Returns TRUE when this stays upright on a turned screen, FALSE when it turns with the ground.
/atom/proc/view_stands()
	return FALSE

/mob/view_stands()
	return TRUE

/// Returns whether its picture for each direction is how it looks from there, so the client draws it right on a turned map by itself, as it does a boat's hull.
/atom/proc/view_turns_itself()
	return FALSE

/// Returns TRUE when a flat thing's picture looks the same from every quarter, so a turned view needs no lying picture of it.
/atom/proc/view_same_every_way()
	return FALSE

/// Returns TRUE when this flat floor cover completely fills its tile opaquely, hiding the floor turf beneath it.
/atom/proc/view_covers_floor()
	return FALSE

// On a view that goes round with the ship her sides then never change their looks as she turns.
/obj/structure/railing/built/gunwale/view_turns_itself()
	return TRUE

/// Returns whether its directions are different things and not sides of one, so a turned view must go on showing the same.
/atom/proc/view_keeps_picture()
	return FALSE

/obj/structure/potted_plant/view_keeps_picture()
	return TRUE

/obj/view_stands()
	// Pipes and cables under the floor's furniture lie on the ground, and a thing over several tiles must keep to them.
	if (layer <= TURF_LAYER + 0.5 || bound_width > 32 || bound_height > 32)
		return FALSE
	return view_type_stands(type)
