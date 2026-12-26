/obj/structure/gatecontrol
	name = "gate control"
	desc = "Controls nearby gates."
	icon = 'icons/obj/structures.dmi'
	icon_state = "gate_control"
	anchored = TRUE
	var/cooldown = 0
	var/distance = 3
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = 3.01
	crushable = FALSE

/obj/structure/gatecontrol/blastcontrol
	name = "blast door control"
	desc = "Controls nearby blastdoors."
	icon = 'icons/obj/structures.dmi'
	icon_state = "blast_control"
	anchored = TRUE
	distance = 5
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/gatecontrol/blastcontrol/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/blast/G in range(distance,src.loc))
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the blast doors!</span>",
									"<span class='notice'>You close the blast doors.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 3 SECONDS
				playsound(G.loc, 'sound/effects/rollermove.ogg', 100)
				G.icon_state = "blast"
				flick("blastclosing",G)
				spawn(10)
					playsound(G.loc, 'sound/effects/lever.ogg', 100)
					G.density = TRUE
					G.opacity = TRUE
					los_invalidate(G, TRUE)
					G.refresh_gate_lighting()
			else
				user.visible_message("<span class='warning'>[user] opens the blast doors!</span>",
									"<span class='notice'>You open the blast doors.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 3 SECONDS
				playsound(G.loc, 'sound/effects/lever.ogg', 100)
				G.icon_state = "blastopen"
				flick("blastopening",G)
				spawn(10)
					playsound(G.loc, 'sound/effects/rollermove.ogg', 100)
					G.density = FALSE
					G.opacity = FALSE
					los_invalidate(G, TRUE)
					G.refresh_gate_lighting()

/obj/structure/gatecontrol/blastcontrol/garage
	name = "garage shutter control"
	desc = "Controls nearby garage shutters"

/obj/structure/gatecontrol/blastcontrol/garage/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/blast/G in range(distance,src.loc))
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the shutters!</span>",
									"<span class='notice'>You close the shutters.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 6 SECONDS
				G.icon_state = "garage_closed"
				flick("garage_closing",G)
				playsound(G.loc, 'sound/effects/garage.ogg', 100)
				spawn(13)
					G.density = TRUE
					G.opacity = TRUE
					los_invalidate(G, TRUE)
					G.refresh_gate_lighting()
			else
				user.visible_message("<span class='warning'>[user] opens the shutters!</span>",
									"<span class='notice'>You open the shutters.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 6 SECONDS
				G.icon_state = "garage_open"
				flick("garage_opening",G)
				playsound(G.loc, 'sound/effects/garage.ogg', 100)
				spawn(13)
					G.density = FALSE
					G.opacity = FALSE
					los_invalidate(G, TRUE)
					G.refresh_gate_lighting()

/obj/structure/gatecontrol/sandstone
	name = "gate control"

/obj/structure/gatecontrol/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/G in range(distance,src.loc))
			if (G.is_iron_grid_gate())
				if (G.set_iron_grid_open(!G.open))
					var/action = G.open ? "open" : "close"
					user.visible_message("<span class='warning'>[user] [action]s the gates!</span>", "<span class='notice'>You [action] the gates.</span>", "<span class='notice'>You hear something [G.open ? "opening" : "closing"].</span>")
					cooldown = world.time + 6 SECONDS
				continue
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the gates!</span>",
									"<span class='notice'>You close the gates.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 6 SECONDS
				if (G.name == "gate")
					playsound(G.loc, 'sound/effects/castle_gate.ogg', 100)
					flick("gate_closing", G)
					G.icon_state = "gate0"
					spawn(30)
						G.density = TRUE
			else
				user.visible_message("<span class='warning'>[user] opens the gates!</span>",
									"<span class='notice'>You open the gates.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 6 SECONDS
				if (G.name == "gate")
					playsound(G.loc, 'sound/effects/castle_gate.ogg', 100)
					flick("gate_opening", G)
					G.icon_state = "gate1"
					spawn(30)
						G.density = FALSE

/obj/structure/gatecontrol/sandstone/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/sandstone/G in range(distance,src.loc))
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the gates!</span>",
									"<span class='notice'>You close the gates.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 6 SECONDS
				playsound(G.loc, 'sound/effects/castle_gate.ogg', 100)
				G.icon_state = "s_gate0"
				flick("s_gate_closing",G)
				spawn(30)
					G.density = TRUE
			else
				user.visible_message("<span class='warning'>[user] opens the gates!</span>",
									"<span class='notice'>You open the gates.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 6 SECONDS
				playsound(G.loc, 'sound/effects/castle_gate.ogg', 100)
				G.icon_state = "s_gate1"
				flick("s_gate_opening",G)
				spawn(30)
					G.density = FALSE

/obj/structure/gate
	name = "gate"
	desc = "An iron gate."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "gate0"
	anchored = TRUE
	density = TRUE
	var/open = FALSE
	health = 600
	maxhealth = 600
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE

/obj/structure/gate/open
	name = "gate"
	desc = "An iron gate."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "gate1"
	anchored = TRUE
	density = FALSE
	open = TRUE

/// Only the old arched iron gate and its pre-opened map preset use these states.
/// Other gate families have distinct controllers and animations.
/obj/structure/gate/proc/is_iron_grid_gate()
	return type == /obj/structure/gate || type == /obj/structure/gate/open

/obj/structure/gate
	var/tmp/iron_grid_moving = FALSE

/// Use one transition for both mechanical and older gate controls.
/obj/structure/gate/proc/set_iron_grid_open(raise)
	if (!is_iron_grid_gate() || iron_grid_moving || open == raise)
		return FALSE
	iron_grid_moving = TRUE
	open = raise
	// The grid moves on each viewer's client once, then rests on the end still; it turns solid or passable when it gets there.
	flick(raise ? "gate_opening" : "gate_closing", src)
	icon_state = raise ? "gate1" : "gate0"
	playsound(loc, 'sound/effects/castle_gate.ogg', 100)
	addtimer(CALLBACK(src, PROC_REF(finish_iron_grid_motion), raise), 3 SECONDS)
	return TRUE

/// Finishes raising or lowering the iron grid and sets the gate's final state.
/obj/structure/gate/proc/finish_iron_grid_motion(raise)
	iron_grid_moving = FALSE
	if (open != raise)
		return
	icon_state = raise ? "gate1" : "gate0"
	density = !raise

/// A reload loses the finish timer, so settle the iron grid from its saved open flag.
/obj/structure/gate/after_load()
	..()
	if (is_iron_grid_gate())
		iron_grid_moving = FALSE
		icon_state = open ? "gate1" : "gate0"
		density = !open

/obj/structure/gate/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/siegeladder))
		var/obj/item/weapon/siegeladder/ladder = W
		user.visible_message("<span class='danger'>\The [user] starts deploying \the [W.name].</span>",
							"<span class='notice'>You start deploying \the [W.name].</span>",
							"You hear something being deployed.")
		if (do_after(user, 8 SECONDS, src) && ladder.deploy_on(src, user))
			user.visible_message("<span class='danger'>\The [user] has deployed \the [W.name]!</span>",
								"<span class='notice'>You have deployed \the [W.name]!</span>",
								"You hear something being deployed.")
			return
	if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WRENCH) && !is_tool(W, TOOL_HAMMER)) //No weapons can harm me! If not weapon and not a wrench.
		user.visible_message("<span class='warning'>[user] hits \the [src] uselessly!</span>",
							"<span class='warning'>You hit \the [src] uselessly!</span>",
							"You hear something being hit!")

	..()

