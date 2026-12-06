/turf/floor/carpet
	name = "carpet"
	icon = 'icons/turf/flooring/carpet.dmi'
	icon_state = "carpet"
	initial_flooring = /decl/flooring/carpet

/turf/floor/wood
	name = "wooden floor"
	icon = 'icons/turf/floors.dmi'
	icon_state = "wood"
	initial_flooring = /decl/flooring/wood

/turf/floor/grass
	name = "wild grass"
	icon = 'icons/turf/floors.dmi'
	icon_state = "grass0"
	initial_flooring = /decl/flooring/grass
	is_diggable = TRUE
	uses_winter_overlay = TRUE
	may_become_muddy = TRUE

/turf/floor/grass/ex_act(severity)
	return

/turf/floor/grass/var/grass_registry_index = 0

/turf/floor/grass/New()
	..()
	grass_turf_list += src
	grass_registry_index = grass_turf_list.len
	icon_state = "grass[rand(0,3)]"

// BYOND calls Del(), rather than Destroy(), when a turf is replaced.
/turf/floor/grass/Del()
	// Swap-remove avoids a linear search and shifting the whole map's registry.
	if (grass_registry_index)
		var/last_index = grass_turf_list.len
		var/turf/floor/grass/last_grass = grass_turf_list[last_index]
		grass_turf_list[grass_registry_index] = last_grass
		last_grass.grass_registry_index = grass_registry_index
		grass_turf_list.Cut(last_index, last_index + 1)
		grass_registry_index = 0
	..()

/// Hook for planting something on this floor. Does nothing by default.
/turf/floor/proc/plant()
	return

// Natural map seeding: a tree only where it keeps clear of rock and doors.
/// Plants a tree of the given path on this floor if the spot is not crowded.
/turf/floor/proc/plant_tree(path)
	if (!tree_site_crowded(src))
		new path(src)

/turf/floor/beach/sand/desert/plant()
	if (locate(/obj/structure) in src)
		return
	if (locate(/obj/covers) in src)
		return
	if (locate(/obj/item) in src)
		return

	if (prob(3))
		new/obj/structure/wild/rock(src)
	else if (prob(1.5))
		new/obj/structure/wild/rock/basalt(src)
	else if (prob(1.5))
		plant_tree(/obj/structure/wild/palm)
	else if (prob(1))
		plant_tree(/obj/structure/wild/tree/dead_tree)
	else if (prob(1))
		plant_tree(/obj/structure/wild/tree/cactus)
	else if (prob(1))
		new/obj/structure/wild/tallgrass2(src)

/turf/floor/dirt/plant()
	if (istype(src, /turf/floor/dirt/burned) || istype(src, /turf/floor/dirt/dry_lava) || istype(src, /turf/floor/dirt/flooded) || istype(src, /turf/floor/dirt/ploughed) || istype(src, /turf/floor/dirt/underground))
		return
	if (locate(/obj/structure) in src)
		return
	if (locate(/obj/covers) in src)
		return
	if (locate(/obj/item) in src)
		return
	var/area/A = get_area(src)
	if (A.location == AREA_INSIDE)
		return
	if (prob(3))
		new/obj/structure/wild/rock(src)
	else if (prob(1.5))
		new/obj/structure/wild/rock/basalt(src)
	else
		switch(A.climate)
			if ("tundra")
				if(prob(1.5))
					new/obj/structure/wild/smallbush(src)
			if ("taiga")
				if(prob(2))
					new/obj/structure/wild/smallbush(src)
			if ("temperate")
				if(prob(3.5))
					new/obj/structure/wild/smallbush(src)
				else if(prob(4))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(1.5))
					new/obj/structure/wild/junglebush(src)
			if ("semiarid")
				if (prob(1.5))
					plant_tree(/obj/structure/wild/jungle/medpine)
				else if(prob(1))
					new/obj/structure/wild/smallbush(src)
				else if(prob(3))
					new/obj/structure/wild/tallgrass2(src)
				else if(prob(1))
					plant_tree(/obj/structure/wild/palm)
			if ("jungle")
				if(prob(2))
					new/obj/structure/wild/smallbush(src)
				else if(prob(7))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(1.5))
					new/obj/structure/wild/junglebush(src)
			if ("savanna")
				if(prob(2))
					new/obj/structure/wild/smallbush(src)
				else if(prob(7))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(1.5))
					new/obj/structure/wild/junglebush(src)
			if ("desert")
				if (prob(3))
					new/obj/structure/wild/rock(src)
				else if (prob(1.5))
					new/obj/structure/wild/rock/basalt(src)
				else if (prob(1))
					plant_tree(/obj/structure/wild/palm)
				else if (prob(0.5))
					plant_tree(/obj/structure/wild/tree/dead_tree)
				else if (prob(1.5))
					new/obj/structure/wild/tallgrass2(src)
				else if (prob(1)) // desert scrub: the only forage for desert seeds on seeded maps
					new/obj/structure/wild/smallbush(src)
