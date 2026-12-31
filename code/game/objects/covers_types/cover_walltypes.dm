///////////////////////////////COVER WALL BORDERS//////////////////////////////
/obj/covers/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, src:adjusts, src:base_icon_state, update_self, update_others)

/obj/covers/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	// Joined windows (window_joined.dm) of this wall's family.
	if (wall && adjusts && joined_window_family(W) == base_icon_state)
		return TRUE
	return FALSE

/obj/covers/update_icon()
	..()
	check_relatives(1,1)
	overlays.Cut()
	if (finish_color)
		var/image/F = finish_overlay(finish_color, finish_faded())
		if (F)
			overlays += F
	else if (wall_surface)
		// Wallpaper or tiles, masked to the wall's shape (wallpaper.dm).
		var/list/surface = wall_surface_overlays()
		if (surface)
			overlays += surface
	else if (wall_plaster)
		// Bare plaster shows its own tone through the finish wash (wall_layers.dm).
		var/image/P = finish_overlay(wall_plaster_color(wall_plaster), FALSE)
		if (P)
			overlays += P
	overlays |= bullethole_overlays
	if (moldy>0)
		overlays += image(icon = 'icons/turf/walls.dmi', icon_state = "mold[moldy]", layer = src.layer+0.02)
	// Weathering (cracked) or impact damage, whichever shows more.
	var/crack_stage = max(cracked, impact_crack_stage())
	if (crack_stage > 0)
		overlays += image(icon = 'icons/turf/walls.dmi', icon_state = "cracks[crack_stage]", layer = src.layer+0.01)
/obj/covers/New()
	..()
	register_seasonal_construction()
	check_relatives(1,1)

/obj/covers/Destroy()
	var/turf/wall_site = wall && isturf(loc) ? loc : null
	if (power_point_barrier(src))
		power_point_barrier_changed(get_turf(src))
	unregister_seasonal_construction()
	if (wall)
		for (var/obj/roof/R in range(2, src))
			R.collapse_check()
	// A wall, or a foundation floor under one, also holds the storeys above.
	if (wall || !building_open_turf(get_turf(src)))
		building_recheck_storeys_above(src)
	building_remove_roof()
	var/turf/floor_site = !wall && isturf(loc) ? loc : null
	if (!wall)
		check_relatives(0,1)
	..()
	if (floor_site)
		canopy_recheck_tile(floor_site)
	// Cover joins live on nearby objects. Turfs maintain their own tile networks.
	if (wall_site)
		for (var/direction in cardinal)
			var/turf/neighbor = get_step(wall_site, direction)
			if (!neighbor)
				continue
			for (var/atom/movable/part in neighbor) // any storey: joins cross storeys, as at creation
				if (!QDELETED(part) && part.can_join_with(src))
					part.check_relatives(1, 0)

/// Adds a random bullet hole mark to this wall, up to 13.
/obj/covers/proc/new_bullethole()
	if (bullethole_count.len >= 13)
		return
	if (!wall)
		return
	var/list/opts = list(1,2,3,4,5,6,7,8,9,10,11,12,13)
	for(var/i in bullethole_count)
		opts -= i
	if (isemptylist(opts))
		return
	var/chnum = pick(opts)
	var/tmp_bullethole = image(icon = 'icons/turf/walls.dmi', icon_state = "bullethole[chnum]", layer = src.layer+0.01)
	bullethole_overlays += tmp_bullethole
	bullethole_count += list(chnum)
	update_icon()

////////////////////////////////////////////////////////////

/* Wood Walls*/

/obj/covers/wood_wall
	name = "soft wood wall"
	desc = "A wood wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_wood_wall"
	passable = FALSE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 4
	layer = 3
	health = 300
	wall = TRUE
	explosion_resistance = 5
	material = "Wood"
	hardness = 75

/obj/covers/wood_wall/nonadjustable
	icon_state = "new_wood0"
	base_icon_state = "new_wood"
	adjusts = FALSE

/obj/covers/wood_wall/adjustable
	icon_state = "woodwall0"
	base_icon_state = "woodwall"
	adjusts = TRUE

