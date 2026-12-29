/obj/structure/barricade/wood_pole // TODO move this and procs to barricade.dm
	name = "wood pole"
	desc = "A simple wood pole. You can attach stuff to it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "wood_pole_good"
	health = 50
	maxhealth = 50
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/attached = "none"
	LAZY_VAR(/obj, attached_ob)
	flammable = TRUE
	protection_chance = 30

/obj/structure/barricade/wood_pole/New()
	..()
	name = "wood pole"
	desc = "A simple wood pole. You can attach stuff to it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "wood_pole_good"

/obj/structure/grille/fence
	name = "fence"
	desc = "An old wooden fence."
	icon = 'icons/obj/fence.dmi'
	icon_state = "fence"
	fence_join_style = "fence"
	health = 16
	hitsound = 'sound/effects/wooddoorhit.ogg'
	flammable = TRUE

/obj/structure/grille/fence/attackby(obj/O as obj, mob/user as mob)
	if (istype(O, /obj/item/weapon/leash))
		var/obj/item/weapon/leash/L = O
		if (L.tie_to_anchor(src, user))
			return
	else
		..()
	if (!QDELETED(src))
		update_icon()

/obj/structure/grille/fence/picket
	name = "picket fence"
	desc = "A traditional wooden fence."
	icon_state = "picket"
	fence_join_style = "picket"
	health = 30

/obj/structure/grille/fence/steel_picket
	name = "metal fence"
	desc = "A traditional metal fence."
	icon_state = "steel_picket"
	fence_join_style = "steel_picket"
	health = 60
	flammable = FALSE

/obj/structure/barricade/wood_pole/attackby(obj/O as obj, mob/user as mob)
	if (istype(O, /obj/item/weapon/leash))
		var/obj/item/weapon/leash/L = O
		if (L.tie_to_anchor(src, user))
			attached = "animal"
			return
	else if (istype(O, /obj/item/flashlight/lantern))
		var/obj/item/flashlight/lantern/LT = O
		to_chat(user, SPAN_NOTICE("You tie \the [O] to \the [src]."))
		LT.anchored = TRUE
		LT.on = TRUE
		LT.update_icon()
		LT.icon_state = "lantern-on_pole"
		LT.on_state = "lantern-on_pole"
		LT.off_state = "lantern_pole"
		SET_LAZY(attached_ob, O)
		user.drop_from_inventory(O)
		O.forceMove(loc)
	else
		..()
/obj/structure/barricade/wood_pole/attack_hand(mob/living/user as mob)
	if (!isliving(user))
		return
	if (attached_ob && istype(attached_ob, /obj/item/flashlight/lantern))
		to_chat(user, SPAN_NOTICE("You remove \the [attached_ob] from \the [src]."))
		var/obj/item/flashlight/lantern/O = attached_ob
		O.anchored = FALSE
		O.forceMove(user.loc)
		user.put_in_hands(O)
		SET_LAZY(attached_ob, null)
		return
/obj/structure/barricade/wood_pole/Destroy()
	if (attached_ob != null)
		if (istype(attached_ob, /obj/item/flashlight/lantern))
			var/obj/item/flashlight/lantern/LT = attached_ob
			LT.anchored = FALSE
			LT.icon_state = "lantern"
			LT.on = FALSE
			LT.on_state = "lantern-on"
			LT.off_state = "lantern"
			LT.update_icon()
			SET_LAZY(attached_ob, null)
	..()

/obj/structure/grille/logfence
	name = "palisade"
	desc = "A wooden palisade."
	icon = 'icons/obj/structures.dmi'
	icon_state = "palisade"
	health = 32
	opacity = TRUE
	hitsound = 'sound/effects/wooddoorhit.ogg'
	flammable = TRUE

/obj/structure/grille/ironfence
	name = "iron fence"
	desc = "A wrought iron fence."
	icon = 'icons/obj/fence.dmi'
	icon_state = "iron_fence"
	fence_join_style = "iron_fence"
	fence_join_ew_dirs = NORTH|SOUTH // its south and north pictures are the east-west run
	fence_join_damage_states = FALSE
	health = 70
	hitsound = 'sound/weapons/blade_parry1.ogg'

/obj/structure/grille/metalsheetfence
	name = "metal fence"
	desc = "A sheet metal fence."
	icon = 'icons/obj/fence.dmi'
	icon_state = "metal_fence1"
	health = 80
	opacity = TRUE
	hitsound = 'sound/weapons/blade_parry1.ogg'

/obj/structure/grille/metalsheetfence/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/siegeladder))
		var/obj/item/weapon/siegeladder/ladder = W
		user.visible_message(
			SPAN_WARNING("[user] starts deploying \the [W.name]."),
			SPAN_NOTICE("You start deploying \the [W.name]."))
		if (do_after(user, 8 SECONDS, src) && ladder.deploy_on(src, user))
			user.visible_message(
				SPAN_WARNING("[user] has deployed \the [W.name]!"),
				SPAN_WARNING("You have deployed \the [W.name]!"))
		else
			user.visible_message(
				SPAN_WARNING("[user] stops deploying \the [W.name]."),
				SPAN_WARNING("You stop deploying \the [W.name]."))
	..()

/obj/structure/grille/metalsheetfence/blue
	icon_state = "metal_fence2"
/obj/structure/grille/metalsheetfence/red
	icon_state = "metal_fence3"
/obj/structure/grille/metalsheetfence/green
	icon_state = "metal_fence4"
/obj/structure/grille/metalsheetfence/yellow
	icon_state = "metal_fence5"

/obj/structure/grille/metalsheetfence/corner
	name = "metal-sheet fence"
	desc = "A woven steel fence."
	icon = 'icons/obj/fence.dmi'
	icon_state = "metal_fence_corner1"
	health = 120
	opacity = TRUE
	hitsound = 'sound/weapons/blade_parry1.ogg'
/obj/structure/grille/metalsheetfence/corner/blue
	icon_state = "metal_fence_corner2"
/obj/structure/grille/metalsheetfence/corner/red
	icon_state = "metal_fence_corner3"
/obj/structure/grille/metalsheetfence/corner/green
	icon_state = "metal_fence_corner4"
/obj/structure/grille/metalsheetfence/corner/yellow
	icon_state = "metal_fence_corner5"

//////////////CHAIN-LINK FENCES////////////////

/obj/structure/grille/chainlinkfence
	name = "chain-link fence"
	desc = "A woven steel fence."
	icon = 'icons/obj/fence.dmi'
	icon_state = "chainlinkfence"
	health = 50
	hitsound = 'sound/weapons/blade_parry1.ogg'

	var/cuttable = TRUE
	var/hole_size = 0
	var/invulnerable = FALSE

/obj/structure/grille/chainlinkfence/New()
	.=..()
	update_cut_status()

/obj/structure/grille/chainlinkfence/examine(mob/user)
	.=..()
	switch(hole_size)
		if (1)
			user.show_message("There is a small hole in \the [src].")
		if (2)
			user.show_message("There is a large hole in \the [src].")
		if (3)
			user.show_message("\The [src] has been completely cut through.")