/turf/floor/winter/grass/plant()
	if (locate(/obj/structure) in src)
		return
	if (locate(/obj/covers) in src)
		return
	if (locate(/obj/item) in src)
		return
	var/area/A = get_area(src)
	// Trees gather in groves: thick in grove cores, rare on open land (wild_forage.dm).
	var/grove = (A.climate in list("temperate", "taiga", "tundra", "jungle")) ? forest_grove_tree_factor(src) : 1
	if (prob(1))
		new/obj/structure/wild/rock(src)
	else if (prob(0.5))
		new/obj/structure/wild/rock/basalt(src)
	else
		switch(A.climate)
			if ("tundra")
				if (prob(3 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree/pine)
				else if(prob(1.5))
					new/obj/structure/wild/smallbush(src)
			if ("taiga")
				if (prob(9 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree/pine)
				else if(prob(2))
					new/obj/structure/wild/smallbush(src)
			if ("temperate")
				if (prob(9 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree)
				else if(prob(2.5))
					new/obj/structure/wild/smallbush(src)
				else if(prob(1))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(0.5))
					new/obj/structure/wild/junglebush(src)
	// Grove cores get a forest floor too: ferns, bushes, tall grass and forage.
	if (grove > 1)
		forest_grove_undergrowth(src)

/turf/floor/grass/plant()
	if (locate(/obj/structure) in src)
		return
	if (locate(/obj/covers) in src)
		return
	if (locate(/obj/item) in src)
		return
	var/area/A = get_area(src)
	// Trees gather in groves: thick in grove cores, rare on open land (wild_forage.dm).
	var/grove = (A.climate in list("temperate", "taiga", "tundra", "jungle")) ? forest_grove_tree_factor(src) : 1

	if (prob(1))
		new/obj/structure/wild/rock(src)
	else if (prob(0.5))
		new/obj/structure/wild/rock/basalt(src)
	else
		switch(A.climate)
			if ("tundra")
				if (prob(3 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree/pine)
				else if(prob(1.5))
					new/obj/structure/wild/smallbush(src)
			if ("taiga")
				if (prob(9 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree/pine)
				else if(prob(2))
					new/obj/structure/wild/smallbush(src)
			if ("temperate")
				if (prob(7 * grove))
					plant_tree(/obj/structure/wild/tree/live_tree)
				else if(prob(5))
					new/obj/structure/wild/smallbush(src)
				else if(prob(3))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(0.5))
					new/obj/structure/wild/junglebush(src)
				else if (prob(0.5))
					new/obj/structure/wild/flowers(src)
			if ("semiarid")
				if (prob(7))
					plant_tree(/obj/structure/wild/jungle/medpine)
				else if(prob(1))
					new/obj/structure/wild/smallbush(src)
				else if(prob(3))
					new/obj/structure/wild/tallgrass2(src)
				else if(prob(2))
					plant_tree(/obj/structure/wild/palm)
			if ("jungle")
				if (prob(9 * grove))
					plant_tree(/obj/structure/wild/jungle)
				else if(prob(2))
					if (prob(50))
						plant_tree(/obj/structure/wild/bamboo)
					else
						plant_tree(/obj/structure/wild/palm)
				else if(prob(3))
					new/obj/structure/wild/smallbush(src)
				else if(prob(5))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(0.5))
					new/obj/structure/wild/junglebush(src)
				else if(prob(1))
					plant_tree(/obj/structure/wild/largejungle)
				else if (prob(1))
					new/obj/structure/wild/flowers(src)
			if ("savanna")
				if (prob(3))
					plant_tree(/obj/structure/wild/jungle/acacia)
				else if(prob(3))
					new/obj/structure/wild/smallbush(src)
				else if(prob(5))
					new/obj/structure/wild/tallgrass(src)
				else if(prob(0.5))
					new/obj/structure/wild/junglebush(src)
	// Grove cores get a forest floor too: ferns, bushes, tall grass and forage.
	if (grove > 1)
		forest_grove_undergrowth(src)

/turf/floor/dirt
	name = "dirt"
	icon = 'icons/turf/floors.dmi'
	icon_state = "dirt"
	uses_winter_overlay = TRUE
	may_become_muddy = TRUE
	available_dirt = 3
	is_diggable = TRUE
	var/soil_nutrition = 150
	var/max_soil_nutrition = 150
	var/min_soil_nutrition = 0
	initial_flooring = /decl/flooring/dirt

// Recovery runs from the shared soil_recovery process (code/processes/soil_recovery.dm)
// instead of one sleeping spawn chain per dirt turf: Gaia has ~134k dirt turfs
// and each chain held about 400 bytes of closure and token for the whole round.
// A turf is only registered while its nutrition is below the maximum.
/turf/floor/dirt/var/tmp/soil_recovery_index = 0
/turf/floor/dirt/var/tmp/soil_recovery_deadline = null

/turf/floor/dirt/New()
	if (building_allocating_z && z == building_allocating_z)
		return ..()
	soil_recovery_schedule() // Starts soil nutrition recovery for depleted soil
	return ..()

/turf/floor/dirt/Del()
	soil_recovery_unregister()
	..()

/turf/floor/dirt/Destroy()
	soil_recovery_unregister()
	..()

/turf/floor/dirt/after_load()
	..()
	soil_recovery_unregister()
	soil_recovery_schedule()

/turf/floor/dirt/persistence_runtime_var(key)
	if (key == "soil_recovery_index" || key == "soil_recovery_deadline")
		return TRUE
	return ..()

// Queue a recovery step; depleted soil recovers every 20 minutes. The first
// wait is spread over a whole period so turfs registered together do not all
// wake in the same second.
/// Schedules this dirt's soil nutrition to recover after delay, or a random delay if none is given.
/turf/floor/dirt/proc/soil_recovery_schedule(delay)
	if (soil_nutrition >= max_soil_nutrition)
		return
	if (isnull(delay))
		delay = rand(1, rand(12000,12010))
	soil_recovery_deadline = world.time + delay
	if (!soil_recovery_index)
		soil_recovery_pending += src
		soil_recovery_index = soil_recovery_pending.len

// Swap-remove avoids a linear search through the pending registry.
/// Removes this dirt from the pending soil recovery list.
/turf/floor/dirt/proc/soil_recovery_unregister()
	if (!soil_recovery_index)
		return
	var/last_index = soil_recovery_pending.len
	if (soil_recovery_index <= last_index && soil_recovery_pending[soil_recovery_index] == src)
		var/turf/floor/dirt/last_dirt = soil_recovery_pending[last_index]
		soil_recovery_pending[soil_recovery_index] = last_dirt
		if (istype(last_dirt))
			last_dirt.soil_recovery_index = soil_recovery_index
		soil_recovery_pending.Cut(last_index, last_index + 1)
	else
		soil_recovery_pending -= src
	soil_recovery_index = 0
	soil_recovery_deadline = null

// Tilling changes the surface, not the amount of dirt or the health of the soil.
/// Turns this turf into a field of field_type, carrying over its soil. Returns the new turf.
/turf/proc/till_into_field(field_type)
	var/turf/floor/dirt/soil = src
	if (!istype(soil) || type == field_type)
		return ChangeTurf(field_type)

	var/dirt_stock = soil.available_dirt
	var/nutrition = soil.soil_nutrition
	var/recovery_delay = null
	if (!isnull(soil.soil_recovery_deadline))
		recovery_delay = max(0, soil.soil_recovery_deadline - world.time)
	// The registry entry belongs to the old soil. Retire it before replacing
	// the turf so the new one is registered with its own index.
	soil.soil_recovery_unregister()
	var/turf/floor/dirt/ploughed/field = ChangeTurf(field_type)
	if (!istype(field))
		return field
	field.available_dirt = dirt_stock
	field.soil_nutrition = nutrition
	if (!isnull(recovery_delay))
		field.soil_recovery_schedule(recovery_delay)
	return field

// One recovery step, called by the process once the deadline has passed.
/// Restores some soil nutrition if no farming plant grows here.
/turf/floor/dirt/proc/soil_nutrition_recover()
	if(soil_nutrition < max_soil_nutrition)
		if (!locate(/obj/structure/farming/plant) in src) // Soil recovers when no farming plants
			var/nutrition_to_be_recovered = rand(20, 40)
			if(soil_nutrition + nutrition_to_be_recovered > max_soil_nutrition)
				soil_nutrition = max_soil_nutrition
			else
				soil_nutrition += nutrition_to_be_recovered
	if (soil_nutrition >= max_soil_nutrition)
		soil_recovery_unregister()
	else
		soil_recovery_schedule(rand(12000,12010)) // Every 20 minutes the soil will recover.

/turf/floor/dirt/examine(mob/user)
	if (get_dist(src, user) <= 1)
		if (soil_nutrition >= 130)
			to_chat(user, "<span class='notice'>The soil looks very alive and the plants will grow very easily.</span>")
		else if (soil_nutrition >= 80)
			to_chat(user, "<span class='notice'>The soil looks alive, plants would grow very well.</span>")
		else if (soil_nutrition >= 25)
			to_chat(user, "<span class='notice'>The soil seems half dead and the plants would not develop as well as they should.</span>")
		else if (soil_nutrition > 0)
			to_chat(user, "<span class='notice'>The soil looks pretty dead and the plants would have a tough time growing.</span>")
		else
			to_chat(user, "<span class='notice'>The soil looks dead and plants would hardly grow.</span>")
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.getStatCoeff("farming")>= 2.2)
			to_chat(user, "[src]'s nutrition level is at <b>[soil_nutrition]/[max_soil_nutrition]</b>.")
	return ..()

/turf/floor/space
	name = "space"
	icon = 'icons/turf/floors.dmi'
	icon_state = "space"
	uses_winter_overlay = FALSE
	may_become_muddy = FALSE
	is_diggable = FALSE
	initial_flooring = /decl/flooring/dirt/space

/turf/floor/dirt/dark_dirt
	name = "dark dirt"
	desc = "Darker than normal dirt, spooky."
	icon = 'icons/turf/floors.dmi'
	icon_state = "dark_dirt"
	is_diggable = FALSE
	uses_winter_overlay = FALSE
	may_become_muddy = FALSE
//	flags = TURF_HAS_EDGES

/turf/floor/dirt/flooded
	name = "flood plains dirt"
	icon = 'icons/turf/floors.dmi'
	icon_state = "flood_dirt"
	desc = "A fertile dirt patch, flooded during the wet season."
	uses_winter_overlay = FALSE
	may_become_muddy = TRUE
	available_dirt = 3
	is_diggable = TRUE
	initial_flooring = /decl/flooring/flooded

/turf/floor/dirt/winter
	name = "snowy dirt"
	icon = 'icons/turf/snow.dmi'
	icon_state = "dirt"
	uses_winter_overlay = TRUE
	may_become_muddy = TRUE
	available_snow = 2
	available_dirt = 0
	is_diggable = TRUE
	initial_flooring = /decl/flooring/snow_dirt

/turf/floor/dirt/dry_lava
	name = "dried lava"
	icon_state = "lava_dry"
	uses_winter_overlay = FALSE
	may_become_muddy = TRUE
	available_dirt = 0
	is_diggable = TRUE
	initial_flooring = /decl/flooring/dirt/dry_lava

/turf/floor/dirt/burned
	name = "burnt ground"
	icon_state = "burned_dirt"
	uses_winter_overlay = TRUE
	may_become_muddy = TRUE
	available_dirt = 1
	is_diggable = TRUE
	initial_flooring = /decl/flooring/dirt/burned

/turf/floor/dirt/underground
	name = "underground rock"
	icon = 'icons/turf/walls.dmi'
	icon_state = "rocky"
	desc = "This space is blocked off by soft earth and rocks. Can be mined."
	uses_winter_overlay = FALSE
	may_become_muddy = TRUE
	available_dirt = 0
	is_diggable = FALSE
	is_mineable = TRUE
	opacity = TRUE
	density = TRUE
	initial_flooring = /decl/flooring/dirt/underground
	New()
		..()

/turf/floor/dirt/underground/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		var/design = null
		if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, "<span class = 'warning'>You need to have a hammer in one of your hands to use a chisel.</span>")
			return
		else
			var/carving_state = icon_state
			var/list/designs = list(
				list(picker_option("Smooth", "A clean, flat stone face.", list(icon, "b_stone_wall"), list("About 6 s"), null, "smooth")),
				list(picker_option("Cave", "A rough cave-rock face.", list(icon, "rocky"), list("About 6 s"), null, "cave")),
				list(picker_option("Underground Cave", "A natural underground rock face.", list(icon, "rock"), list("About 6 s"), null, "undercave")),
				list(picker_option("Brick", "A cut-stone brick pattern.", list(icon, "b_brick_stone_wall"), list("About 6 s"), null, "brick")),
				list(picker_option("Cobbled", "A pattern of piled stones.", list(icon, "b_cobbled_stone_wall"), list("About 6 s"), null, "cobbled")),
				list(picker_option("Tiled", "An even, tiled stone pattern.", list(icon, "b_tiled_stone_wall"), list("About 6 s"), null, "tiled")))
			design = pick_option(H, "What design do you want to carve?", "Carving", designs)
			if (isnull(design) || QDELETED(src) || QDELETED(W) || !H.Adjacent(src) || W.loc != H || (W != H.l_hand && W != H.r_hand) || icon_state != carving_state)
				return
			if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
				return
			visible_message("<span class='danger'>[user] starts to chisel a design!</span>", "<span class='danger'>You start chiseling a design.</span>")
			playsound(src,'sound/effects/pickaxe.ogg',60,1)
			if (do_after(user, 60, src))
			//Designs possible are "smooth", "cave", "brick", "cobbled", "tiled"
				if(design == "smooth")
					src.icon_state = "b_stone_wall"
					src.name = "stone wall"
					src.desc = "A cave wall carved smooth."
				else if(design == "cave")
					src.icon_state = "rocky"
					src.name = "underground cave wall"
					src.desc = "A cave wall."
				else if(design == "undercave")
					src.icon_state = "rock"
					src.name = "cave wall"
					src.desc = "A cave wall."
				else if(design == "brick")
					src.icon_state = "b_brick_stone_wall"
					src.name = "stone brick wall"
					src.desc = "A cave wall carved to look like its made of stone bricks."
				else if(design == "cobbled")
					src.icon_state = "b_cobbled_stone_wall"
					src.name = "cobbled stone wall"
					src.desc = "A cave wall carved to look like piled up stones."
				else if(design == "tiled")
					src.icon_state = "b_tiled_stone_wall"
					src.name = "tiled stone wall"
					src.desc = "A cave wall carved to have a tiled stone pattern."
				return
	..()