/obj/covers/wood_wall/abashiri
	icon_state = "abashiri0"
	base_icon_state = "abashiri"
	adjusts = TRUE
	health = 400
	explosion_resistance = 6
	mergewith = list(/obj/structure/window/classic/abashiri,/obj/structure/window_frame/abashiri,/turf/wall/abashiri,/obj/covers/wood_wall/abashiri)
/obj/covers/wood_wall/abashiri/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
/obj/covers/wood_wall/medieval
	name = "medieval wall"
	desc = "A dark-ages wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "medieval0"
	base_icon_state = "medieval"
	health = 330
	adjusts = TRUE
	mergewith = list(/obj/structure/window/classic/medieval,/obj/structure/window_frame/medieval,/obj/covers/wood_wall/medieval)
/obj/covers/wood_wall/medieval/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE

/obj/covers/wood_wall/medieval/x
	name = "medieval wall crossbeam"
	desc = "A dark-ages wall with an x shaped support."
	icon = 'icons/turf/walls.dmi'
	icon_state = "medieval_wall_x"
	health = 335

/obj/covers/wood_wall/medieval/y/r
	name = "medieval wall crossbeam"
	desc = "A dark-ages wall with a slanted support."
	icon = 'icons/turf/walls.dmi'
	icon_state = "medieval_wall_y1"
	health = 335

/obj/covers/wood_wall/medieval/y/l
	name = "medieval wall crossbeam"
	desc = "A dark-ages wall with a slanted support."
	icon = 'icons/turf/walls.dmi'
	icon_state = "medieval_wall_y2"
	health = 335

/obj/covers/wood_wall/dark
	name =  "dark soft wood wall"
	icon_state = "oldwood0"
	base_icon_state = "oldwood"
	adjusts = TRUE

/* Asia-Themed Walls - End*/

/obj/covers/wood_wall/oriental
	name = "oriental wall"
	desc = "An east-oriental style wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental"
	health = 330

/obj/covers/wood_wall/oriental/b
	name = "braced oriental wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "orientalb"
	health = 335

/obj/covers/wood_wall/oriental/doorway
	name = "oriental doorway"
	desc = "An east-oriental style doorway."
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental-door"
	density = FALSE
	opacity = FALSE
	health = 335

/obj/covers/wood_wall/oriental/twop
	name = "two panelled oriental wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental_twop"
	health = 330

/obj/covers/wood_wall/oriental/twop/b
	name = "two panelled braced oriental wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental_twopb"
	health = 335

/obj/covers/wood_wall/oriental/threep
	name = "three panelled oriental wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental_threep"
	health = 330

/obj/covers/wood_wall/oriental/threep/b
	name = "three panelled braced oriental wall"
	icon = 'icons/turf/walls.dmi'
	icon_state = "oriental_threepb"
	health = 335

/obj/covers/wood_wall/shoji
	name = "shoji wall"
	desc = "A shoji paper wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "shoji_wall2"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 3
	layer = 3
	health = 70
	wall = TRUE
	explosion_resistance = 1
	material = "Wood"
	hardness = 30

/obj/covers/wood_wall/shoji_divider
	name = "shoji dividing wall"
	desc = "A shoji paper wall. This one is more meant to divide rooms."
	icon = 'icons/turf/walls.dmi'
	icon_state = "shoji_wall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 3
	layer = 3
	health = 50
	wall = TRUE
	explosion_resistance = 1
	material = "Wood"
	hardness = 20

/obj/covers/wood_wall/bamboo
	name = "bamboo wall"
	desc = "A wall made from bamboo."
	icon = 'icons/obj/bamboostuff.dmi'
	icon_state = "bamboo"
	health = 230
	amount = 3
	layer = 3
	health = 70
	wall = TRUE
	explosion_resistance = 3
	material = "Wood"
	hardness = 40

/* Asia-Themed Walls - End*/

/obj/covers/wood_wall/log
	name = "log wall"
	desc = "A log wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "log_wall"
	passable = FALSE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 4
	layer = 3
	health = 450 // the strongest timber wall; built in steps in log_wall_building.dm
	wall = TRUE
	explosion_resistance = 7
	material = "Wood"
	hardness = 80

/obj/covers/wood_wall/log/corner
	icon_state = "log_wall_corner"
	material = "Wood"
	passable = FALSE

