// Containerised freight (1950s on): a steel shipping container is a huge crate
// too heavy to drag by hand. A diesel forklift lifts any crate or container
// off the tile its forks face and sets it down again; an electric container
// crane on the quay swings one between any free tiles within its reach, deck
// tiles of a moored ship or a flatcar included.

#define CONTAINER_CRANE_REACH 4
#define CONTAINER_CRANE_POWER 40

/obj/structure/closet/crate/shipping_container
	name = "shipping container"
	desc = "A corrugated steel box of standard size with locking bars on its doors. It holds a great deal and is far too heavy to drag: move it with a forklift or a container crane."
	icon = 'icons/obj/containers_freight.dmi'
	icon_state = "shipping_container"
	icon_opened = "shipping_container_open"
	icon_closed = "shipping_container"
	anchored = TRUE
	climbable = TRUE
	storage_capacity = 30 * MOB_MEDIUM
	storagecap = 300

// A crate the forks or the crane can take: anything crate-shaped not already being moved.
/// Returns TRUE when A is a crate that freight lifting gear can pick up.
/proc/freight_liftable(atom/movable/A)
	return istype(A, /obj/structure/closet/crate) && isturf(A.loc) && !QDELETED(A)

// A tile a lifted crate may be set down on.
/// Returns text explaining why freight cannot be set down on turf T, or null when it can.
/proc/freight_set_down_refusal(turf/T, atom/who = null)
	if (!T || T.density)
		return "There is no room there."
	if (istype(T, /turf/floor/beach/water) && !T.iscovered())
		return "It would sink there."
	for (var/atom/movable/A in storey_contents(T, who))
		if (A.density && !ismob(A))
			return "Something is in the way there."
		if (istype(A, /obj/structure/closet/crate))
			return "A crate already stands there."
	return null

// ---- The forklift ----

/obj/structure/vehicle/motorcycle/forklift
	name = "forklift"
	desc = "A small diesel truck with a mast and two forks. Drive it up to a crate or container and work the forks to lift it; work them again to set it down in front."
	icon = 'icons/obj/containers_freight.dmi'
	icon_state = "forklift"
	health = 200
	vehicle_m_delay = 5
	var/obj/structure/closet/crate/load = null // carried

/obj/structure/vehicle/motorcycle/forklift/New()
	..()
	// A save or crossing rebuild brings its own engine, tank and controls.
	if (persistence_saved_atom_construction)
		return
	fueltank = new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike(src)
	engine = new /obj/structure/engine/internal/diesel(src)
	engine.enginesize = 1500
	engine.weight = 20 * (engine.enginesize / 1000)
	engine.name = "1500cc diesel engine"
	engine.maxpower *= (engine.enginesize / 1000)
	engine.fuelefficiency *= (engine.enginesize / 1000)
	SET_LAZY_ON(engine, fueltank, fueltank)
	engine.connections += axis
	dwheel.forceMove(src)

// No rider overlays: the forklift is drawn whole.
/obj/structure/vehicle/motorcycle/forklift/update_overlay()
	return

/obj/structure/vehicle/motorcycle/forklift/update_customdesc()
	if (engine && fueltank?.reagents)
		desc = "[initial(desc)] It has [fueltank.reagents.total_volume] of [fueltank.reagents.maximum_volume] units of diesel left."

/obj/structure/vehicle/motorcycle/forklift/update_icon()
	..()
	icon_state = load ? "forklift_loaded" : "forklift"

/obj/structure/vehicle/motorcycle/forklift/examine(mob/user)
	..()
	if (load)
		to_chat(user, "It is carrying \the [load].")

/obj/structure/vehicle/motorcycle/forklift/Destroy()
	if (load)
		load.forceMove(get_turf(src))
		load = null
	return ..()

/obj/structure/vehicle/motorcycle/forklift/verb/work_forks()
	set name = "Work forks"
	set category = null
	set src in view(1)
	if (!isliving(usr) || usr.incapacitated())
		return
	forks(usr)

// Lifts the crate the forks face, or sets the load down there. Returns the message.
/// Raises or lowers the forklift forks for user, picking up or setting down its load in front.
/obj/structure/vehicle/motorcycle/forklift/proc/forks(mob/user)
	var/turf/front = get_step(src, dir)
	var/message
	if (load)
		message = freight_set_down_refusal(front, src)
		if (!message)
			load.forceMove(front)
			message = "You set \the [load] down."
			load = null
	else
		var/obj/structure/closet/crate/C = null
		for (var/obj/structure/closet/crate/candidate in storey_contents(front, src))
			if (freight_liftable(candidate))
				C = candidate
				break
		if (!C)
			message = "There is no crate in front of the forks."
		else if (C.opened)
			message = "Shut \the [C] first."
		else
			C.forceMove(src)
			load = C
			message = "You lift \the [C] on the forks."
	update_icon()
	if (user)
		to_chat(user, message)
	return message