/obj/structure/grille/chainlinkfence/attackby(obj/item/W, mob/living/human/user)
	if(is_tool(W, TOOL_WIRECUTTER))
		if(!cuttable)
			to_chat(user, "<span class='notice'>This section of the fence can't be cut.</span>")
			return
		if(invulnerable)
			to_chat(user, "<span class='notice'>This fence is too strong to cut through.</span>")
			return
		var/current_stage = hole_size
		if(current_stage >= 3)
			to_chat(user, "<span class='notice'>This fence has been completely cut already.</span>")
			return

		user.visible_message("<span class='danger'>\The [user] starts cutting through \the [src] with \the [W].</span>",\
		"<span class='danger'>You start cutting through \the [src] with \the [W].</span>")

		if(do_after(user, (120/user.getStatCoeff("crafting")), src))
			if(current_stage == hole_size)
				switch(++hole_size)
					if (1)
						visible_message("<span class='notice'>\The [user] cuts into \the [src] some more.</span>")
						climbable = FALSE
					if (2)
						visible_message("<span class='notice'>\The [user] cuts into \the [src] some more.</span>")
						to_chat(user, "<span class='info'>You could probably fit yourself through that hole now. Although climbing through would be much faster if you made it even bigger.</span>")
						climbable = TRUE
					if (3)
						visible_message("<span class='notice'>\The [user] completely cuts through \the [src].</span>")
						to_chat(user, "<span class='info'>The hole in \the [src] is now big enough to walk through.</span>")
						climbable = FALSE

				update_cut_status()

	return TRUE

///////CHAIN-LINK FENCE PROC AND DEFINES/////////////

/obj/structure/grille/chainlinkfence/update_icon()
	..()
	update_cut_status()

/// Updates the fence's icon and density for the size of the hole cut in it.
/obj/structure/grille/chainlinkfence/proc/update_cut_status()
	if(destroyed || !cuttable)
		return
	density = TRUE
	switch(hole_size)
		if(0)
			icon_state = initial(icon_state)
		if(1)
			icon_state = "chainlinkfence_cut1"
		if(2)
			icon_state = "chainlinkfence_cut2"
		if(3)
			icon_state = "chainlinkfence_cut3"
			density = FALSE

/obj/structure/grille/chainlinkfence/cut
	icon_state = "chainlinkfence_cut1"
	hole_size = 1
/obj/structure/grille/chainlinkfence/cut/larger
	icon_state = "chainlinkfence_cut2"
	hole_size = 2
/obj/structure/grille/chainlinkfence/cut/larger/complete
	icon_state = "chainlinkfence_cut3"
	hole_size = 3

/obj/structure/grille/chainlinkfence/corner
	icon_state = "chainlinkfence_corner"
	hitsound = 'sound/weapons/blade_parry1.ogg'
	cuttable = FALSE
	density = FALSE

///////CHAIN-LINK FENCE DOOR /////////////

/obj/structure/grille/chainlinkfence/door
	name = "chain-link fence door"
	desc = "A woven steel fence door."
	icon_state = "chainlinkfence_door"
	cuttable = FALSE
	var/open = FALSE

/obj/structure/grille/chainlinkfence/door/New()
	. = ..()
	update_door_status()

/obj/structure/grille/chainlinkfence/door/opened
	icon_state = "chainlinkfence_door_open"
	open = TRUE
	density = TRUE

/obj/structure/grille/chainlinkfence/door/attack_hand(mob/user)
	if(can_open(user))
		toggle(user)
	return TRUE

/// Opens or closes the fence gate for user.
/obj/structure/grille/chainlinkfence/door/proc/toggle(mob/user)
	switch(open)
		if(FALSE)
			user.visible_message("<span class='warning'>\The [user] opens \the [src].</span>",
								"<span class='notice'>You open \the [src].</span>",
								"You hear something being opened.")

			open = TRUE
		if(TRUE)
			user.visible_message("<span class='warning'>\The [user] closes \the [src].</span>",
								"<span class='notice'>You close \the [src].</span>",
								"You hear something being closed.")

			open = FALSE

	update_door_status()
	playsound(src, 'sound/machines/click.ogg', 100, 1)

/obj/structure/grille/chainlinkfence/door/update_icon()
	..()
	update_door_status()

/// Updates the gate's density and icon for whether it is open.
/obj/structure/grille/chainlinkfence/door/proc/update_door_status()
	if (destroyed)
		return
	switch(open)
		if(FALSE)
			density = TRUE
			icon_state = "chainlinkfence_door"
		if(TRUE)
			density = FALSE
			icon_state = "chainlinkfence_door_open"

/// Returns TRUE when user may open the gate. Always TRUE by default.
/obj/structure/grille/chainlinkfence/door/proc/can_open(mob/user)
	return TRUE

////////////////////wallclock////////////////////////////

/obj/structure/wallclock
	name = "standing clock"
	desc = "A classic standing clock."
	icon = 'icons/obj/structures.dmi'
	icon_state = "wall_clock"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	anchored = TRUE
/obj/structure/wallclock/examine(mob/user)
	..()
	to_chat(user, "<big>It is now [clock_time()].</big>")

//////////Props/////////////////////////////

/obj/structure/props/server
	name = "server hub"
	desc = "A big and scary looking server connecting other servers."
	icon = 'icons/obj/machines/servers.dmi'
	icon_state = "hub"

/obj/structure/props/server/controller
	name = "server controller"
	desc = "A controller for a server... and stuff... You have no clue what this is used for."
	icon_state = "controller"

/obj/structure/props/server/processor
	name = "server processor"
	desc = "A processor to process stuff into stuff, weird IT department with their names..."
	icon_state = "processor"

/obj/structure/props/server/comm
	name = "communication server"
	desc = "A communication server to communicate with other servers and people, do I really need to explain this?"
	icon_state = "comm_server"

/obj/structure/transformer
	name = "power transformer"
	desc = "A big, heavy duty, power transformer turning high voltage electricity into low voltage electricity to be used by the consumer or else."
	icon = 'icons/obj/machines/servers.dmi'
	icon_state = "controller"

//////////More Props/////////////////////////////

/obj/structure/props/junk
	name = "junk"
	desc = "A pile of junk."
	icon = 'icons/obj/junk.dmi'
	icon_state = "Junk_1"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE // it reaches to the knee, and people walk over it
	anchored = TRUE
/obj/structure/props/junk/on_runtime_spawn()
	..()
	icon_state = "Junk_[rand(1,14)]"
	dir = pick(cardinal) // only the 2.5D view shows which way it lies

/obj/structure/props/barrel
	name = "barrel"
	desc = "A barrel with god knows what in it."
	icon = 'icons/obj/junk.dmi'
	icon_state = "barrel1"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE
/obj/structure/props/barrel/New()
	..()
	icon_state = "barrel[rand(1,5)]"

/obj/structure/props/fueltank
	name = "fueltank"
	desc = "A huge industrial fueltank."
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "fueltank"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE
	bound_width = 96
	bound_height = 64

/obj/structure/props/stove
	name = "gas stove"
	desc = "A gas stove."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "stove"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = TRUE
	opacity = FALSE
	anchored = TRUE

/obj/structure/props/stove/old
	icon_state = "gasstove"

/obj/structure/props/radiator
	name = "radiator"
	desc = "A heat exchanger."
	icon = 'icons/obj/junk.dmi'
	icon_state = "radiator"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE

/////////Pipes/////////////////////////////

/obj/structure/props/piping/pipe
	name = "pipe"
	desc = "A big pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/pipe/under
	layer = 1

/obj/structure/props/piping/broken_pipe
	name = "broken pipe"
	desc = "A big broken pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "pipe-b"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/broken_pipe/under
	layer = 1

/obj/structure/props/piping/pipe_up
	name = "pipe"
	desc = "A big pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "pipe-t"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/pipe_up/under
	layer = 1