/* Wood Walls - End*/

/obj/covers/stone_wall
	name = "rough stone wall"
	desc = "A rough stone wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_stone_wall"
	passable = FALSE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 2000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 7
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/stack/material/stone
	adjusts=FALSE

/obj/covers/stone_wall/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		if (is_tool(H.l_hand, TOOL_HAMMER) && is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, SPAN_WARNING("This surface is too rough to chisel upon."))
			return
	else
		..()
/obj/covers/stone_wall/attackby(var/obj/item/weapon/material/kitchen/utensil/I, var/mob/living/human/U)
	if (istype(I, /obj/item/weapon/material/kitchen/utensil/spoon) || istype(I, /obj/item/weapon/material/kitchen/utensil/fork) || istype(I, /obj/item/weapon/material/kitchen/utensil/chopsticks))
		sharpen_utensil(I, U)
	..()

/obj/covers/stone_wall/plain
	name = "smooth stone wall"
	desc = "A smooth stone wall."

/obj/covers/stone_wall/plain/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		var/design = null
		if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, SPAN_WARNING("You need to have a hammer in one of your hands to use a chisel."))
			return
		else
			var/carving_state = icon_state
			var/list/designs = list(
				list(picker_option("Smooth", "A clean, flat stone face.", list(icon, "b_stone_wall"), list("About 6 s"), null, "smooth")),
				list(picker_option("Cave", "A rough cave-rock face.", list(icon, "rocky"), list("About 6 s"), null, "cave")),
				list(picker_option("Underground Cave", "A natural underground rock face.", list(icon, "rock"), list("About 6 s"), null, "undercave")),
				list(picker_option("Carved Brick", "A cut-stone brick pattern.", list(icon, "b_brick_stone_wall"), list("About 6 s"), null, "carvedbrick")),
				list(picker_option("Cobbled", "A pattern of piled stones.", list(icon, "b_cobbled_stone_wall"), list("About 6 s"), null, "cobbled")),
				list(picker_option("Tiled", "An even, tiled stone pattern.", list(icon, "b_tiled_stone_wall"), list("About 6 s"), null, "tiled")))
			design = pick_option(H, "What design do you want to carve?", "Carving", designs)
			if (isnull(design) || QDELETED(src) || QDELETED(W) || !H.Adjacent(src) || W.loc != H || (W != H.l_hand && W != H.r_hand) || icon_state != carving_state)
				return
			if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
				return
			visible_message(SPAN_DANGER("[user] starts to chisel a design!"))
			user.visible_message(SPAN_DANGER("You start chiseling a design."))
			playsound(src,'sound/effects/pickaxe.ogg',60,1)
			if (do_after(user, 60, src))
			//Designs possible are "smooth", "cave", "carvedbrick", "cobbled", "tiled"
				if(design == "smooth")
					src.icon_state = "b_stone_wall"
					base_icon_state = icon_state
					src.name = "stone wall"
					src.desc = "A stone wall carved smooth."
				else if(design == "cave")
					src.icon_state = "rocky"
					base_icon_state = icon_state
					src.name = "cave wall"
					src.desc = "A cave wall."
				else if(design == "undercave")
					src.icon_state = "rock"
					base_icon_state = icon_state
					src.name = "underground cave wall"
					src.desc = "A cave wall."
				else if(design == "carvedbrick")
					src.icon_state = "b_brick_stone_wall"
					base_icon_state = icon_state
					src.name = "stone brick wall"
					src.desc = "A stone wall carved to look like its made of stone bricks."
				else if(design == "cobbled")
					src.icon_state = "b_cobbled_stone_wall"
					base_icon_state = icon_state
					src.name = "cobbled stone wall"
					src.desc = "A stone wall carved to look like piled up stones."
				else if(design == "tiled")
					src.icon_state = "b_tiled_stone_wall"
					base_icon_state = icon_state
					src.name = "tiled stone wall"
					src.desc = "A stone wall carved to have a tiled stone pattern."
				return
	..()

/obj/covers/marble_wall
	name = "rough marble wall"
	desc = "A rough marble wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_marble_wall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 2000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 7
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/stack/material/marble
	adjusts=FALSE