/obj/structure/gate/blast
	name = "blast door"
	desc = "A thick steel blast door."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "blast"
	anchored = TRUE
	opacity = TRUE
	density = TRUE
	health = 1200
	maxhealth = 1200
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/gate/blast/open
	name = "blast door"
	desc = "A thick steel blast door."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "blastopen"
	opacity = FALSE
	anchored = TRUE
	density = FALSE
	health = 1200
	maxhealth = 1200
	not_movable = TRUE
	not_disassemblable = TRUE
	open = TRUE

/obj/structure/gate/blast/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WRENCH) && !is_tool(W, TOOL_HAMMER)) //No weapons can harm me! If not weapon and not a wrench.
		user.visible_message("<span class='warning'>[user] hits \the [src] uselessly!</span>",
							"<span class='warning'>You hit \the [src] uselessly!</span>",
							"You hear something being hit!")
		..()

/// Recalculates opacity and lights on the gate's tile after it moves.
/obj/structure/gate/blast/proc/refresh_gate_lighting()
	var/turf/T = loc
	if (isturf(T))
		T.recalc_atom_opacity()
		T.reconsider_lights()

/// The controls change open at once but the look only after a spawn(), so rebuild it from open.
/obj/structure/gate/blast/after_load()
	..()
	var/garage = istype(src, /obj/structure/gate/blast/garage)
	icon_state = open ? (garage ? "garage_open" : "blastopen") : (garage ? "garage_closed" : "blast")
	density = !open
	opacity = !open
	refresh_gate_lighting()

