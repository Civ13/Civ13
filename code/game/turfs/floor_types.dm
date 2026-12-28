#define NORTH_EDGING	"north"
#define SOUTH_EDGING	"south"
#define EAST_EDGING		"east"
#define WEST_EDGING		"west"

/turf/floor/wood
	name = "wooden floor"
	desc = "Polished redwood planks."
	icon = 'icons/turf/flooring/wood.dmi'
	icon_state = "wood"
	stepsound = "wood"

/turf/floor/wood/ship
	icon_state = "wood_ship"

/turf/floor/wood/fancywood
	icon_state = "fancywood"

/turf/floor/wood/alt
	icon_state = "woodalt"
/turf/floor/wood/alt/two
	icon_state = "woodalt2"
/turf/floor/wood/alt/three
	icon_state = "woodalt3"
/turf/floor/wood/alt/four
	icon_state = "woodalt4"
/turf/floor/wood/alt/five
	icon_state = "woodalt5"
/turf/floor/wood/alt/six
	icon_state = "woodalt6"
/turf/floor/wood/alt/seven
	icon_state = "woodalt7"
/turf/floor/wood/alt/eight
	icon_state = "woodalt8"
/turf/floor/wood/alt/nine
	icon_state = "woodalt9"
/turf/floor/wood/alt/ten
	icon_state = "woodalt10"
/turf/floor/wood/alt/eleven
	icon_state = "woodalt11"

/turf/floor/gravel
	name = "gravel"
	icon_state = "gravel"

/turf/floor/gravel/New()
	if (ground_placing)
		return ..()
	dir = pick(SOUTH, NORTH, EAST, WEST)

/turf/floor/gravel/alt
	icon_state = "gravel_alt"
/turf/floor/gravel/dust
	icon_state = "gravel_dust"

/turf/floor/rocky
	name = "rocky floor"
	icon_state = "rockyfloor"

/turf/floor/blackslateroof
	name = "roof"
	icon = 'icons/turf/roofs.dmi'
	icon_state = "black_slateroof_dm"

/* when this is a subtype of /turf/floor/wood, it doesn't get the right icon.
 * not sure why right now - kachnov */

/turf/floor/wood_broken
	name = "floor"
	icon = 'icons/turf/flooring/wood.dmi'
	icon_state = "broken0"
	stepsound = "wood"

/turf/floor/wood_broken/New()
	..()
	icon_state = "broken[rand(0,6)]"
/turf/floor/plating
	name = "plating"
	icon_state = "plating"
	floor_type = null

/turf/floor/plating/ex_act(severity)
		//set src in oview(1)
	switch(severity)
		if (1.0)
			become_destroyed_turf()
		if (2.0)
			if (prob(40))
				become_destroyed_turf()
	return

/turf/floor/grass
	name = "grass patch"
	desc = "Simple grass."
	icon = 'icons/turf/floors.dmi'
	icon_state = "grass0"
	var/deadicon = 'icons/turf/floors.dmi'//Rad stuff what to turn into
	var/deadicon_state = "dead_grass0"//Rad stuff what to turn into
	var/grassamt = 1
	New()
		if (ground_placing)
			..()
			return // drawn a square at a time (streamed_ground.dm)
		icon_state = "grass[pick("0","1","2","3")]"
		deadicon_state = "dead_grass[pick("0","1","2","3")]"//Rad stuff what to turn into
		..()
		if (!floor_icon_updates_deferred)
			spawn(4)
				if (src)
					update_icon()
					for (var/direction in cardinal)
						if (istype(get_step(src,direction),/turf/floor))
							var/turf/floor/FF = get_step(src,direction)
							FF.update_icon() //so siding get updated properly