/turf/floor/dirt/underground/sandy
	name = "sandy underground rock"
	icon = 'icons/turf/walls.dmi'
	icon_state = "sandyrocky"
	desc = "This space is blocked off by soft earth and sandy stones. Can be mined."
	New()
		..()
/turf/floor/dirt/underground/sandy/attackby(obj/item/W as obj, mob/user as mob)
	if(is_tool(W, TOOL_CHISEL))
		to_chat(user, "The sandy rock is too brittle to carve!")
		return//Temp until I feel like improving chisel system.
	..()
/turf/floor/dirt/underground/icy
	name = "icy underground rock"
	icon = 'icons/turf/walls.dmi'
	icon_state = "icyrocky"
	desc = "This space is blocked off by frozen earth and rocks. Can be mined."
	New()
		..()

/turf/floor/dirt/underground/icy/rock
	name = "icy rock"

/turf/floor/dirt/underground/icy/attackby(obj/item/W as obj, mob/user as mob)
	if(is_tool(W, TOOL_CHISEL))
		to_chat(user, "The frozen rock is too hard to carve!")
		return //Temp until I feel like improving chisel system.
	..()

/turf/floor/dirt/underground/empty
	name = "rock debris"
	icon_state = "rock_debris1"

/turf/floor/dirt/underground/empty/New()
	..()
	icon_state = "rock_debris[rand(1,2)]"