/obj/structure/props/piping/small/pipe
	name = "small pipe"
	desc = "A pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe2_thin"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/small/pipe/under
	layer = 1

/obj/structure/props/piping/small/pipex
	name = "small pipe"
	desc = "A pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe_connection4_thin"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/small/pipex/under
	layer = 1

/obj/structure/props/piping/small/pipel
	name = "small pipe"
	desc = "A small L-shaped pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe_turn"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/small/pipel/under
	layer = 1

/obj/structure/props/piping/small/pipet
	name = "small pipe"
	desc = "A small T-shaped pipe."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe_connection3_thin"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/small/pipet/under
	layer = 1

// These are decorative props, not a fluid network.
/obj/structure/props/piping/small/plastic
	name = "plastic pipe"
	desc = "A decorative plastic pipe. It does not carry fluids."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "s_pipe2_thin"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	anchored = TRUE
	layer = MOB_LAYER + 8

/obj/structure/props/piping/small/plastic/elbow
	name = "plastic pipe elbow"
	icon_state = "s_pipe_turn"

/obj/structure/props/piping/small/plastic/junction
	name = "plastic pipe junction"
	icon_state = "s_pipe_connection3_thin"

/// Dismantles the plastic pipe into a plastic sheet. Returns TRUE on success.
/obj/structure/props/piping/small/plastic/proc/dismantle_plastic_pipe()
	var/turf/site = get_turf(src)
	if(gcDestroyed || gc_destroyed || !site)
		return FALSE
	new /obj/item/stack/material/plastic(site, 1)
	qdel(src)
	return TRUE

/obj/structure/props/piping/small/plastic/attackby(obj/item/O, mob/user, icon_x, icon_y)
	if(is_tool(O, TOOL_HAMMER))
		to_chat(user, SPAN_NOTICE("You begin dismantling the plastic pipe."))
		if(do_after(user, 25, src) && dismantle_plastic_pipe())
			to_chat(user, SPAN_NOTICE("You dismantle the plastic pipe."))
		return
	return ..()

/////////////////////////////////////////////////////////

/obj/structure/props/bathtub
	name = "bathtub"
	desc = "A bathtub."
	icon = 'icons/obj/junk.dmi'
	icon_state = "bathtub"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = TRUE
	opacity = FALSE
	anchored = TRUE

/obj/structure/props/djtable
	name = "DJ table"
	desc = "A DJ table."
	icon = 'icons/obj/structures.dmi'
	icon_state = "djtable"
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = FALSE
	anchored = TRUE

/obj/structure/props/coatrack
	name = "coat rack"
	desc = "A coat rack."
	icon = 'icons/obj/junk.dmi'
	icon_state = "coatrack"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE

/obj/structure/props/sofa
	name = "sofa"
	desc = "A sofa."
	icon = 'icons/obj/junk.dmi'
	icon_state = "sofa_forward_left"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = TRUE
	opacity = FALSE
	anchored = TRUE

/obj/structure/props/sofa/p2
	icon_state = "sofa_forward_right"

/obj/structure/props/sofa/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)//So bullets will fly over and stuff.
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover, /obj/item/projectile))
		return prob(75)
	else
		return FALSE

/obj/structure/props/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)//So bullets will fly over and stuff.
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover, /obj/item/projectile))
		return prob(50)
	else
		return FALSE


/obj/structure/potted_plant
	name = "potted plant"
	desc = "A potted plant."
	icon = 'icons/obj/structures.dmi'
	icon_state = "potted_plant"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/props/hookah
	name = "hookah"
	desc = "A glass pipe used to smoke tobacco or other substances."
	icon = 'icons/obj/items.dmi'
	icon_state = "hookah1"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE

/obj/structure/props/hookah/New()
	..()
	var/pickhookah = pick("hookah1", "hookah2", "hookah3")
	icon_state = pickhookah

/obj/structure/props/bong
	name = "bong"
	desc = "A glass pipe used to smoke cannabis or other substances."
	icon = 'icons/obj/items.dmi'
	icon_state = "bong"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE


/obj/structure/props/bike
	name = "motorbike"
	desc = "A motorbike."
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "bike"
	flammable = FALSE
	not_movable = TRUE
	anchored = TRUE
	not_disassemblable = TRUE
	density = TRUE
	bound_width = 64

/obj/structure/props/car_wreck
	name = "car wreck"
	desc = "Looks like it has been here for a while."
	icon = 'icons/obj/vehicles/wip_vehicles.dmi'
	icon_state = "car_wreck"
	tilt_icon = 'icons/effects/tilt_wrecks.dmi' // tests/sprites/create_car_wrecks.py
	tilt_state = "car_wreck"
	tilt_foot = 60
	flammable = FALSE
	not_movable = TRUE
	anchored = TRUE
	not_disassemblable = TRUE
	density = TRUE
	bound_width = 96
	bound_height = 64
/obj/structure/props/car_wreck/alt
	icon_state = "car_wreck2"
	tilt_state = "car_wreck2"
/obj/structure/props/car_wreck/vertical
	icon_state = "car_wreck_vert"
	tilt_state = "car_wreck_vert"
	bound_width = 32
	bound_height = 96
/obj/structure/props/car_wreck/van
	icon_state = "van_wreck"
	tilt_state = "van_wreck"
/obj/structure/props/car_wreck/van/alt
	icon_state = "van_wreck2"
	tilt_state = "van_wreck2"
/obj/structure/props/car_wreck/truck
	icon_state = "truck_wreck"
	tilt_icon = 'icons/effects/tilt_wrecks_long.dmi'
	tilt_state = "truck_wreck"
	tilt_foot = 76
	bound_width = 128
	bound_height = 64

/obj/structure/props/watts_tower
	name = "sculpture tower"
	desc = "An achitectural scultpural tower."
	icon = 'icons/obj/decals_widest.dmi'
	icon_state = "watts_tower"
	flammable = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	bound_width = 64
	bound_height = 64
	layer = MOB_LAYER+1

/obj/structure/props/engineprops
	name = "generic"
	desc = "A generic engine prop."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline_static"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE
	not_movable = TRUE
/obj/structure/props/engineprops/gas
	name = "gasoline engine"
	desc = "A gasoline engine in operation."
	icon_state = "gasoline_on"
/obj/structure/props/engineprops/frunace
	name = "furnace"
	desc = "A furnace in operation."
	icon_state = "furnace_open_on"
/obj/structure/props/engineprops/turbine
	name = "turbine engine"
	desc = "A turbine engine in operation."
	icon_state = "turbine_on"
/obj/structure/props/engineprops/diesel
	name = "diesel engine"
	desc = "A diesel engine in operation."
	icon_state = "biodiesel_on"
/obj/structure/props/engineprops/hotbulb
	name = "hotbulb engine"
	desc = "A hotbulb engine in operation."
	icon_state = "hotbulb_on"
/obj/structure/props/engineprops/dieselgeni
	name = "diesel generator"
	desc = "A diesel generator in operation."
	icon_state = "diesel_on"
/obj/structure/props/engineprops/hesselman
	name = "hesselman engine"
	desc = "A hesselman engine in operation."
	icon_state = "hesselman_on"
/obj/structure/props/engineprops/steam
	name = "steam engine"
	desc = "A steam engine in operation."
	icon_state = "steam_on"
/obj/structure/props/engineprops/aeolipile
	name = "aeolipile engine"
	desc = "An aeolipile in operation."
	icon_state = "aeolipile_on"