/turf/floor/carpet
	name = "Carpet"
	icon_state = "carpet"
	icon = 'icons/turf/flooring/carpet.dmi'
	flooring = null
	initial_flooring = /decl/flooring/carpet
	New()
		..()
		if (ground_placing || floor_icon_updates_deferred)
			return // drawn in batch (streamed_ground.dm / refresh_deferred_floor_icons)
		spawn(4)
			if (src)
				update_icon()
				for (var/direction in list(1,2,4,8,5,6,9,10))
					if (istype(get_step(src,direction),/turf/floor))
						var/turf/floor/FF = get_step(src,direction)
						FF.update_icon() //so siding get updated properly

//Carpets - To be Expanded Upon

/turf/floor/carpet/pinkcarpet
	name = "Pink Carpet"
	icon_state = "gaycarpet"
	initial_flooring = /decl/flooring/carpet/pink

/turf/floor/carpet/redcarpet
	name = "Red Carpet"
	icon_state = "carpet"
	initial_flooring = /decl/flooring/carpet

/turf/floor/carpet/orangecarpet
	name = "Orange Carpet"
	icon_state = "oracarpet"
	initial_flooring = /decl/flooring/carpet/orange

/turf/floor/carpet/purplecarpet
	name = "Purple Carpet"
	icon_state = "purcarpet"
	initial_flooring = /decl/flooring/carpet/purple

/turf/floor/carpet/bluecarpet
	name = "Blue Carpet"
	icon_state = "blucarpet"
	initial_flooring = /decl/flooring/carpet/blue

/turf/floor/carpet/tealcarpet
	name = "Teal Carpet"
	icon_state = "sblucarpet"
	initial_flooring = /decl/flooring/carpet/bluelight

/turf/floor/carpet/greencarpet
	name = "Green Carpet"
	icon_state = "turcarpet"
	initial_flooring = /decl/flooring/carpet/green

/turf/floor/carpet/blackcarpet
	name = "Black Carpet"
	icon_state = "bcarpet"
	initial_flooring = /decl/flooring/carpet/black

/turf/floor/carpet/whitecarpet
	name = "White Carpet"
	icon_state = "wcarpet"
	initial_flooring = /decl/flooring/carpet/white

//Continue

/turf/floor/plating/ironsand/New()
	..()
	icon = 'icons/turf/floors.dmi'
	name = "Iron Sand"
	icon_state = "ironsand[rand(1,15)]"

/turf/floor/grass/jungle
	name = "jungle grass patch"
	is_diggable = TRUE
	may_become_muddy = TRUE
	initial_flooring = /decl/flooring/grass

/turf/floor/grass/edge
	name = "grass edge"
	icon_state = "grass_edges"
	is_diggable = FALSE
	may_become_muddy = FALSE

/turf/floor/grass/edge/dead
	name = "dead grass edge"
	icon_state = "dead_grass_edges"
	is_diggable = FALSE
	may_become_muddy = FALSE

/turf/floor/grass/jungle/savanna
	name = "dry grass patch"
	icon_state = "dry_grass"
	initial_flooring = /decl/flooring/grass/savanna

/turf/floor/grass/jungle/savanna/New()
	..()
	icon_state = "dry_grass"
	deadicon_state = "dead_grass[pick("0","1","2","3")]"//Rad stuff what to turn into

/turf/floor/winter
	name = "snow"
	icon = 'icons/turf/snow.dmi'
	icon_state = "snow"
	is_diggable = TRUE
	available_snow = 3
	initial_flooring = /decl/flooring/snow

/turf/floor/winter/ex_act(severity)
	return

/turf/floor/winter/grass
	name = "snowy grass patch"
	icon = 'icons/turf/snow.dmi'
	icon_state = "grass2"
	is_diggable = TRUE
	available_snow = 2
	initial_flooring = /decl/flooring/snow_grass
	var/deadicon = 'icons/turf/snow.dmi'//Rad stuff what to turn into
	var/deadicon_state = "dead_snowgrass"//Rad stuff what to turn into

/turf/floor/winter/grass/New()
	..()
	icon = 'icons/turf/snow.dmi'
	icon_state = "grass[rand(0,6)]"

/turf/floor/beach
	name = "beach"
	icon = 'icons/turf/beach.dmi'
	initial_flooring = null