/// Clears the mined-out debris on this tile, replacing it with ground that suits the local climate.
/turf/floor/dirt/underground/empty/proc/mining_clear_debris()
	var/area/A = get_area(get_turf(src))
	if(map.ID == MAP_NOMADS_DESERT)
		ChangeTurf(/turf/floor/dirt/dust)
	else if (A.climate == "jungle" || A.climate == "savanna")
		ChangeTurf(/turf/floor/dirt/jungledirt)
	else
		ChangeTurf(/turf/floor/dirt)

/turf/floor/dirt/fertile
	soil_nutrition = 150

/turf/floor/dirt/medium_fertile
	soil_nutrition = 50

/turf/floor/dirt/infertile
	soil_nutrition = 0

/turf/floor/dirt/ploughed
	name = "ploughed field"
	icon = 'icons/turf/floors.dmi'
	icon_state = "dirt_ploughed"
	is_plowed = TRUE
	initial_flooring = /decl/flooring/dirt/ploughed
	// The ploughed flooring shares the dirt edge sprites (icon_base "dirt").
	// Without this the floor icon update draws plain dirt over the furrows.
	overrided_icon_state = "dirt_ploughed"

// Saves made while the furrows were hidden recorded icon_state "dirt".
/turf/floor/dirt/ploughed/after_load()
	..()
	if (overrided_icon_state)
		icon_state = overrided_icon_state

