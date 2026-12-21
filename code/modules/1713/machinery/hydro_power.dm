// Hydroelectric dams. A line of concrete dam blocks across a flowing river
// holds back a head of water, and turbine blocks set in that line turn it into
// electricity for the cable grid. Every block is built like a waterwheel: from
// the bank (or from a block already standing) into the flowing water faced.
// The blocks carry a walkway, so people cross a dam on foot, but boats,
// swimmers' rafts and drifting things stop against it.
//
// Head: a turbine counts the blocks that join it along the dam line, up to
// HYDRO_DAM_REACH each side; each shut block adds a quarter to its output, up
// to double. An open spillway gate passes water instead of holding it. In a
// flood a dam with no open spillway trips its turbines to save the wall.

#define HYDRO_DAM_REACH 4
#define HYDRO_TURBINE_BASE 30
#define HYDRO_HEAD_PER_BLOCK 0.25
#define HYDRO_HEAD_MAX 2

// Types built from the bank into flowing water, like a waterwheel.
/// Returns TRUE when path is a structure built on a river, such as a waterwheel or turbine.
/proc/river_built_path(path)
	return ispath(path, /obj/structure/civ_generator/waterwheel) || ispath(path, /obj/structure/civ_generator/hydro_turbine) || ispath(path, /obj/structure/hydro_dam)

/// Returns TRUE when atom A is a dam or turbine that blocks the river.
/proc/hydro_dam_block(atom/A)
	return istype(A, /obj/structure/hydro_dam) || istype(A, /obj/structure/civ_generator/hydro_turbine)

// A dam block on this tile: it covers the water with its walkway.
/// Returns the hydro dam on turf T, or null.
/proc/hydro_dam_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/hydro_dam/D in storey_contents_at(T, 0))
		return D
	for (var/obj/structure/civ_generator/hydro_turbine/H in storey_contents_at(T, 0))
		return H
	return null

// The direction the dam line runs on this tile: across the current.
/// Returns the axis direction a dam across the river at turf T runs along, or 0 without a current.
/proc/hydro_dam_axis(turf/T)
	var/flow = river_current_direction(T)
	if (!flow)
		return 0
	return (flow & (NORTH|SOUTH)) ? EAST : NORTH

// Every dam block joined to the one at T along the dam line, T's own excluded.
/// Returns the list of turfs a dam at T would span across the river.
/proc/hydro_dam_line(turf/T)
	. = list()
	var/axis = hydro_dam_axis(T)
	if (!axis)
		return
	for (var/d in list(axis, turn(axis, 180)))
		var/turf/step_turf = T
		for (var/i in 1 to HYDRO_DAM_REACH)
			step_turf = get_step(step_turf, d)
			var/atom/block = hydro_dam_at(step_turf)
			if (!block)
				break
			. += block

// Dam pieces face the way the water flows through them.
/// Returns the icon direction for atom A from the river current at its turf.
/proc/hydro_flow_dir_icon(atom/movable/A)
	var/direction = isturf(A.loc) ? river_current_direction(A.loc) : 0
	if (direction & (NORTH|SOUTH))
		direction &= (NORTH|SOUTH)
	if (direction)
		A.set_dir(direction)

/obj/structure/hydro_dam
	name = "concrete dam block"
	desc = "A block of poured concrete set across the river, with a walkway along its crest. A line of them holds back the head of water a turbine needs."
	icon = 'icons/obj/hydro_power.dmi'
	icon_state = "dam_wall"
	anchored = TRUE
	density = TRUE
	var/base_state = "dam_wall"

/obj/structure/hydro_dam/New()
	..()
	update_icon()

/obj/structure/hydro_dam/update_icon()
	hydro_flow_dir_icon(src)
	icon_state = base_state

// People walk the crest; boats, rafts and drifting things stop against it.
/obj/structure/hydro_dam/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	if (ismob(mover))
		return TRUE
	if (istype(mover, /obj/item/projectile) || istype(mover, /obj/effect))
		return ..()
	return FALSE

/// Returns TRUE when this dam piece holds water back.
/obj/structure/hydro_dam/proc/holds_water()
	return TRUE

/obj/structure/hydro_dam/spillway
	name = "spillway gate"
	desc = "A sluice cut through the dam with a steel gate. Open it to let a flood pass; shut, it holds water like the rest of the wall."
	icon_state = "spillway_gate"
	base_state = "spillway_gate"
	var/open = FALSE