/turf/floor/beach/drywater
	name = "dry riverbed"
	icon = 'icons/turf/floors.dmi'
	icon_state = "sand1"
	is_diggable = FALSE
	initial_flooring = /decl/flooring/sand/drywater

/turf/floor/beach/drywater2
	name = "dry riverbed"
	icon = 'icons/turf/floors.dmi'
	icon_state = "sand1"
	is_diggable = FALSE
	initial_flooring = /decl/flooring/sand/drywater

/turf/floor/beach/sand
	name = "sand"
	icon_state = "sand"
	is_diggable = TRUE
	available_sand = 22
	initial_flooring = /decl/flooring/sand_beach

/turf/floor/beach/sand/edges
	name = "sand"
	icon_state = "sand_edges"
	is_diggable = TRUE
	available_sand = 11
	initial_flooring = /decl/flooring/sand_beach

/turf/floor/beach/sand/dark
	name = "dark sand"
	icon = 'icons/turf/floors.dmi'
	icon_state = "darksand"
	is_diggable = TRUE
	available_sand = 4
	initial_flooring = /decl/flooring/sand/dark

//water level is measured in centimeters. the maximum is 200 (2 meters). up to 1.5 will make movement progressively slower, up from that you will drown if you stay for too long.

/turf/floor/beach/water
	name = "shallow water"
	desc = "Water. Seems to be shallow."
	icon_state = "seashallow"
	move_delay = 3
	water_level = 30 // in centimeters
	salty = FALSE
	var/sickness = 1 //amount of toxins, from 0 to 3
	initial_flooring = /decl/flooring/water
	watertile = TRUE
	layer = WATER_LAYER

/turf/floor/beach/water/var/water_registry_index = 0

/turf/floor/beach/water/New()
	..()
	if (ground_placing)
		return
	water_turf_list += src
	water_registry_index = water_turf_list.len

/// Replacement invokes Del(), and list entries would otherwise follow the new turf.
/turf/floor/beach/water/Del()
	if (water_registry_index)
		var/last_index = water_turf_list.len
		var/turf/floor/beach/water/last_water = water_turf_list[last_index]
		water_turf_list[water_registry_index] = last_water
		last_water.water_registry_index = water_registry_index
		water_turf_list.Cut(last_index, last_index + 1)
		water_registry_index = 0
	..()

/turf/floor/beach/water/coastwater
	name = "coast water"
	desc = "lovely water hitting the coast line"
	icon_state = "beach"
	layer = TURF_LAYER // half of the picture is sand

/turf/floor/beach/water/coastwater/corner
	name = "coast water corner"
	desc = "lovely water hitting the coast line"
	icon_state = "beachcorner"

/turf/floor/beach/water/coastwater/layer
	name = "coast water"
	desc = "lovely water hitting the coast line"
	icon_state = "seashallow_edgesX"

/turf/floor/beach/water/shallowsaltwater
	name = "saltwater"
	salty = TRUE
	initial_flooring = /decl/flooring/water_salt

/turf/floor/beach/water/deep
	name = "deep water"
	icon_state = "seadeep"
	desc = "Water. Seems to be very deep, you cant see the bottom."
	water_level = 200
	density = FALSE
	initial_flooring = /decl/flooring/water_deep
	move_delay = 20

/turf/floor/beach/water/deep/saltwater/shipline
	icon_state = "ship_line"
	initial_flooring = /decl/flooring/water_deep_salt/shipline

/turf/floor/beach/water/deep/Crossed(atom/A)
	..()
	check_sinking(A)
/turf/floor/beach/water/deep/Entered(atom/movable/A)
	..()
	check_sinking(A)

