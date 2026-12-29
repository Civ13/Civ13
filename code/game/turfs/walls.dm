var/list/global/wall_cache = list()

/// A solid tile that blocks movement and sight, built from a material.
///
/// Tracks damage and the material it is made of, and smooths its icon against neighbouring walls.
/turf/wall
	name = "wall"
	desc = "A huge chunk of metal used to separate rooms."
	icon = 'icons/turf/wall_masks.dmi'
	icon_state = "generic"
	opacity = TRUE
	has_opaque_atom = TRUE
	density = TRUE
	heat_capacity = 312500 //a little over 5 cm thick , 312500 for TRUE m by 2.5 m by 0.25 m plasteel wall
	plane = GAME_PLANE
	var/damage = FALSE
	var/damage_overlay = FALSE
	var/global/damage_overlays[16]
	var/can_open = FALSE
	var/initial_material = DEFAULT_WALL_MATERIAL
	var/material/material
	var/last_state
	var/hitsound = 'sound/weapons/Genhit.ogg'

/// Returns the active material datum, resolving initial_material lazily when streamed ground left the wall unmodified.
/turf/wall/proc/effective_material()
	if (material)
		return material
	if (initial_material)
		return get_material_by_name(initial_material)
	return null

/// Extracts ricochet angle's tan if ischance = 1.
/// In other case it just makes bullets and lazorz go where they're supposed to.
/turf/wall/proc/bullet_ricochet(var/obj/item/projectile/Proj, var/ischance = 0)
	if(Proj.starting)
		var/turf/curloc = get_turf(src)
		if (!curloc)
			return
		if(!ischance && ((curloc.x == Proj.starting.x) || (curloc.y == Proj.starting.y)))
			var/random_value = pick(-1, 0, 1)
			var/critical_x = Proj.starting.x + random_value
			var/critical_y = Proj.starting.y + random_value
			Proj.redirect(critical_x, critical_y, curloc, src)
			visible_message(SPAN_DANGER("\The [Proj] ricochets from the surface of \the [src]!"))
			playsound(curloc, "ric_sound", 50, TRUE, -2)
			return
		var/check_x0 = 32 * curloc.x
		var/check_y0 = 32 * curloc.y
		var/check_x1 = 32 * Proj.starting.x
		var/check_y1 = 32 * Proj.starting.y
		var/check_x2 = 32 * Proj.original.x
		var/check_y2 = 32 * Proj.original.y
		var/corner_x0 = check_x0
		var/corner_y0 = check_y0
		if(check_y0 - check_y1 > 0)
			corner_y0 = corner_y0 - 16
		else
			corner_y0 = corner_y0 + 16
		if(check_x0 - check_x1 > 0)
			corner_x0 = corner_x0 - 16
		else
			corner_x0 = corner_x0 + 16
		// Checks if original is lower or upper than line connecting proj's starting and wall
		// In specific coordinate system that has wall as (0,0) and 'starting' as (r, 0), where r > 0.
		// So, this checks whether 'original's' y-coordinate is positive or negative in new c.s.
		// In order to understand, in which direction bullet will ricochet.
		// Actually new_y isn't y-coordinate, but it has the same sign.
		var/new_y = (check_y2 - corner_y0) * (check_x1 - corner_x0) - (check_x2 - corner_x0) * (check_y1 - corner_y0)
		// Here comes the thing which differs two situations:
		// First - bullet comes from north-west or south-east, with negative func value. Second - NE or SW.
		var/new_func = (corner_x0 - check_x1) * (corner_y0 - check_y1)
		// Added these wall things because my original code works well with one-tiled walls, but ignores adjacent turfs which in my current opinion was pretty wrong.
		var/wallnorth = 0
		var/wallsouth = 0
		var/walleast = 0
		var/wallwest = 0
		for (var/turf/wall/W in range(2, curloc))
			var/turf/tempwall = get_turf(W)
			if (tempwall.x == curloc.x)
				if (tempwall.y == (curloc.y - 1))
					wallnorth = 1
				else if (tempwall.y == (curloc.y + 1))
					wallsouth = 1
			if (tempwall.y == curloc.y)
				if (tempwall.x == (curloc.x + 1))
					walleast = 1
				else if (tempwall.x == (curloc.x - 1))
					wallwest = 1
		if((wallnorth || wallsouth) && ((Proj.starting.y - curloc.y)*(wallsouth - wallnorth) >= 0))
			if(!ischance)
				Proj.redirect(round(check_x1 / 32), round((2 * check_y0 - check_y1)/32), curloc, src)
				visible_message(SPAN_DANGER("\The [Proj] ricochets from the surface of \the [src]!"))
				playsound(curloc, "ric_sound", 50, TRUE, -2)
				return
			else
				return abs((check_y0 - check_y1) / (check_x0 - check_x1))
		if((walleast || wallwest) && ((Proj.starting.x - curloc.x)*(walleast-wallwest) >= 0))
			if(!ischance)
				Proj.redirect(round((2 * check_x0 - check_x1) / 32), round(check_y1 / 32), curloc, src)
				visible_message(SPAN_DANGER("\The [Proj] ricochets from the surface of \the [src]!"))
				playsound(curloc, "ric_sound", 50, TRUE, -2)
				return
			else
				return abs((check_x0 - check_x1) / (check_y0 - check_y1))
		if((new_y * new_func) > 0)
			if(!ischance)
				Proj.redirect(round((2 * check_x0 - check_x1) / 32), round(check_y1 / 32), curloc, src)
				visible_message(SPAN_DANGER("\The [Proj] ricochets from the surface of \the [src]!"))
				playsound(curloc, "ric_sound", 50, TRUE, -2)
			else
				return abs((check_x0 - check_x1) / (check_y0 - check_y1))
		else
			if(!ischance)
				Proj.redirect(round(check_x1 / 32), round((2 * check_y0 - check_y1)/32), curloc, src)
				visible_message(SPAN_DANGER("\The [Proj] ricochets from the surface of \the [src]!"))
				playsound(curloc, "ric_sound", 50, TRUE, -2)
			else
				return abs((check_y0 - check_y1) / (check_x0 - check_x1))
		return