/obj/structure/props/engineprops/reactor
	name = "reactor housing"
	desc = "A reactor housing for nuclear fission/fussion."
	icon_state = "reactor_3"
/obj/structure/props/engineprops/big
	name = "large engine"
	desc = "A running engine. This one seems rather large."
	icon = 'icons/obj/engines64.dmi'
	icon_state = "static_engine_on"
	bound_width = 64
	bound_height = 64
	bound_x = 32

/obj/structure/props/engineprops/waterpump
	name = "large pump"
	desc = "A pump of rather considerable size."
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "waterpump"
	bound_width = 96
	bound_height = 96
	bound_x = 32
	anchored = TRUE
	not_movable = TRUE
/obj/structure/props/random/container
	name = "a shipping container"
	desc = "6 metal sides, two of which open. A hard concept to improve."
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "container1"
	bound_width = 96
	bound_height = 64
	anchored = TRUE
	not_movable = TRUE
	density = TRUE
/obj/structure/props/random/podlock
	name = "podlock"
	desc = "Sturdy pod lock, should stop anything short of a breaching charge."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "blast"
	anchored = TRUE
	not_movable = TRUE
	density = TRUE
/obj/structure/props/random/container/two
	icon_state = "container2"
/obj/structure/props/random/container/three
	icon_state = "container3"
/obj/structure/props/random/container/four
	icon_state = "container4"
/obj/structure/props/random/container/five
	icon_state = "container5"

/obj/structure/props/machineprops/refinery
	name = "smoking cylinder"
	desc = "This stack is definitely producing steam or maybe smoke. You are not sure what it is up to."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "refinery1"
	bound_width = 32
	bound_height = 64
	bound_x = 32

/* Computer props */

/obj/structure/props/computerprops
	name = "access terminal"
	desc = "The screen is on and the buttons all work but you aren't sure you know which ones to push."
	light_range = 2
	icon = 'icons/obj/computers.dmi'
	icon_state = "1980_computer_on"
	anchored = TRUE
/obj/structure/props/computerprops/info_panel
	icon_state = "info_panel"
/obj/structure/props/computerprops/research
	icon_state = "research_on"
/obj/structure/props/computerprops/lab
	icon_state = "lab_on"
/obj/structure/props/computerprops/lunar
	icon_state = "lunar"
/obj/structure/props/computerprops/lunar2
	icon_state = "lunar_on"
/obj/structure/props/computerprops/enclave
	icon_state = "enclave_on"
/obj/structure/props/computerprops/machine
	icon = 'icons/obj/device.dmi'
	icon_state = "machine_on"
/obj/structure/props/computerprops/tracking
	icon = 'icons/obj/device.dmi'
	icon_state = "tracking"
/obj/structure/props/computerprops/modern
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "airfilter2"
/obj/structure/props/computerprops/modern/obj34
	icon_state = "obj34"
/obj/structure/props/computerprops/modern/a9
	icon_state = "a9"
/obj/structure/props/computerprops/modern/a10
	icon_state = "a10"
/obj/structure/props/computerprops/modern/a11
	icon_state = "a11"
/obj/structure/props/computerprops/modern/smes2
	icon_state = "smes2"
/obj/structure/props/computerprops/modern/synth2
	icon_state = "synth2"

/* Fallout */

/obj/structure/props/computerprops/enclave
	icon_state = "enclave_on"

/obj/structure/props/computerprops/terminal
	icon_state = "terminal_on"

/* Broken Helicopter Parts */

/obj/structure/broken_hind
	name = "Mi-24 remains"
	desc = "The remains of a Soviet helicopter."
	icon = 'icons/obj/decals_huge.dmi'
	icon_state = "brokenhind"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	anchored = TRUE
	density = TRUE
	layer = MOB_LAYER + 0.01
	bound_width = 128
	bound_height = 128
	bound_x = 32
	crushable = FALSE

/obj/structure/broken_hind_tail
	name = "helicopter tail"
	desc = "The tail of a helicopter."
	icon = 'icons/obj/decals_huge.dmi'
	icon_state = "brokenhind_tail"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	anchored = TRUE
	density = TRUE
	layer = MOB_LAYER + 0.01
	bound_width = 128
	bound_height = 128
	bound_x = 32
	crushable = FALSE

/obj/structure/props/marketstall
	name = "market stall"
	desc = "A market stall."
	icon = 'icons/obj/structures.dmi'
	icon_state = "propstall1"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	density = TRUE
	opacity = TRUE
	anchored = TRUE
	New()
		..()
		icon_state ="propstall[rand(1,4)]"

/obj/structure/props/keyboard
	name = "electric keyboard"
	desc = "An electric keyboard."
	icon = 'icons/obj/structures.dmi'
	icon_state = "keyboard"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE

/obj/structure/props/dj
	name = "DJ table"
	desc = "A DJ setup for makin' sick beats."
	icon = 'icons/obj/structures.dmi'
	icon_state = "djtable"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE

/obj/structure/props/micstand
	name = "microphone stand"
	desc = "A mic-stand."
	icon = 'icons/obj/structures.dmi'
	icon_state = "microphone_stand"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE

/obj/structure/props/power_transformer
	name = "power transformer"
	desc = "A static device transforming electrical voltage from one level or phase to another. "
	icon = 'icons/obj/powertransformer.dmi'
	icon_state = "powertransformer"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
	opacity = TRUE
	anchored = TRUE
	crushable = FALSE

/obj/structure/flag
	icon = 'icons/obj/flags.dmi'
	icon_state = "black"
	layer = MOB_LAYER + 0.01
	bound_width = 32
	bound_height = 32
	density = FALSE
	anchored = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	crushable = FALSE

/obj/structure/flag/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(66))
				qdel(src)
				return
		if (3.0)
			return

/obj/structure/flag/pirates
	icon_state = "pirates"
	name = "Pirate flag"
	desc = "A black and white pirate flags with skull and bones."

/obj/structure/flag/black
	icon_state = "black"
	name = "Black flag"
	desc = "A black flag."

/obj/structure/flag/white
	icon_state = "white"
	name = "White flag"
	desc = "A white flag."

/obj/structure/flag/french
	icon_state = "french"
	name = "French flag"
	desc = "The French flag, white with golden fleur-de-lys."

/obj/structure/flag/french_modern
	icon_state = "french2"
	name = "French flag"
	desc = "The modern french tricoleur."

/obj/structure/flag/french_monarchist
	icon_state = "french3"
	name = "French flag"
	desc = "The french monarchist flag."


/obj/structure/flag/spanish
	icon_state = "spanish"
	name = "Spanish Flag"
	desc = "The Spanish flag, white with a red cross of burgundy."

/obj/structure/flag/spanish_modern
	icon_state = "spanish2"
	name = "Spanish Flag"
	desc = "The modern yellow and red spanish flag."

/obj/structure/flag/italian
	icon_state = "italian"
	name = "Italian Flag"
	desc = "The modern italian flag."

/obj/structure/flag/british
	icon_state = "british"
	name = "British flag"
	desc = "The Union Jack."

/obj/structure/flag/portuguese
	icon_state = "portuguese"
	name = "Portuguese flag"
	desc = "A white flag with the Portuguese Coat of Arms in the middle."

/obj/structure/flag/dutch
	icon_state = "netherlands"
	name = "Dutch Flag"
	desc = "The tricolor Dutch flag."

/obj/structure/flag/dutch_old
	icon_state = "netherlands_old"
	name = "Dutch Flag"
	desc = "The tricolor Dutch flag."