/// Returns TRUE when O is sinkable and loose: not aboard a vehicle or aircraft.
/proc/obj_sinks_in_deep_water(obj/O)
	if (!O || QDELETED(O) || !O.sinkable || !isturf(O.loc))
		return FALSE
	if (aloft_aboard(O))
		return FALSE
	// Only things sink: never a tile's lighting overlay (moved onto a new
	// turf when a ship's deck turns back into sea), which left the water
	// behind her black.
	if (istype(O,/obj/structure/vehicleparts/axis) || istype(O, /obj/structure/vehicle) || istype(O, /obj/structure/fishing_cage) || istype(O, /obj/covers) || istype(O, /obj/structure/barricade) || istype(O, /obj/effect/sailing_effect))
		return FALSE
	if (istype(O, /obj/structure/vehicleparts/frame))
		var/obj/structure/vehicleparts/frame/F = O
		return isnull(F.axis)
	var/turf/T = O.loc
	if (T.vehicle_transforming && !QDELETED(T.vehicle_transforming) && ((O in T.vehicle_transforming.transporting) || (O in T.vehicle_transforming.components)))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.loc == T && F.axis && !vehicle_ground_leaves(O, T, F.axis) && O.craft_cargo() && O.modular_cargo_on(F) && F.axis.cargo_aboard_ok(O))
			return FALSE
	return TRUE

/turf/floor/beach/water/proc/check_sinking(atom/movable/A)
	if(iscovered())
		return
	// A low-water ford keeps what is dropped in it on the gravel (flood_fords.dm).
	if (river_ford_at(src))
		return
	if (A)
		if (isobj(A) && obj_sinks_in_deep_water(A))
			spawn(60)
				var/obj/O = A
				if (!obj_sinks_in_deep_water(O))
					return
				var/turf/TF = O.loc
				if (istype(TF,/turf/floor/beach/water/deep) && !TF.iscovered())
					// Down the water storeys it lies on the bottom instead (storey_sea_works.dm).
					if (sea_storey_sinks_to_bottom(O, TF))
						return
					qdel(O)
		if(istype(A, /mob/living))
			var/mob/living/ML = A
			if (ishuman(ML))
				var/mob/living/human/H = ML
				if (H.driver_vehicle)
					return
				if (istype(H.wear_suit, /obj/item/clothing/suit/lifejacket))
					return
			if (aloft_aboard(ML) || (vehicle_transforming && !QDELETED(vehicle_transforming) && (ML in vehicle_transforming.transporting)))
				return
			if (ML && ML.stat == DEAD && !ML.floats_when_dead()) // whales and seals float (whaling.dm)
				spawn(60)
					if (A && A.loc == src && !iscovered())
						qdel(A)
/turf/floor/beach/water/deep/jungle
	name = "deep jungle river"
	icon_state = "seashallow_jungle3"
	desc = "Water. Seems to be very deep, you cant see the bottom."
	water_level = 200
	density = FALSE
	initial_flooring = /decl/flooring/water_jungle3

/turf/floor/beach/water/deep/swamp
	name = "deep swamp"
	icon_state = "seashallow_swamp"
	desc = "Water. Seems to be very deep, you cant see the bottom."
	water_level = 200
	density = FALSE
	initial_flooring = /decl/flooring/water_swamp

/turf/floor/beach/water/deep/saltwater
	name = "deep saltwater"
	salty = TRUE
	initial_flooring = /decl/flooring/water_deep_salt

/turf/floor/beach/water/deep/saltwater/underwater
	name = "deep saltwater"
	icon_state = "underwater"
	layer = TURF_LAYER // seen from below, it mirrors nothing
	salty = TRUE
	initial_flooring = /decl/flooring/water_deep_underwater