/obj/structure/gate/blast/garage
	name = "garage shutter"
	desc = "A steel garage shutter."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "garage_closed"
	anchored = TRUE
	opacity = TRUE
	density = TRUE
	health = 800
	maxhealth = 800
	not_movable = TRUE

/obj/structure/gate/blast/garage/open
	name = "garage shutter"
	desc = "A steel garage shutter."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "garage_open"
	opacity = FALSE
	anchored = TRUE
	density = FALSE
	health = 800
	maxhealth = 800
	not_movable = TRUE
	open = TRUE

/obj/structure/gate/blast/garage/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WELDER)) //No weapons can harm me!
		user.visible_message("<span class='warning'>[user] hits \the [src] uselessly!</span>",
							"<span class='warning'>You hit \the [src] uselessly!</span>",
							"You hear something being hit!")
	else if (is_tool(W, TOOL_WELDER)) //ARGH! MY ONLY WEAKNESS... WELDINGTOOLS!
		user.visible_message("<span class='warning'>[user] starts cutting through \the [src]...</span>",
							"<span class='notice'>You start cutting through \the [src]...</span>",
							"You hear something being cut.")
		playsound(loc, 'sound/effects/extinguish.ogg', 50, TRUE)
		if (do_after(user, 5 SECONDS, src))
			qdel(src)
			return

/obj/structure/gate/sandstone
	name = "sandstone gate"
	icon_state = "s_gate0"
	anchored = TRUE
	density = TRUE

/obj/structure/gate/sandstone/open
	icon_state = "s_gate1"
	anchored = TRUE
	density = FALSE
	open = TRUE

/obj/structure/gate/whiterun
	name = "whiterun gate"
	desc = "A large wooden double door"
	icon = 'icons/obj/doors/gates_64x96.dmi'
	icon_state = "whiterun1"
	anchored = TRUE
	density = TRUE
	health = 1000
	maxhealth = 1000
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = MOB_LAYER + 0.01
	bound_width = 64
	bound_height = 64

/obj/structure/gate/whiterun/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WRENCH) && !is_tool(W, TOOL_HAMMER)) //No weapons can harm me! If not weapon and not a wrench.
		user.visible_message("<span class='warning'>[user] hits the gate uselessly!</span>",
							"<span class='warning'>You hit the gate uselessly!</span>",
							"You hear something being hit!")
	else
		..()

/obj/structure/gate/whiterun/r
	name = "Whiterun gate"
	icon_state = "whiterun2"

/obj/structure/gate/whiterun/l
	name = "Whiterun gate"
	icon_state = "whiterun1"

/obj/structure/gate/ex_act(severity)
	switch(severity)
		if (1)
			health -= maxhealth
		if (2)
			health -= rand(100, 300)
		if (3)
			health -= rand(50, 100)
			
	if (health <= 0)
		visible_message("<span class='danger'>\The [src] is blown apart!</span>")
		qdel(src)
		return