/turf/floor/dirt/ploughed/fertile
	soil_nutrition = 150

/turf/floor/dirt/ploughed/medium_fertile
	soil_nutrition = 50

/turf/floor/dirt/ploughed/infertile
	soil_nutrition = 0

/turf/floor/dirt/ploughed/flooded
	name = "ploughed field"
	icon = 'icons/turf/floors.dmi'
	icon_state = "flood_dirt_ploughed"
	is_plowed = TRUE
	initial_flooring = /decl/flooring/dirt/ploughed
	overrided_icon_state = "flood_dirt_ploughed"

/turf/floor/dirt/dust
	name = "dry dirt"
	icon = 'icons/turf/floors.dmi'
	icon_state = "dust"
	interior = FALSE
	stepsound = "dirt"
	available_dirt = 2
	may_become_muddy = FALSE
	is_diggable = TRUE
	initial_flooring = /decl/flooring/dust

/turf/floor/dirt/jungledirt
	name = "dirt"
	icon = 'icons/turf/floors.dmi'
	icon_state = "dirt"
	interior = FALSE
	stepsound = "dirt"
	available_dirt = 2
	may_become_muddy = TRUE
	is_diggable = TRUE
	initial_flooring = /decl/flooring/dirt


/turf/floor/mining
	name = "minerals"
	icon = 'icons/turf/floors.dmi'
	icon_state = "minerals"
	interior = FALSE
	stepsound = "dirt"
	available_dirt = 2
	may_become_muddy = TRUE
	is_diggable = FALSE
	initial_flooring = null