/obj/covers/marble_wall/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		if (is_tool(H.l_hand, TOOL_HAMMER) && is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, SPAN_WARNING("This surface is too rough to chisel upon."))
			return
	else
		..()
/obj/covers/marble_wall/plain
	name = "smooth marble wall"
	desc = "A smooth marble wall."

/obj/covers/marble_wall/plain/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		var/design = null
		if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, "<span class = 'warning'>You need to have a hammer in one of your hands to use a chisel.</span>")
			return
		else
			var/carving_state = icon_state
			var/list/designs = list(
				list(picker_option("Smooth", "A clean, flat stone face.", list(icon, "b_marble_wall"), list("About 6 s"), null, "smooth")),
				list(picker_option("Carved Brick", "A cut-stone brick pattern.", list(icon, "b_brick_marble_wall"), list("About 6 s"), null, "carvedbrick")),
				list(picker_option("Cobbled", "A pattern of piled stones.", list(icon, "b_cobbled_marble_wall"), list("About 6 s"), null, "cobbled")),
				list(picker_option("Tiled", "An even, tiled stone pattern.", list(icon, "b_tiled_marble_wall"), list("About 6 s"), null, "tiled")))
			design = pick_option(H, "What design do you want to carve?", "Carving", designs)
			if (isnull(design) || QDELETED(src) || QDELETED(W) || !H.Adjacent(src) || W.loc != H || (W != H.l_hand && W != H.r_hand) || icon_state != carving_state)
				return
			if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
				return
			visible_message("<span class='danger'>[user] starts to chisel a design!</span>", "<span class='danger'>You start chiseling a design.</span>")
			playsound(src,'sound/effects/pickaxe.ogg',60,1)
			if (do_after(user, 60, src))
			//Designs possible are "smooth", "carvedbrick", "cobbled", "tiled"
				if(design == "smooth")
					src.icon_state = "b_marble_wall"
					base_icon_state = icon_state
					src.name = "marble wall"
					src.desc = "A marble wall carved smooth."
				else if(design == "carvedbrick")
					src.icon_state = "b_brick_marble_wall"
					base_icon_state = icon_state
					src.name = "marble brick wall"
					src.desc = "A marble wall carved to look like its made of stone bricks."
				else if(design == "cobbled")
					src.icon_state = "b_cobbled_marble_wall"
					base_icon_state = icon_state
					src.name = "cobbled marble wall"
					src.desc = "A marble wall carved to look like piled up stones."
				else if(design == "tiled")
					src.icon_state = "b_tiled_marble_wall"
					base_icon_state = icon_state
					src.name = "tiled marble wall"
					src.desc = "A marble wall carved to have a tiled stone pattern."
				return
	..()

/obj/covers/marble_wall/plain/attackby(var/obj/item/weapon/material/kitchen/utensil/I, var/mob/living/human/U)
	if (istype(I, /obj/item/weapon/material/kitchen/utensil/spoon) || istype(I, /obj/item/weapon/material/kitchen/utensil/fork) || istype(I, /obj/item/weapon/material/kitchen/utensil/chopsticks))
		sharpen_utensil(I, U)
	..()

/obj/covers/sandstone_wall
	name = "sandstone tiled wall"
	desc = "A sandstone tiled wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "sandstone_brick"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 2000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 7
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/stack/material/sandstone

/obj/covers/sandstone_wall/attackby(var/obj/item/weapon/material/kitchen/utensil/I, var/mob/living/human/U)
	if (istype(I, /obj/item/weapon/material/kitchen/utensil/spoon) || istype(I, /obj/item/weapon/material/kitchen/utensil/fork) || istype(I, /obj/item/weapon/material/kitchen/utensil/chopsticks))
		sharpen_utensil(I, U)
	..()

/obj/covers/sandstone_smooth_wall //just a parent to the real smooth sandstone wall.
	name = "rough sandstone wall"
	desc = "A rough sandstone wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "sandstone_smooth"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 2000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 7
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/stack/material/sandstone