/obj/structure/flag/japanese
	icon_state = "japanese"
	name = "Imperial Japanese flag"
	desc = "The Imperial Japanese flag."

/obj/structure/flag/russian
	icon_state = "russian"
	name = "Russian flag"
	desc = "The tricolor Russian flag."

/obj/structure/flag/russian
	icon_state = "russian"
	name = "Russian flag"
	desc = "The tricolor Russian flag."

/obj/structure/flag/soviet
	icon_state = "soviet"
	name = "Soviet Union Flag"
	desc = "The Soviet flag."

/obj/structure/flag/us
	icon_state = "us"
	name = "USA flag"
	desc = "The US flag."

/obj/structure/flag/german
	icon_state = "german"
	name = "German flag"
	desc = "The German flag."

/obj/structure/flag/german_modern
	icon_state = "german2"
	name = "German flag"
	desc = "The German flag."

/obj/structure/flag/confed
	icon_state = "confed"
	name = "Confederate flag"
	desc = "The Confederate flag"

/obj/structure/flag/reich
	icon_state = "reich"
	name = "Third Reich Flag"
	desc = "The Third Reich war flag."

/obj/structure/flag/chinese
	icon_state = "chinese"
	name = "Republic of China Flag"
	desc = "The Republic of China flag."

/obj/structure/flag/filipino
	icon_state = "filipino"
	name = "Philippines Republic"
	desc = "The Republic of the Philippines flag."

/obj/structure/flag/filipino_war
	icon_state = "filipino_wartime"
	name = "Philippines Republic"
	desc = "The Republic of the Philippines flag. This one flipped for wartime."

/obj/structure/flag/nva
	icon_state = "nva"
	name = "North Vietnam Flag"
	desc = "The flag of North Vietnam."

/obj/structure/flag/vietcong
	icon_state = "vietcong"
	name = "Vietcong Flag"
	desc = "The flag of the National Liberation Front of Vietnam."

/obj/structure/flag/redmenia
	icon_state = "redmenia"
	name = "Redmenia Flag"
	desc = "The flag of Redmenia."

/obj/structure/flag/blugoslavia
	icon_state = "blugoslavia"
	name = "Blugoslavia Flag"
	desc = "The flag of Blugoslavia."

/obj/structure/flag/cafr
	icon_state = "cafr"
	name = "CAFR Flag"
	desc = "The flag of the Central Asian Federal Republic."

/obj/structure/flag/pole
	icon_state = "flagpole_blank"
	name = "Flagpole"
	desc = "Flagless, apply cloth or a flag."

/obj/structure/flag/bearclan
	icon_state = "bearclan"
	name = "Bearclan Banner"
	desc = "A Bearclan banner."

/obj/structure/flag/ravenclan
	icon_state = "ravenclan"
	name = "Raven Banner"
	desc = "A Ravenclan banner."

/obj/structure/flag/objective
	icon_state = "white"
	name = "Objective Flag"
	desc = "An objective flag."

/obj/structure/flag/objective/one
	name = "Objective Flag one"
/obj/structure/flag/objective/two
	name = "Objective Flag two"
/obj/structure/flag/objective/three
	name = "Objective Flag three"
/obj/structure/flag/objective/four
	name = "Objective Flag four"
/obj/structure/flag/objective/five
	name = "Objective Flag five"

/obj/structure/flag/campaign
	var/faction_text = null
	var/original_faction = null
/obj/structure/flag/campaign/attack_hand(var/mob/living/human/user)
	if (faction_text != user.faction_text)
		if (original_faction == user.faction_text)
			to_chat(user, SPAN_NOTICE("You begin hoisting your own flag..."))
			if (do_after(user, 10 SECONDS, src))
				faction_text = user.faction_text
				switch(faction_text)
					if (REDFACTION)
						icon_state = "redmenia"
						name = "Redmenia Flag"
						desc = "The flag of Redmenia."
						var/warning_sound = sound('sound/effects/siren_once.ogg', repeat = FALSE, wait = TRUE, channel = 777)
						for (var/mob/M in player_list)
							M.client << warning_sound
						to_chat(world, "<font size = 5><b>REDMENIA HAS RECAPTURED THEIR CAPITAL.</b></font>")
					if (BLUEFACTION)
						icon_state = "blugoslavia"
						name = "Blugoslavia Flag"
						desc = "The flag of Blugoslavia."
						var/warning_sound = sound('sound/effects/siren_once.ogg', repeat = FALSE, wait = TRUE, channel = 777)
						for (var/mob/M in player_list)
							M.client << warning_sound
						to_chat(world, "<font size = 5><b>BLUGOSLAVIA HAS RECAPTURED THEIR CAPITAL.</b></font>")
				to_chat(user, "You succesfully hoist your own flag! <br><font size = 5><span class = 'good'>Long live [capitalize(icon_state)]!</span></font>")
		else
			to_chat(user, SPAN_NOTICE("You begin hoisting your own flag..."))
			if (do_after(user, 10 SECONDS, src))
				faction_text = user.faction_text
				switch(faction_text)
					if (REDFACTION)
						icon_state = "redmenia"
						name = "Redmenia Flag"
						desc = "The flag of Redmenia."
						var/warning_sound = sound('sound/effects/siren_once.ogg', repeat = FALSE, wait = TRUE, channel = 777)
						for (var/mob/M in player_list)
							M.client << warning_sound
						to_chat(world, "<font size = 5><b>REDMENIA HAS CAPTURED THE BLUGOSLAVIAN CAPITAL.</b></font>")
					if (BLUEFACTION)
						icon_state = "blugoslavia"
						name = "Blugoslavia Flag"
						desc = "The flag of Blugoslavia."
						var/warning_sound = sound('sound/effects/siren_once.ogg', repeat = FALSE, wait = TRUE, channel = 777)
						for (var/mob/M in player_list)
							M.client << warning_sound
						to_chat(world, "<font size = 5><b>BLUGOSLAVIA HAS CAPTURED THE REDMENIAN CAPITAL.</b></font>")
				to_chat(user, "You succesfully hoist your own flag! <br><font size = 5><span class = 'good'>Long live [capitalize(icon_state)]!</span></font>")
	else
		to_chat(user, SPAN_WARNING("Long live [capitalize(icon_state)]!"))

/obj/structure/flag/campaign/redmenia
	icon_state = "redmenia"
	name = "Redmenia Flag"
	desc = "The flag of Redmenia."
	faction_text = REDFACTION
	original_faction = REDFACTION

/obj/structure/flag/campaign/blugoslavia
	icon_state = "blugoslavia"
	name = "Blugoslavia Flag"
	desc = "The flag of Blugoslavia."
	faction_text = BLUEFACTION
	original_faction = BLUEFACTION

/obj/structure/flag/pole/attackby(obj/item/W as obj, var/mob/living/human/H)
	if(is_cloth_sheet(W))
		var/obj/item/stack/material/cloth_stock = W
		if(cloth_stock.use(5))
			new /obj/structure/flag/pole/custom(src.loc)
			qdel(src)
		else
			to_chat(H, "You need atleast five cloth to do that!")
	else if(istype(W, /obj/item/flagmaker))
		new /obj/structure/flag/pole/custom(src.loc)
		qdel(src)
	else
		..()
	..()
/obj/structure/flag/pole/custom
	icon_state = "cust_flag"
	name = "Flag"
	desc = "A flag."
	var/uncolored = TRUE
	var/flagcolor
	var/symbol
	var/symbolcolor