/obj/structure/hydro_dam/spillway/update_icon()
	hydro_flow_dir_icon(src)
	icon_state = open ? "spillway_gate_open" : "spillway_gate"

/obj/structure/hydro_dam/spillway/holds_water()
	return !open

/obj/structure/hydro_dam/spillway/attack_hand(mob/user)
	if (!user || !Adjacent(user))
		return
	user.visible_message("[user] starts to wind the [src] [open ? "down" : "up"].", "You start to wind the gate [open ? "down" : "up"].")
	if (!do_after(user, 30, src))
		return
	toggle_gate(user)

/// Opens or shuts the spillway gate, telling user. Returns TRUE when open.
/obj/structure/hydro_dam/spillway/proc/toggle_gate(mob/user)
	open = !open
	update_icon()
	if (user)
		to_chat(user, "The spillway gate is [open ? "open; the river pours through" : "shut"].")
	return open

/obj/structure/hydro_dam/spillway/examine(mob/user)
	..()
	to_chat(user, "The gate is [open ? "open" : "shut"].")

/obj/structure/civ_generator/hydro_turbine
	name = "hydroelectric turbine"
	desc = "A turbine and generator set in a concrete dam block. It needs flowing water, and gives more the longer the dam it stands in. Open a spillway in a flood or it trips."
	icon = 'icons/obj/hydro_power.dmi'
	icon_state = "hydro_turbine"
	min_age = 6

/obj/structure/civ_generator/hydro_turbine/New()
	..()
	update_icon()

/obj/structure/civ_generator/hydro_turbine/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	if (ismob(mover))
		return TRUE
	if (istype(mover, /obj/item/projectile) || istype(mover, /obj/effect))
		return ..()
	return FALSE

// Head of water from the shut blocks joined to this one along the dam line.
/// Returns the water head factor for the turbine from the dam line in front of it.
/obj/structure/civ_generator/hydro_turbine/proc/head_factor()
	if (!isturf(loc))
		return 1
	var/head = 1
	for (var/atom/block in hydro_dam_line(loc))
		if (istype(block, /obj/structure/hydro_dam))
			var/obj/structure/hydro_dam/D = block
			if (!D.holds_water())
				continue
		head += HYDRO_HEAD_PER_BLOCK
	return min(head, HYDRO_HEAD_MAX)

// In a flood every gate shut means the turbines trip to spare the wall.
/// Returns TRUE when the turbine has tripped off because the river flow is blocked.
/obj/structure/civ_generator/hydro_turbine/proc/tripped()
	if (!isturf(loc) || river_stage_at(loc) < 1)
		return FALSE
	for (var/obj/structure/hydro_dam/spillway/S in hydro_dam_line(loc))
		if (S.open)
			return FALSE
	return TRUE

/obj/structure/civ_generator/hydro_turbine/rated_output()
	if (!isturf(loc) || !river_current_direction(loc) || tripped())
		return 0
	return round(HYDRO_TURBINE_BASE * head_factor() * river_current_power_factor(loc), 0.1)

/obj/structure/civ_generator/hydro_turbine/examine(mob/user)
	..()
	if (!isturf(loc))
		return
	if (!river_current_direction(loc))
		to_chat(user, "The water here is still, so the turbine cannot turn.")
		return
	var/blocks = length(hydro_dam_line(loc))
	to_chat(user, blocks ? "It stands in a dam of [blocks + 1] blocks." : "It stands alone; dam blocks either side would give it more head.")
	if (tripped())
		to_chat(user, "The river is in flood and every spillway is shut: the turbine has tripped. Open a spillway gate.")

/obj/structure/civ_generator/hydro_turbine/update_icon()
	hydro_flow_dir_icon(src)
	icon_state = (enabled && output_power > 0) ? "hydro_turbine_on" : "hydro_turbine"

/obj/structure/civ_generator/hydro_turbine/settle_generation()
	..()
	update_icon()

/obj/structure/civ_generator/hydro_turbine/stop_generation()
	..()
	update_icon()

#undef HYDRO_DAM_REACH
#undef HYDRO_TURBINE_BASE
#undef HYDRO_HEAD_PER_BLOCK
#undef HYDRO_HEAD_MAX