/obj/structure/gatecontrol/whiterun
	name = "gate control"
	desc = "Controls nearby gates."
	icon = 'icons/obj/structures.dmi'
	icon_state = "gate_control"
	anchored = TRUE
	distance = 6
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/gatecontrol/whiterun/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/whiterun/r/G in range(distance,src.loc))
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the gates!</span>",
									"<span class='notice'>You close the gates.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 6 SECONDS
				if (G.name == "Whiterun gate")
					playsound(loc, 'sound/effects/castle_gate.ogg', 100)
					G.icon_state = "whiterun2"
					flick("whiterun2_closing",G)
					spawn(9) // as long as the swing
						G.density = TRUE
			else
				user.visible_message("<span class='warning'>[user] opens the gates!</span>",
									"<span class='notice'>You open the gates.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 6 SECONDS
				if (G.name == "Whiterun gate")
					playsound(loc, 'sound/effects/castle_gate.ogg', 100)
					G.icon_state = "whiterun2_open"
					flick("whiterun2_opening",G)
					spawn(9) // as long as the swing
						G.density = FALSE

		for (var/obj/structure/gate/whiterun/l/G in range(distance,src.loc))
			if (G.open)
				user.visible_message("<span class='warning'>[user] closes the gates!</span>",
									"<span class='notice'>You close the gates.</span>",
									"You hear something closing.")
				G.open = FALSE
				cooldown = world.time + 6 SECONDS
				if (G.name == "Whiterun gate")
					playsound(loc, 'sound/effects/castle_gate.ogg', 100)
					G.icon_state = "whiterun1"
					flick("whiterun1_closing",G)
					spawn(9) // as long as the swing
						G.density = TRUE
			else
				user.visible_message("<span class='warning'>[user] opens the gates!</span>",
									"<span class='notice'>You open the gates.</span>",
									"You hear something opening.")
				G.open = TRUE
				cooldown = world.time + 6 SECONDS
				if (G.name == "Whiterun gate")
					playsound(loc, 'sound/effects/castle_gate.ogg', 100)
					G.icon_state = "whiterun1_open"
					flick("whiterun1_opening",G)
					spawn(9) // as long as the swing
						G.density = FALSE

/////////////////////////////////////////////////////////////////////////////////
/obj/structure/gate/barrier
	name = "barrier gate"
	desc = "A long barrier gate."
	icon = 'icons/obj/doors/gates_64x64.dmi'
	icon_state = "barriergate"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	health = 100
	maxhealth = 100
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = MOB_LAYER + 0.01
	climbable = TRUE
	open = FALSE
	var/cooldown = 0
	bound_width = 64
	crushable = TRUE

/obj/structure/gate/barrier/vertical
	name = "barrier gate"
	desc = "A long barrier gate."
	icon = 'icons/obj/doors/gates_64x64.dmi'
	icon_state = "barriergate_vertical_left"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	health = 100
	maxhealth = 100
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = MOB_LAYER + 0.01
	climbable = TRUE
	open = FALSE
	bound_width = 32
	bound_height = 64 // Only left facing version present because the rest of those variables, a solution would be to separate the open states from the closed states by making two separate .dmi files, where one's icon sizes are 64x32px, while the other one is 32x64px (not tested though)

/obj/structure/gate/barrier/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		if (open)
			user.visible_message("<span class='notice'>[user] closes the barrier gate!</span>",
								"<span class='notice'>You close the barrier gate.</span>",
								"You hear something closing.")
			open = FALSE
			cooldown = world.time + 2 SECONDS
			playsound(loc, 'sound/effects/lever.ogg', 100)
			icon_state = "barriergate"
			density = TRUE
			return
		else
			user.visible_message("<span class='notice'>[user] opens the barrier gate!</span>",
								"<span class='notice'>You open the barrier gate.</span>",
								"You hear something opening.")
			open = TRUE
			cooldown = world.time + 2 SECONDS
			playsound(loc, 'sound/effects/lever.ogg', 100)
			icon_state = "barriergate_open"
			density = FALSE
			return

/obj/structure/gate/barrier/vertical/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		if (open)
			user.visible_message("<span class='notice'>[user] closes the barrier gate!</span>",
								"<span class='notice'>You close the barrier gate.</span>",
								"You hear something closing.")
			open = FALSE
			cooldown = world.time + 2 SECONDS
			playsound(loc, 'sound/effects/lever.ogg', 100)
			icon_state = "barriergate_vertical_left"
			density = TRUE
			return
		else
			user.visible_message("<span class='notice'>[user] opens the barrier gate!</span>",
								"<span class='notice'>You open the barrier gate.</span>",
								"You hear something opening.")
			open = TRUE
			cooldown = world.time + 2 SECONDS
			playsound(loc, 'sound/effects/lever.ogg', 100)
			icon_state = "barriergate_vertical_left_open"
			density = FALSE
			return

//Make it destroyable as it takes basis from the usual gates which can't be broken, using a weapon simply says "You hit the gate uselessly."

/////Pseudo-Elavators///// Currently designed for a 2x2 enclosed space, code needs to be overhauled in case we want bigger, more complex elevators (see about porting Baystation's turbolifts)

/obj/structure/gate/elevator_door
	name = "elevator door"
	desc = "An elevator."
	icon = 'icons/obj/doors/doors_64x32.dmi'
	icon_state = "elevator_door"
	anchored = TRUE
	density = TRUE
	opacity = TRUE
	health = 200
	maxhealth = 200
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = MOB_LAYER + 0.01
	open = FALSE
	bound_width = 64
	var/list/opacity_objects = list()

/obj/structure/gate/elevator_door/New()
	..()
	var/atom/movable/S = new (locate(x+1,y,z))
	S.anchored = 1
	S.icon = null
	S.verbs.Cut()
	opacity_objects += S
	refresh_panel_lighting(opacity)

/obj/structure/gate/elevator_door/Destroy()
	for(var/atom/movable/S in opacity_objects)
		qdel(S)
	..()

/obj/structure/gate/elevator_door/proc/refresh_panel_lighting(state)
	var/list/affected_turfs = list()
	if (isturf(loc))
		affected_turfs |= loc
	for (var/atom/movable/S in opacity_objects)
		if (S.opacity != state)
			S.opacity = state
			los_invalidate(S, TRUE)
		if (isturf(S.loc))
			affected_turfs |= S.loc
	// A stationary light can sample both panels on the same update.
	for (var/turf/T in affected_turfs)
		T.recalc_atom_opacity()
	for (var/turf/T in affected_turfs)
		T.reconsider_lights()

/// Opens or closes the elevator door with sound and animation.
/obj/structure/gate/elevator_door/proc/toggle()
	playsound(src.loc, 'sound/effects/elevatordoor.ogg', 100)
	if (open)
		visible_message("The elevator door closes.")
		open = FALSE
		icon_state = "elevator_door"
		flick("elevator_doorclosing",src)
		spawn(6)
			density = TRUE
			opacity = TRUE
			los_invalidate(src, TRUE)
			refresh_panel_lighting(opacity)
	else
		visible_message("The elevator door opens.")
		open = TRUE
		icon_state = "elevator_dooropen"
		flick("elevator_dooropening",src)
		spawn(6)
			density = FALSE
			opacity = FALSE
			los_invalidate(src, TRUE)
			refresh_panel_lighting(opacity)
	autoclose()
	return

/// Closes the elevator door after 10 seconds if it is still open.
/obj/structure/gate/elevator_door/proc/autoclose()
	spawn(10 SECONDS)
		if (src.open)
			src.toggle()
			return

/obj/structure/gatecontrol/elevator_door
	name = "elevator door button"
	desc = "Calls for an elevator."
	icon = 'icons/obj/structures.dmi'
	icon_state = "lift_panel2"
	anchored = TRUE
	distance = 5
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/gatecontrol/elevator_door/attack_hand(var/mob/user as mob)
	if (cooldown <= world.time)
		for (var/obj/structure/gate/elevator_door/D in range(distance,src.loc))
			D.toggle()
		cooldown = world.time + 6 SECONDS

/obj/structure/elevator_button
	name = "elevator control button"
	icon = 'icons/obj/structures.dmi'
	icon_state = "lift_panel"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE
	var/next_activation = -1

/// Resets the button's cooldown and closes any open elevator doors nearby. Returns FALSE.
/obj/structure/elevator_button/proc/cancel_save_transfer()
	next_activation = world.time
	for (var/obj/structure/gate/elevator_door/D in range(4, src.loc))
		if (!D.open) D.toggle()
	return FALSE

/obj/structure/elevator_button/attack_hand(var/mob/user as mob)
	if (persistence_save_active()) return FALSE
	if (world.time < next_activation)
		next_activation = world.time + 5 SECONDS
	else
		next_activation = world.time + 15 SECONDS
		for (var/obj/structure/gate/elevator_door/D in range(4,src.loc))
			if (D.open)
				D.toggle()
		spawn(5)
			visible_message("The elevator is departing!")
			spawn(10)
				if (gcDestroyed || gc_destroyed) return FALSE
				if (persistence_save_active()) return cancel_save_transfer()
				for (var/mob/M in range(1, src))
					if (M.z == 1)
						if (!M.persistence_set_z(2)) return cancel_save_transfer()
					else if (M.z == 2)
						if (!M.persistence_set_z(1)) return cancel_save_transfer()
					to_chat(M, "The elevator has arrived!")
				for (var/obj/O in range(1, src))
					if (!O.anchored && !istype(O, /obj/structure/elevator_button/) && !istype (O, /obj/covers/))
						if (O.z == 1)
							if (!O.persistence_set_z(2)) return cancel_save_transfer()
						else if (O.z == 2)
							if (!O.persistence_set_z(1)) return cancel_save_transfer()
				spawn(5)
					var/destination_upper = locate(src.x, src.y, src.z+1)
					var/destination_lower = locate(src.x, src.y, src.z-1)
					if (src.z == 1)
						for (var/obj/structure/gate/elevator_door/D in range(4,destination_upper))
							D.toggle()
							playsound(destination_upper, 'sound/effects/elevatording.ogg', 100)
					else
						for (var/obj/structure/gate/elevator_door/D in range(4,destination_lower))
							D.toggle()
							playsound(destination_lower, 'sound/effects/elevatording.ogg', 100)
//////////////////////////////////////////////////////////////////////////////////////////////////