/turf/wall/void
	icon_state = "void"
	damage = -100000

/turf/wall/rockwall
	name = "cave wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "rock"
	initial_material = null
	layer = TURF_LAYER + 0.02 // above lifts
	desc = "A massive slab of rock in the shape of a wall."

/turf/wall/rockwall/lavaspawner

/turf/wall/rockwall/attackby(obj/item/W as obj, mob/user as mob)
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

/// Walls always hide the stuff below them.
/turf/wall/levelupdate()
	for (var/obj/O in src)
		O.hide(1)

var/global/wall_bulk_placement = FALSE

// While the compiled map is placed, walls only note that they want joining. Each
// new wall used to rejoin all its neighbours, about nine joins for every wall.
var/global/wall_joins_deferred = TRUE
var/global/list/wall_joins_waiting = null // wall turf = TRUE

/// Joins every wall that waited while the map was placed, once each, and ends the wait. Returns how many.
/proc/release_wall_joins()
	. = 0
	wall_joins_deferred = FALSE
	var/list/waiting = wall_joins_waiting
	wall_joins_waiting = null
	for (var/turf/wall/W in waiting)
		W.check_relatives(TRUE, FALSE)
		.++
		// A wall that never asks for itself, such as rock, still joins the ones that do.
		for (var/checkdir in cardinal)
			var/turf/wall/T = get_step(W, checkdir)
			if (istype(T) && !waiting[T] && W.can_join_with(T))
				T.check_relatives(TRUE, FALSE)