// ---- The container crane ----

/obj/structure/container_crane
	name = "container crane"
	desc = "A steel gantry with a trolley and a spreader. Wire it to a powered cable, drag a crate or container within four tiles onto it to hoist it, then click it to set the load down on a free tile within reach."
	icon = 'icons/obj/containers_freight.dmi'
	icon_state = "container_crane"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/obj/structure/closet/crate/held = null // carried

/obj/structure/container_crane/Destroy()
	if (held)
		held.forceMove(get_turf(src))
		held = null
	return ..()

/obj/structure/container_crane/examine(mob/user)
	..()
	to_chat(user, held ? "\The [held] hangs from the spreader." : "The spreader is empty.")

/obj/structure/container_crane/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	return ..()

// One haul's worth of power from the grid.
/// Returns TRUE when the crane can draw the power it needs.
/obj/structure/container_crane/proc/crane_powered()
	powerneeded = CONTAINER_CRANE_POWER
	. = powersource && draw_cable_power()
	powerneeded = 0

/// Plays the crane's working animation.
/obj/structure/container_crane/proc/working()
	flick("container_crane_on", src)

// Hoists C; null on success, otherwise why not.
/// Hoists crate C onto the spreader. Returns an error message on failure.
/obj/structure/container_crane/proc/hoist(obj/structure/closet/crate/C)
	if (held)
		return "The spreader already holds \the [held]."
	if (!freight_liftable(C) || get_dist(src, C) > CONTAINER_CRANE_REACH || C.z != z || storey_blocks(src, C))
		return "The crane cannot reach that."
	if (C.opened)
		return "Shut \the [C] first."
	if (!crane_powered())
		return "The crane has no power."
	C.forceMove(src)
	held = C
	working()
	return null

// Sets the load down on T; null on success, otherwise why not.
/// Sets the held container down on turf T. Returns an error message on failure.
/obj/structure/container_crane/proc/set_down(turf/T)
	if (!held)
		return "The spreader is empty."
	if (!T || get_dist(src, T) > CONTAINER_CRANE_REACH || T.z != z || T == get_turf(src))
		return "The crane cannot reach that."
	var/refusal = freight_set_down_refusal(T, src)
	if (refusal)
		return refusal
	if (!crane_powered())
		return "The crane has no power."
	held.forceMove(T)
	held = null
	working()
	return null

// Free tiles within reach, labelled by where they lie from the crane.
/// Returns the turfs within reach where the held container can be set down.
/obj/structure/container_crane/proc/set_down_choices()
	. = list()
	for (var/turf/T in range(CONTAINER_CRANE_REACH, src))
		if (T == get_turf(src) || freight_set_down_refusal(T, src))
			continue
		var/dx = T.x - x
		var/dy = T.y - y
		var/label = jointext(list(dy ? "[abs(dy)] [dy > 0 ? "north" : "south"]" : null, dx ? "[abs(dx)] [dx > 0 ? "east" : "west"]" : null) - null, ", ")
		.[label] = T

/obj/structure/container_crane/MouseDrop_T(atom/movable/dropping, mob/user)
	if (!isliving(user) || user.incapacitated() || !within_reach(src, user) || !istype(dropping, /obj/structure/closet/crate))
		return ..()
	var/refusal = hoist(dropping)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
	else
		user.visible_message("[user] hoists \the [held] on \the [src].", "You hoist \the [held].")

/obj/structure/container_crane/attack_hand(mob/user)
	if (!held)
		to_chat(user, "Drag a crate or container within four tiles onto the crane to hoist it.")
		return
	var/list/choices = set_down_choices()
	if (!length(choices))
		to_chat(user, SPAN_WARNING("There is nowhere within reach to set \the [held] down."))
		return
	var/pick = player_input(user, "Where should \the [held] go?", "[src]", null, "list", choices, TRUE)
	if (isnull(pick) || QDELETED(src) || !within_reach(src, user))
		return
	var/name_held = "[held]"
	var/refusal = set_down(choices[pick])
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
	else
		user.visible_message("[user] lowers \the [name_held] with \the [src].", "You set \the [name_held] down.")

#undef CONTAINER_CRANE_REACH
#undef CONTAINER_CRANE_POWER