/obj/structure/flag/pole/custom/attackby(obj/item/W as obj, var/mob/living/human/H)
	if(istype(W, /obj/item/weapon))
		if(W.sharp)
			to_chat(H, "You tear down the flag!")
			new/obj/structure/flag/pole(src.loc)
			qdel(src)

// Symbol choice -> its icon state in icons/obj/flags.dmi.
/// Returns the list of flag symbols available for a pole flag, keyed by name.
/proc/pole_flag_symbols()
	return list("Moon" = "cust_f_moon", "Cross" = "cust_f_cross", "Star" = "cust_f_star", "Sun" = "cust_f_sun", "Plus" = "cust_f_plus", "Saltire" = "cust_f_saltire", "None" = "cust_f_blank")

/// Returns TRUE when symbol is one of the valid pole flag symbols.
/proc/pole_flag_symbol_valid(symbol)
	var/list/symbols = pole_flag_symbols()
	for (var/label in symbols)
		if (symbols[label] == symbol)
			return TRUE
	return FALSE

/// Sets the flag's cloth colour, symbol and symbol colour and redraws it.
/obj/structure/flag/pole/custom/proc/apply_design(new_flagcolor, new_symbol, new_symbolcolor)
	flagcolor = new_flagcolor
	symbol = new_symbol
	symbolcolor = new_symbolcolor
	uncolored = FALSE
	var/image/flag = image("icon" = 'icons/obj/flags.dmi', "icon_state" = "cust_flag_cloth")
	flag.color = flagcolor
	var/image/border = image("icon" = 'icons/obj/flags.dmi', "icon_state" = "cust_flag_outline")
	var/image/csymbol = image("icon" = 'icons/obj/flags.dmi', "icon_state" = symbol)
	csymbol.color = symbolcolor
	overlays = list(flag, border, csymbol)

// C13POLE/1/<cloth colour>/<symbol>/<symbol colour>, or null.
/// Returns the shareable design code of the flag, or null if it has no valid design.
/obj/structure/flag/pole/custom/proc/design_code()
	var/cloth = design_code_colour_out(flagcolor)
	var/mark = design_code_colour_out(symbolcolor)
	if (uncolored || !cloth || !mark || !pole_flag_symbol_valid(symbol))
		return null
	return "C13POLE/1/[cloth]/[copytext(symbol, 8)]/[mark]"

// A pole flag code -> list(cloth, symbol state, symbol colour), or null.
/// Parses a pole flag design code into its fields. Returns null if it is malformed.
/proc/pole_flag_parse(code)
	var/list/F = design_code_fields(code, "POLE")
	if (!F || F.len != 3)
		return null
	var/cloth = design_code_colour_in(F[1])
	var/symbol = "cust_f_[lowertext(F[2])]"
	var/mark = design_code_colour_in(F[3])
	if (!cloth || !mark || !pole_flag_symbol_valid(symbol))
		return null
	return list(cloth, symbol, mark)

/obj/structure/flag/pole/custom/after_load()
	..()
	if (!uncolored && flagcolor && pole_flag_symbol_valid(symbol) && symbolcolor)
		apply_design(flagcolor, symbol, symbolcolor)

/obj/structure/flag/pole/custom/verb/show_design_code()
	set name = "Show Design Code"
	set category = "Object"
	set src in view(1)
	var/code = design_code()
	if (!code)
		to_chat(usr, SPAN_WARNING("The flag has no finished design yet."))
		return
	design_code_show(usr, "Flag design code", code, "Use it on a blank flag on a pole: Use a design code.")

/obj/structure/flag/pole/custom/attack_hand(var/mob/living/human/H)
	if (uncolored && !flagcolor && !symbol && !symbolcolor)
		var/how = WWinput(H, "Paint the flag by hand, or from a design code someone saved?", "Flag Making", "Paint it", list("Paint it", "Use a design code", "Cancel"))
		if (how == "Use a design code")
			var/code = design_code_ask(H, "Flag Making", "Paste the flag's design code (it starts with C13POLE/).")
			if (!code || QDELETED(src) || !uncolored || !within_reach(H, src))
				return
			var/list/design = pole_flag_parse(code)
			if (!design)
				to_chat(H, SPAN_WARNING(design_code_refusal(code, "POLE")))
				return
			apply_design(design[1], design[2], design[3])
			design_code_log(H, "pole flag", "[src]", code)
			return
		if (how != "Paint it")
			return
	if (uncolored)
		var/input = WWinput(H, "Flag Color - Choose a color:", "Flag Color" , "#FFFFFF", "color")
		if (input == null || input == "")
			return
		else

			flagcolor= input
	if (!symbol)
		var/display = list("Moon", "Cross", "Star", "Sun", "Plus", "Saltire", "None", "Cancel")
		var/input =  WWinput(H, "What symbol would you like?", "Flag Making", "Cancel", display)
		playsound(src.loc,'sound/items/ratchet.ogg',40) //rip_pack.ogg
		var/list/symbols = pole_flag_symbols()
		if (input == "Cancel")
			return
		else if (input in symbols)
			symbol = symbols[input]
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	if (!symbolcolor)
		var/input = WWinput(H, "Symbol Color - Choose a color:", "Symbol Color" , "#000000", "color")
		if (input == null || input == "")
			return
		else

			symbolcolor= input
	if (flagcolor && symbol && symbolcolor)
		apply_design(flagcolor, symbol, symbolcolor)
		return
	else
		..()
	..()

// Boards nailed onto a plank wall frame (the frame itself is 2 planks), so a
// plank wall is 6 planks: about 1.5 logs with a saw, against 4 for a log wall.
#define WALLFRAME_PLANK_BOARDS 4

/obj/structure/wallframe
	name = "wall frame"
	desc = "A wooden wall frame, add something like paper, bamboo bundles or wood to it.."
	icon = 'icons/obj/structures.dmi'
	icon_state = "wall_frame"
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	anchored = TRUE
	density = FALSE
	opacity = FALSE

// The wall menu and build wait sleep, so a lagged repeat click can reach here
// after the first build already used this frame. Pay only for a live frame.
/// Takes the payment of cost from item W held by H for building. Returns TRUE if paid.
/obj/structure/wallframe/proc/pay_for_build(obj/item/W, mob/living/human/H, cost)
	if (QDELETED(src) || QDELETED(W) || QDELETED(H) || W.loc != H)
		return FALSE
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		return S.use(cost)
	qdel(W)
	return TRUE

/// Finishes an open doorway and refreshes lighting after the wall's opacity changes.
/obj/structure/wallframe/proc/finish_doorway(obj/covers/wood_wall/doorway, doorway_icon, doorway_name, doorway_desc)
	doorway.icon_state = doorway_icon
	doorway.name = doorway_name
	doorway.desc = doorway_desc
	doorway.density = FALSE
	doorway.opacity = FALSE
	var/turf/site = doorway.loc
	if (istype(site))
		site.recalc_atom_opacity()
		site.reconsider_lights()
		if (!site.has_opaque_atom)
			// Sources excluded by an opaque tile may still reach its neighbors.
			for (var/turf/adjacent in orange(1, site))
				adjacent.reconsider_lights()
	los_invalidate(doorway, TRUE)
	qdel(src)