/obj/covers/sandstone_smooth_wall/attackby(var/obj/item/weapon/material/kitchen/utensil/I, var/mob/living/human/U)
	if (istype(I, /obj/item/weapon/material/kitchen/utensil/spoon) || istype(I, /obj/item/weapon/material/kitchen/utensil/fork) || istype(I, /obj/item/weapon/material/kitchen/utensil/chopsticks))
		sharpen_utensil(I, U)
	..()

/obj/covers/sandstone_smooth_wall/plain
	name = "smooth sandstone wall"
	desc = "A smooth sandstone wall."

/obj/covers/sandstone_smooth_wall/plain/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if(is_tool(W, TOOL_CHISEL))
		var/design = null
		if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
			to_chat(user, "<span class = 'warning'>You need to have a hammer in one of your hands to use a chisel.</span>")
			return
		else
			var/carving_state = icon_state
			var/list/designs = list(
				list(picker_option("Smooth", "A clean, flat stone face.", list(icon, "sandstone_smooth"), list("About 6 s"), null, "smooth")),
				list(picker_option("Cobbled", "A pattern of piled stones.", list(icon, "sandstone_brick"), list("About 6 s"), null, "cobbled")),
				list(picker_option("Tiled", "An even, tiled stone pattern.", list(icon, "sandstone_cobble"), list("About 6 s"), null, "tiled")))
			design = pick_option(H, "What design do you want to carve?", "Carving", designs)
			if (isnull(design) || QDELETED(src) || QDELETED(W) || !H.Adjacent(src) || W.loc != H || (W != H.l_hand && W != H.r_hand) || icon_state != carving_state)
				return
			if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
				return
			visible_message("<span class='danger'>[user] starts to chisel a design!</span>", "<span class='danger'>You start chiseling a design.</span>")
			playsound(src,'sound/effects/pickaxe.ogg',60,1)
			if (do_after(user, 60, src))
			//Designs possible are "smooth", "cobbled", "tiled"
				if(design == "smooth")
					src.icon_state = "sandstone_smooth"
					base_icon_state = icon_state
					src.name = "smooth sandstone wall"
					src.desc = "A sandstone wall carved smooth."
				else if(design == "cobbled")
					src.icon_state = "sandstone_brick"
					base_icon_state = icon_state
					src.name = "cobbled sandstone wall"
					src.desc = "A sandstone wall carved to look like piled up stones."
				else if(design == "tiled")
					src.icon_state = "sandstone_cobble"
					base_icon_state = icon_state
					src.name = "tiled sandstone wall"
					src.desc = "A sandstone wall carved to have a tiled stone pattern."
				return
	..()

/obj/covers/sandstone_wall/classic
	name = "sandstone block wall"
	desc = "A sandstone block wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "sandstone_block_wall0"
	base_icon_state = "sandstone_block_wall"
	adjusts = TRUE

/obj/covers/sandstone_wall/classic/red
	name = "red sandstone block wall"
	desc = "A red sandstone block wall."
	icon_state = "redsandstone_block_wall0"
	base_icon_state = "redsandstone_block_wall"

/obj/covers/sandstone_wall/brick
	name = "sandstone brick wall"
	desc = "A sandstone brick wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "sandstone_brickwall0"
	base_icon_state = "sandstone_brickwall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 2000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 7
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/stack/material/sandstone
	adjusts = TRUE

/obj/covers/sandstone_wall/egyptian
	name = "egyptian sandstone wall"
	desc = "An egyptian-style sandstone wall."
	icon_state = "new_egyptian0"
	base_icon_state = "new_egyptian"
	adjusts = TRUE

/obj/covers/sandstone_wall/fortress
	name = "sandstone fortress brick wall"
	desc = "A dense sandstone fortress brick wall."
	icon_state = "sandstone_fortress0"
	base_icon_state = "sandstone_fortress"
	adjusts = TRUE
	health = 3250
	explosion_resistance = 7
	buildstack = /obj/item/stack/material/stonebrick

/obj/covers/dirt_wall
	name = "dirt wall"
	desc = "A dirt wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "drydirt_wall"
	passable = TRUE
	material = "dirt"
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 90
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 3
	hardness = 65
	buildstack = /obj/item/weapon/barrier