/turf/wall/New(var/newloc, var/materialtype)
	..(newloc)
	turf_base_new()
	if (ground_placing && !istype(src, /turf/wall/rockwall) && (!materialtype || materialtype == initial_material))
		if (icon != 'icons/turf/wall_masks.dmi')
			icon_state = "blank"
		return // Streamed ground resolves initial_material lazily and smooths walls in one pass (streamed_ground.dm).
	if (!istype(src, /turf/wall/rockwall))
		icon_state = "blank"
		if (!materialtype)
			materialtype = initial_material || DEFAULT_WALL_MATERIAL
		material = get_material_by_name(materialtype)
		update_material()
		hitsound = material.hitsound
	else
		icon = 'icons/turf/walls.dmi'
		icon_state = "rock"

	// A bulk placer (the zombie city generator) refreshes the level's
	// overlays once after placing thousands of walls instead of per wall.
	if (!wall_bulk_placement)
		// Queued, so a row of walls placed at once refreshes each tile once.
		for (var/atom/movable/lighting_overlay/L in view(7*3, src))
			L.queue_update()

/turf/wall/Del()
	if (wall_bulk_placement)
		return ..()
	for (var/obj/roof/R in range(2, src))
		R.collapse_check()
	building_recheck_storeys_above(src)
	return ..()

/turf/wall/Destroy()
	dismantle_wall(null,null,1)
	for (var/atom/movable/lighting_overlay/L in view(7*3, src))
		L.update_overlay()
	..()

/turf/wall/bullet_act(var/obj/item/projectile/Proj)
	var/proj_damage = Proj.get_structure_damage()

	//cap the amount of damage, so that things like emitters can't destroy walls in one hit.
	var/damage = min(proj_damage, 100)

	take_damage(damage)
	return

/turf/wall/hitby(AM as mob|obj, var/speed=THROWFORCE_SPEED_DIVISOR)
	..()
	if (ismob(AM))
		return

	var/tforce = AM:throwforce * (speed/THROWFORCE_SPEED_DIVISOR)
	if (tforce < 15)
		return

	take_damage(tforce)

//Appearance
/turf/wall/examine(mob/user)
	. = ..(user)
	var/material/M = effective_material()
	if (!damage && M)
		to_chat(user, "<span class='notice'>It looks fully intact.</span>")
	else
		if (M)
			var/dam = damage / M.integrity
			if (dam <= 0.3)
				to_chat(user, "<span class='warning'>It looks slightly damaged.</span>")
			else if (dam <= 0.6)
				to_chat(user, "<span class='warning'>It looks moderately damaged.</span>")
			else
				to_chat(user, "<span class='danger'>It looks heavily damaged.</span>")
//Damage

/// Adds dam to the wall's damage and refreshes its damage state.
/turf/wall/proc/take_damage(dam)
	if (dam)
		damage = max(0, damage + dam)
		update_damage()
	return

/// Dismantles the wall when damage reaches its material integrity, otherwise updates its icon.
/turf/wall/proc/update_damage()

	var/material/M = effective_material()
	var/cap = M ? M.integrity : 150

	if (damage >= cap)
		dismantle_wall()
	else
		update_icon()

	return

/turf/wall/fire_act(temperature)
	burn(temperature)
/// Destroys this wall, ejecting its contents and turning it into a destroyed turf.
/turf/wall/proc/dismantle_wall(var/devastated, var/explode, var/no_product)

	for (var/obj/O in contents) //Eject contents!
		O.loc = src

	material = get_material_by_name("placeholder")
	//update_connections(1)
	update_icon()
	become_destroyed_turf()

/turf/wall/ex_act(severity)
	switch(severity)
		if (1.0, 2.0)
			var/material/M = effective_material()
			if (!M || M.integrity < 400)
				become_destroyed_turf()
			else
				dismantle_wall(1,1)
		if (3.0)
			take_damage(rand(50, 100))

/// Burns the wall at the given temperature, destroying it if its material burns and spreading fire to nearby walls.
/turf/wall/proc/burn(temperature)
	var/material/M = effective_material()
	if (M && M.combustion_effect(src, temperature, 0.7))
		spawn(2)
			become_destroyed_turf()
			for (var/turf/wall/W in range(3,src))
				W.burn((temperature/4))