/obj/structure/wallframe/attackby(obj/item/W as obj, var/mob/living/human/H)
	if(istype(W, /obj/item/stack/material/clay))
		var/input
		var/display = list("Medieval Window - 4", "Medieval Wall - 6","Cancel")
		input =  WWinput(H, "What wall would you like to make?", "Building", "Cancel", display)
		playsound(src.loc,'sound/items/ratchet.ogg',40) //rip_pack.ogg
		if (input == "Cancel")
			return
		else if(input == "Medieval Window - 4")
			if(W.amount >= 4)
				if (do_after(H, 40, src) && pay_for_build(W, H, 4))
					new/obj/structure/window_frame/medieval(src.loc)
					qdel(src)
		else if(input == "Medieval Wall - 6")
			if(W.amount >= 6)
				if (do_after(H, 41, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/medieval(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	else if(istype(W, /obj/item/weapon/paper))
		var/input
		var/display = list("Shoji Door - 1", "Shoji Wall - 1", "Shoji Divider - 1", "Shoji Window - 1", "Cancel")
		input =  WWinput(H, "What wall would you like to make?", "Building", "Cancel", display)
		playsound(src.loc,'sound/effects/rip_pack.ogg',40)
		if (input == "Cancel")
			return
		else if(input == "Shoji Door - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/structure/simple_door/key_door/anyone/shoji(src.loc)
					qdel(src)
		else if(input == "Shoji Wall - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/covers/wood_wall/shoji(src.loc)
					qdel(src)
		else if(input == "Shoji Divider - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/covers/wood_wall/shoji_divider(src.loc)
					qdel(src)
		else if(input == "Shoji Window - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/structure/window_frame/shoji(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	else if(istype(W, /obj/item/stack/material/bamboo))
		var/input = WWinput(H, "What wall would you like to make?", "Building", "Cancel",list ("Bamboo Wall - 3", "Bamboo Doorway - 2", "Bamboo Window - 2", "Cancel"))
		if (input == "Cancel")
			return
		if(input == "Bamboo Wall - 3")
			if(W.amount >= 3)
				if (do_after(H, 40, src) && pay_for_build(W, H, 3))
					new/obj/covers/wood_wall/bamboo(src.loc)
					qdel(src)
		else if(input == "Bamboo Doorway - 2")
			if(W.amount >= 2)
				if (do_after(H, 40, src) && pay_for_build(W, H, 2))
					var/obj/covers/wood_wall/bamboo/doorway = new /obj/covers/wood_wall/bamboo(loc)
					finish_doorway(doorway, "bamboo-door", "bamboo doorway", "A doorway made from bamboo.")
		else if(input == "Bamboo Window - 2")
			if(W.amount >= 2)
				if (do_after(H, 40, src) && pay_for_build(W, H, 2))
					new/obj/structure/window_frame/bamboo(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	else if(istype(W, /obj/item/stack/material/woodplank))
		playsound(loc, 'sound/effects/woodfile.ogg', 100, TRUE) //rip_pack.ogg
		if(W.amount >= WALLFRAME_PLANK_BOARDS)
			if (do_after(H, 40, src) && pay_for_build(W, H, WALLFRAME_PLANK_BOARDS))
				new/obj/covers/wood_wall/adjustable(src.loc)
				qdel(src)
		else
			to_chat(H, "<span class='notice'>You need [WALLFRAME_PLANK_BOARDS] planks to board the wall!</span>")

/* Bamboo Wall-Frame*/

/obj/structure/wallframe/bamboo
	name = "bamboo wall frame"
	desc = "A bamboo wall frame, add something like paper, bamboo bundles or wood to it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "wall_frame_bamboo"

/obj/structure/wallframe/bamboo/attackby(obj/item/W as obj, var/mob/living/human/H)
	if(istype(W, /obj/item/stack/material/wood))
		var/input
		var/display = list("Oriental Window - 4", "Oriental Wall - 6","Oriental Braced Wall (--) - 6", "Oriental Doorway - 6", "Oriental Two Panelled Wall (|) - 6", "Oriental Two Panelled Braced Wall (-|-)", "Oriental Three Panelled Wall (||) - 6",  "Oriental Three Panelled Braced Wall (-|-|-) - 6", "Cancel")
		input =  WWinput(H, "What wall would you like to make?", "Building", "Cancel", display)
		playsound(src.loc,'sound/items/ratchet.ogg',40) //rip_pack.ogg
		if (input == "Cancel")
			return
		else if(input == "Oriental Window - 4")
			if(W.amount >= 4)
				if (do_after(H, 40, src) && pay_for_build(W, H, 4))
					new/obj/structure/window_frame/oriental(src.loc)
					qdel(src)
		else if(input == "Oriental Wall - 6")
			if(W.amount >= 6)
				if (do_after(H, 41, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental(src.loc)
					qdel(src)
		else if(input == "Oriental Braced Wall (--) - 6")
			if(W.amount >= 6)
				if (do_after(H, 43, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental/b(src.loc)
					qdel(src)
		else if(input == "Oriental Doorway - 6")
			if(W.amount >= 6)
				if (do_after(H, 40, src) && pay_for_build(W, H, 6))
					var/obj/covers/wood_wall/oriental/doorway = new /obj/covers/wood_wall/oriental(loc)
					finish_doorway(doorway, "oriental-door", "oriental doorway", "An east-oriental style doorway.")
		else if(input == "Oriental Two Panelled Wall (|) - 6")
			if(W.amount >= 6)
				if (do_after(H, 42, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental/twop(src.loc)
					qdel(src)
		else if(input == "Oriental Two Panelled Braced Wall (-|-)")
			if(W.amount >= 6)
				if (do_after(H, 42, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental/twop/b(src.loc)
					qdel(src)
		else if(input == "Oriental Three Panelled Wall (||) - 6")
			if(W.amount >= 6)
				if (do_after(H, 42, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental/threep(src.loc)
					qdel(src)
		else if(input == "Oriental Three Panelled Braced Wall (-|-|-) - 6")
			if(W.amount >= 6)
				if (do_after(H, 42, src) && pay_for_build(W, H, 6))
					new/obj/covers/wood_wall/oriental/threep/b(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	else if(istype(W, /obj/item/weapon/paper))
		var/input
		var/display = list("Shoji Door - 1", "Shoji Wall - 1", "Shoji Divider - 1", "Shoji Window - 1", "Cancel")
		input =  WWinput(H, "What wall would you like to make?", "Building", "Cancel", display)
		playsound(src.loc,'sound/effects/rip_pack.ogg',40)
		if (input == "Cancel")
			return
		else if(input == "Shoji Door - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/structure/simple_door/key_door/anyone/shoji(src.loc)
					qdel(src)
		else if(input == "Shoji Wall - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/covers/wood_wall/shoji(src.loc)
					qdel(src)
		else if(input == "Shoji Divider - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/covers/wood_wall/shoji_divider(src.loc)
					qdel(src)
		else if(input == "Shoji Window - 1")
			if(W.amount >= 1)
				if (do_after(H, 40, src) && pay_for_build(W, H, 1))
					new/obj/structure/window_frame/shoji(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")
	else if(istype(W, /obj/item/stack/material/bamboo))
		var/input = WWinput(H, "What wall would you like to make?", "Building", "Cancel",list ("Bamboo Wall - 3", "Bamboo Doorway - 2", "Bamboo Window - 2", "Cancel"))
		if (input == "Cancel")
			return
		if(input == "Bamboo Wall - 3")
			if(W.amount >= 3)
				if (do_after(H, 40, src) && pay_for_build(W, H, 3))
					new/obj/covers/wood_wall/bamboo(src.loc)
					qdel(src)
		else if(input == "Bamboo Doorway - 2")
			if(W.amount >= 2)
				if (do_after(H, 40, src) && pay_for_build(W, H, 2))
					var/obj/covers/wood_wall/bamboo/doorway = new /obj/covers/wood_wall/bamboo(loc)
					finish_doorway(doorway, "bamboo-door", "bamboo doorway", "A doorway made from bamboo.")
		else if(input == "Bamboo Window - 2")
			if(W.amount >= 2)
				if (do_after(H, 40, src) && pay_for_build(W, H, 2))
					new/obj/structure/window_frame/bamboo(src.loc)
					qdel(src)
		else
			to_chat(H, "<span class='notice'>That does not exist!</span>")

////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////SHIP////////////////////////////////////////////////////////////////////////////////////////////////////////
/obj/structure/ship_bow
	name = "bowstir"
	desc = "A large bow mast, for the front of a ship."
	icon = 'icons/obj/vehicles/bow.dmi'
	icon_state = "bowstir"
	layer = 5
	density = FALSE
	anchored = TRUE
	crushable = FALSE

//////////////////////////////////////////////////////////////////////////////
//////////////////////TORCH STAND/////////////////////////////////////////////
/obj/structure/torch_stand
	name = "torch mount"
	desc = "A mount to affix torches or lanterns to the wall"
	icon = 'icons/obj/structures.dmi'
	icon_state = "torch_stand"
	item_state = "torch_stand"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/obj/item/weapon/storage/internal/storage // carried
	var/max_storage = 3
	var/brightness_on = 5 //luminosity when on
	crushable = FALSE

/obj/structure/torch_stand/update_icon()
	if (dir == 1)
		pixel_y = 32
	else
		pixel_y = 0
	if (storage && storage.contents.len > 0)
		for (var/obj/item/flashlight/torch/TOR in src.storage.contents)
			if (TOR.on == TRUE)
				icon_state = "torch_stand1_on"
				set_light(1)
				light_color = "#FCDA7C"
				light_range = 4
				return
			else
				icon_state = "torch_stand1"
				set_light(0)
				light_color = null
				light_range = 0
				return
		for (var/obj/item/flashlight/lantern/LAN in src.storage.contents)
			if (LAN.on == TRUE)
				icon_state = "torch_stand_lantern_on"
				set_light(1)
				light_color = "#FCDA7C"
				light_range = 6
				return
			else
				icon_state = "torch_stand_lantern"
				set_light(0)
				return

	// Empty mount (or a burnt-out torch was just deleted): drop the lit sprite and its light.
	icon_state = "torch_stand"
	set_light(0)
	light_color = null
	light_range = 0

// The mount's storage changes through the storage HUD, which never calls back into the
// mount, so refresh the mount whenever its internal storage updates.
/obj/item/weapon/storage/internal/update_icon()
	..()
	if (istype(master_item, /obj/structure/torch_stand))
		var/obj/structure/torch_stand/TS = master_item
		TS.update_icon()

/obj/structure/torch_stand/after_load()
	..()
	ensure_storage()
	update_icon()

/obj/structure/torch_stand/New()
	..()
	ensure_storage()
	update_icon()

// A load replaces the constructor's holder with the saved one; bind whichever
// holder the mount now contains back to the mount and its torch/lantern rules.
/// Makes sure the torch stand has an internal storage holding one small item, creating it if needed.
/obj/structure/torch_stand/proc/ensure_storage()
	if (!storage || QDELETED(storage) || storage.loc != src)
		storage = null
		for (var/obj/item/weapon/storage/internal/candidate in contents)
			if (!QDELETED(candidate))
				storage = candidate
				break
		if (!storage)
			storage = new/obj/item/weapon/storage/internal(src)
	storage.master_item = src
	storage.storage_slots = 1
	storage.max_w_class = 2
	storage.max_storage_space = max_storage*3
	storage.can_hold = list(/obj/item/flashlight/torch, /obj/item/flashlight/lantern)
	return storage

/obj/structure/torch_stand/can_dismantle_with_hammer(mob/user)
	if (storage && storage.contents.len)
		to_chat(user, SPAN_WARNING("Remove the light from \the [src] first."))
		return FALSE
	return ..()

/obj/structure/torch_stand/Destroy()
	qdel(storage)
	storage = null
	..()

/obj/structure/torch_stand/attack_hand(mob/user as mob)
	if (istype(user, /mob/living/human) && within_reach(user, src))
		storage.open(user)
		update_icon()
	else
		return

/obj/structure/torch_stand/MouseDrop(obj/over_object as obj)
	if (storage.handle_mousedrop(usr, over_object))
		..(over_object)
		update_icon()

/obj/structure/torch_stand/attackby(obj/item/W as obj, mob/user as mob)
	..()
	if (storage)
		storage.attackby(W, user)
	update_icon()

/obj/structure/torch_stand/full

/obj/structure/torch_stand/full/New()
	..()
	new /obj/item/flashlight/torch/on(src.storage)
	update_icon()

/obj/structure/torch_stand/lantern

/obj/structure/torch_stand/lantern/New()
	..()
	new /obj/item/flashlight/lantern/on(src.storage)
	update_icon()

//////////////////////////CAMONET/////////////////////////////////

/obj/structure/camonet
	name ="camonet"
	icon = 'icons/obj/structures.dmi'
	icon_state ="camonet"
	layer = MOB_LAYER + 8
	alpha = 175
	density = FALSE
	anchored = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	mouse_opacity = FALSE


///////////////////////CARGO CONTAINERS///////////////////////////

/obj/structure/cargo_container
	name = "cargo container"
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "container1"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 96
	bound_height = 64
	crushable = FALSE

/obj/structure/cargo_container/New()
	var/number = rand(1,5)
	icon_state = "container[number]"

/////////////////////CONSTRUCTION PROPS///////////////////////

/obj/structure/machinery/water_pump
	name = "water pump"
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "waterpump"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 96
	bound_height = 96
	crushable = FALSE

/obj/structure/machinery/construction_crane
	name = "crane"
	icon = 'icons/obj/decals_wider.dmi'
	icon_state = "crane"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 64
	bound_height = 64
	crushable = FALSE

/obj/structure/machinery/construction_crane/New()
	if (dir == NORTH || dir == EAST)//Need to find another way to displace bounds than bound_x;bound_y
		bound_width = 64
		bound_height = 64
	else
		bound_width = 64
		bound_height = 64

/obj/structure/machinery/construction_crane/excavator
	name = "excavator"
	icon_state = "excavator"

/obj/structure/machinery/forklift
	name = "forklift"
	desc = "\'A lift for forks\', this one seems to be out of battery, missing the fuel tank, spark plugs an-- Oh! And the engine is missing too."
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "forklift"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 64
	bound_height = 64
	crushable = FALSE

/obj/structure/truck
	name = "transport truck"
	desc = "Doesn't look like this is moving soon."
	icon = 'icons/obj/vehicles/wip_vehicles.dmi'
	icon_state = "truck"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 64
	bound_height = 128
	crushable = FALSE

/obj/structure/radome
	name = "radio dome"
	icon = 'icons/obj/decals_widest.dmi'
	icon_state = "radome"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	bound_width = 128
	bound_height = 128
	crushable = FALSE

/obj/structure/medical_divider
	name = "medical divider"
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "medical_divider_half"
	density = FALSE
	flammable = TRUE
	anchored = TRUE

/obj/structure/medical_divider/full
	icon_state = "medical_divider_full"
	density = TRUE
	flammable = TRUE
	anchored = TRUE