/obj/covers/straw_wall
	name = "straw wall"
	desc = "A straw wall. Looks flimsy."
	icon = 'icons/turf/walls.dmi'
	icon_state = "straw_wallh"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 1
	layer = 3
	health = 75
	wood = TRUE
	wall = TRUE
	explosion_resistance = 2
	material = "Wood"
	hardness = 30

/obj/covers/vault
	name = "vault wall"
	desc = "A very strong wall of concrete."
	icon = 'icons/obj/structures.dmi'
	icon_state = "vault"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 4000
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 100
	material = "Stone"
	hardness = 100
	buildstack = /obj/item/weapon/clay/advclaybricks/fired/cement

/obj/covers/divider_wall
	name = "divider wall"
	desc = "A divider wall so you don't see what's next to you. Looks flimsy."
	icon = 'icons/turf/walls.dmi'
	icon_state = "divider0"
	base_icon_state = "divider"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 6
	wood = TRUE
	wall = TRUE
	explosion_resistance = 0
	material = "Wood"
	hardness = 1
	adjusts = TRUE

/obj/covers/tent
	name = "tent wall"
	desc = "A tent wall to protect you against the elements, neat! It looks flimsy though."
	icon = 'icons/turf/walls.dmi'
	icon_state = "tent0"
	base_icon_state = "tent"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 50
	wood = FALSE
	wall = TRUE
	explosion_resistance = 2
	material = "Wood"
	hardness = 1
	adjusts = TRUE

/obj/covers/slate
	name = "slatestone wall"
	desc = "A slate wall."
	icon = 'icons/obj/structures.dmi'
	icon_state = "slate"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 500
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 10
	material = "Stone"
	hardness = 100

/obj/covers/sovietwall
	name = "Soviet tiles wall"
	desc = "A cheap tiled wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "sovietwall_one"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 3
	health = 300
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	explosion_resistance = 40
	material = "Clay"
	hardness = 100

/obj/covers/wood_wall/aztec
	name = "aztec wood wall"
	desc = "A wood wall, in aztec style."
	icon_state = "aztec0"
	base_icon_state = "aztec"
	adjusts = TRUE
	health = 450 // carved from a finished log wall

/obj/covers/wood_wall/nordic
	name = "nordic wood wall"
	desc = "A wood wall, in northern european style."
	icon_state = "nordic0"
	base_icon_state = "nordic"
	adjusts = TRUE
	health = 450 // carved from a finished log wall

/obj/covers/stone_wall/mayan
	name = "mayan stone wall"
	desc = "A mayan-style stone wall."
	icon_state = "mayan0"
	base_icon_state = "mayan"
	adjusts = TRUE

/obj/covers/stone_wall/classic
	name = "stone block wall"
	desc = "A stone block wall."
	icon_state = "stone_block_wall0"
	base_icon_state = "stone_block_wall"
	adjusts = TRUE

/obj/covers/marble_wall/classic
	name = "marble block wall"
	desc = "A marble block wall."
	icon_state = "marble_block_wall0"
	base_icon_state = "marble_block_wall"
	adjusts = TRUE

/obj/covers/marble_wall/grecian //adjustable
	name = "grecian stone wall"
	desc = "A grecian stone wall, it is emblazened with motifs."
	icon_state = "grecian0"
	base_icon_state = "grecian"
	adjusts = TRUE

/obj/covers/stone_wall/roman
	name = "roman stone wall"
	desc = "A roman-style stone wall."
	icon_state = "roman0"
	base_icon_state = "roman"
	adjusts = TRUE

/obj/covers/stone_wall/roman/modern
	name = "tiled white brick wall"
	desc = "A contemporary white stone wall."

/obj/covers/stone_wall/brick
	name = "stone brick wall"
	desc = "A stone brick wall."
	icon_state = "new_stonebrick0"
	base_icon_state = "new_stonebrick"
	adjusts = TRUE
	health = 2750
	buildstack = /obj/item/stack/material/stonebrick

/obj/covers/stone_wall/fortress
	name = "fortress brick wall"
	desc = "A dense fortress brick wall."
	icon_state = "fortress_brickwall0"
	base_icon_state = "fortress_brickwall"
	adjusts = TRUE
	health = 3250
	explosion_resistance = 7
	buildstack = /obj/item/stack/material/stonebrick