/turf/floor/beach/water/deep/CanPass(atom/movable/mover)
	if (istype(mover, /obj/effect/effect/smoke))
		return TRUE
	else if (istype(mover, /obj/item/projectile))
		return TRUE
	// The deck of a submarine down the water storeys lies under it (naval/hull_sea_storeys.dm).
	else if (length(sea_dived_hulls) && sea_dived_blocks(src, mover))
		return FALSE
	else if (istype(mover, /mob) && !iscovered())
		// People can wade a low-water ford (flood_fords.dm); animals keep their own rule.
		if (!istype(mover, /mob/living/simple_animal) && river_ford_at(src))
			return TRUE
		if (istype(mover, /mob/living/simple_animal))
			var/mob/living/simple_animal/SA = mover
			if (SA.can_cross_deep_water())
				return TRUE
		if (ishuman(mover))
			var/mob/living/human/H = mover
			if(istype(H.wear_suit, /obj/item/clothing/suit/lifejacket))
				return TRUE
			// A sealed diver swims.
			if (H.seabed_diving_rating())
				return TRUE
			// Anyone else swims until they tire (swimming.dm).
			if (H.can_swim_deep())
				return TRUE
		return FALSE
	else
		return ..()

/turf/proc/iscovered()
	for(var/obj/covers/C in src.contents)
		return TRUE
	for (var/obj/structure/hydro_dam/HD in src.contents) // a dam's walkway (hydro_power.dm)
		return TRUE
	for (var/obj/structure/civ_generator/hydro_turbine/HT in src.contents)
		return TRUE
	for (var/obj/structure/vehicleparts/frame/ship/S in src.contents)
		return TRUE
	for(var/obj/structure/multiz/ladder/ST in src.contents)
		return TRUE
	for (var/obj/structure/vehicleparts/axis/ship/SA in src.contents)
		return TRUE
	for (var/obj/structure/vehicleparts/shipwheel/SW in src.contents)
		return TRUE
	for (var/obj/structure/vehicleparts/movement/sail/SM in src.contents)
		return TRUE
	for (var/obj/structure/vehicle/boat/B in src.contents)
		return TRUE
	for (var/obj/structure/vehicle/raft/R in src.contents)
		return TRUE
	return FALSE
/turf/floor/beach/water/swamp
	name = "swamp"
	move_delay = 3
	icon_state = "seashallow_swamp"
	sickness = 3
	initial_flooring = /decl/flooring/water_swamp

/turf/floor/beach/water/jungle
	name = "jungle river"
	move_delay = 5
	icon_state = "seashallow_jungle1"
	sickness = 2
	initial_flooring = /decl/flooring/water_jungle1

/turf/floor/beach/water/flooded
	name = "flooded riverbed"
	move_delay = 5
	icon_state = "seashallow_jungle2"
	sickness = 2
	initial_flooring = /decl/flooring/water_jungle2

/turf/floor/beach/water/proc/Extinguish(var/mob/living/L)
	if (istype(L))
		L.ExtinguishMob()
		L.fire_stacks = FALSE

/turf/floor/beach/water/ex_act(severity)
	return

/turf/floor/beach/water/ice
	name = "ice"
	icon_state = "seashallow_frozen"
	layer = TURF_LAYER // too rough to mirror
	move_delay = 0
	initial_flooring = /decl/flooring/water/ice
	/// Chunks of surface water ice left to harvest on a barren world (surface_mining.dm).
	var/barren_ice_remaining = 6

/turf/floor/beach/water/ice/salty
	name = "saltwater ice"
	initial_flooring = /decl/flooring/water/ice

/turf/floor/beach/sand/desert
	name = "desert sand"
	icon = 'icons/turf/beach.dmi'
	icon_state = "desert1"
	interior = FALSE
	stepsound = "dirt"
	is_diggable = TRUE
	available_sand = 2
	initial_flooring = /decl/flooring/desert

/turf/floor/beach/sand/desert/New()
	..()
	icon_state = "desert[rand(0,4)]"

/turf/floor/plating/concrete
	name = "concrete"
	icon = 'icons/turf/floors.dmi'
	icon_state = "concrete6"
	interior = FALSE

/turf/floor/plating/marble
	name = "raw marble floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "raw_marble0"
	interior = FALSE

/turf/floor/plating/marble/ornate
	name = "ornate marble floor"
	icon_state = "ornate_marble"

/turf/floor/plating/marble/grid
	name = "marble grid floor"
	icon_state = "marble_grid"

/turf/floor/plating/marble/raw
	name = "raw marble floor"
	icon_state = "raw_marble0"
	New()
		..()
		if (ground_placing)
			return
		icon_state = "raw_marble[rand(0,2)]"

/turf/floor/plating/marble/pink
	name = "pink marble floor"
	icon_state = "pink_marble0"
	New()
		..()
		if (ground_placing)
			return
		icon_state = "pink_marble[rand(0,2)]"

/turf/floor/plating/marble/black
	name = "black marble floor"
	icon_state = "black_marble0"
	New()
		..()
		if (ground_placing)
			return
		icon_state = "black_marble[rand(0,3)]"

/turf/floor/plating/marble/tile
	name = "marble tile floor"
	icon_state = "marble_tile0"
	New()
		..()
		if (ground_placing)
			return
		icon_state = "marble_tile[rand(0,2)]"

/turf/floor/plating/marble/decorative_tile
	name = "decorative marble tile floor"
	icon_state = "decorative_marble_tile0"
	New()
		..()
		if (ground_placing)
			return
		icon_state = "decorative_marble_tile[rand(0,2)]"

/turf/floor/plating/metro
	name = "Metro floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "metro"
	interior = FALSE

/turf/floor/plating/metroline
	name = "Metro floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "metroline"
	interior = FALSE

/turf/floor/plating/tiled
	name = "tiled floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "wooden_floor_s1"
	interior = TRUE
/turf/floor/plating/tiled/dark
	icon_state = "wooden_floor_s2"

/turf/floor/plating/tiled/darker
	icon_state = "wooden_floor_s3"

/turf/floor/plating/tiled/woodh
	icon_state = "wooden_floor_s4"

/turf/floor/plating/tiled/woodv
	icon_state = "wooden_floor_s5"

/turf/floor/plating/road
	name = "road"
	icon = 'icons/turf/floors.dmi'
	icon_state = "road_1"
	interior = FALSE

/turf/floor/plating/road/whiteline
	icon_state = "road_line"

/turf/floor/plating/road/yellowline
	icon_state = "road_yellowline"

/turf/floor/plating/road/yellowline_center
	icon_state = "road_center_yellowline"

/// The same line on a road that runs south to north.
/turf/floor/plating/road/yellowline_center/upright
	dir = EAST

/turf/floor/plating/concrete/New()
	..()
	if (ground_placing)
		return
	icon_state = pick("road_1","road_2","road_3")

/turf/floor/plating/concrete/New()
	..()
	if (ground_placing)
		return
	if (icon_state == "concrete2")
		icon_state = pick("concrete2", "concrete3")
		return
	if (icon_state == "concrete6")
		icon_state = pick("concrete6", "concrete7")
		return
	if (icon_state == "concrete10")
		icon_state = pick("concrete10", "concrete11")
		return

/turf/floor/plating/steel
	name = "steel plated floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "floor"
	interior = TRUE

/turf/floor/plating/dark
	name = "dark plating"
	icon = 'icons/turf/floors.dmi'
	icon_state = "dark"
	interior = TRUE

/turf/floor/plating/white
	name = "white plated floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "white"
	interior = TRUE

/turf/floor/plating/cobblestone
	name = "road"
	icon = 'icons/turf/floors.dmi'
	icon_state = "cobble_horizontal"
	interior = FALSE

/turf/floor/plating/stone_old
	name = "stone floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "stone_old"
	interior = FALSE

/turf/floor/plating/cobblestone/dark
	name = "road"
	icon = 'icons/turf/floors.dmi'
	icon_state = "cobble_horizontal_dark"
	interior = FALSE

/turf/floor/plating/cobblestone/vertical
	name = "road"
	icon = 'icons/turf/floors.dmi'
	icon_state = "cobble_vertical"
	interior = FALSE

/turf/floor/plating/cobblestone/vertical/dark
	name = "road"
	icon = 'icons/turf/floors.dmi'
	icon_state = "cobble_vertical_dark"
	interior = FALSE