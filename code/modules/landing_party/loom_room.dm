// ============================================================
// The Loom's rooms: printed floor, wall, window, hatch and roof
// ------------------------------------------------------------
// Pieces the Loom prints (loom.dm) are set down by hand (loom_pieces.dm) and
// become the things here. Floor and wall are turfs; a window, a hatch and a
// roof stand on or over a printed floor. A wall, window or hatch set on bare
// ground needs no floor first: a window or hatch brings its own.
//
// On a map with sealed rooms (compartments.dm) the open ground of a barren
// world is vacuum, and a printed floor with nothing over it counts as that
// ground. So a room holds air only when floor, walls and roof are all there.
// Corners are not needed: air does not pass between tiles that only touch
// at a corner.
//
// A crowbar or a wrench takes every piece up again, as the item it was.
// ============================================================

#define PRINTED_ICON 'icons/turf/printed.dmi' // tests/sprites/create_loom.py
#define PRINTED_BONE "#dcd4c0"
#define PRINTED_ROOF_REACH 3 // tiles a roof reaches from the wall that holds it
#define PRINTED_LOOSE_TIME 25
#define PRINTED_TURF_SAVED "density;icon_state;dir;name;pixel_x;pixel_y;id;ground_type;barren;sill"

// ---------------------------------------------------------------- what a piece can stand on

/// Returns TRUE when printed pieces can be set on turf T: natural ground, or a printed floor.
/proc/printed_ground(turf/T)
	return istype(T, /turf/floor/printed) || T?.barren_open_ground() || istype(T, /turf/floor/dirt)

/// Returns TRUE when a printed wall, window, broken window or hatch stands on turf T.
/proc/printed_side_at(turf/T)
	if (!T)
		return FALSE
	return istype(T, /turf/wall/printed) || storey_locate_at(/obj/structure/window/printed, T, 0) || storey_locate_at(/obj/structure/window_frame/printed, T, 0) || storey_locate_at(/obj/structure/simple_door/habitat_hatch/printed, T, 0)

/// Redraws the printed walls and windows on and beside turf T, so they join.
/proc/printed_join_around(turf/T)
	if (!T)
		return
	for (var/turf/N in list(T) + list(get_step(T, NORTH), get_step(T, SOUTH), get_step(T, EAST), get_step(T, WEST)))
		var/turf/wall/printed/W = N
		if (istype(W))
			W.check_relatives(TRUE, FALSE)
			continue
		for (var/obj/structure/S in storey_contents_at(N, 0))
			if (istype(S, /obj/structure/window/printed) || istype(S, /obj/structure/window_frame/printed))
				S.update_icon()
	free_views_tile_changed(T)

/// Has the printed roofs that what stood on turf T may have held looked at in a moment.
/proc/printed_support_lost(turf/T)
	if (!T)
		return
	for (var/obj/roof/printed/R in range(PRINTED_ROOF_REACH, T))
		R.collapse_check()

/// Returns the state suffix for a window on turf T: "h" in a wall that runs east and west, "v" in one that runs north and south.
/proc/printed_wall_run(turf/T)
	if (printed_side_at(get_step(T, EAST)) || printed_side_at(get_step(T, WEST)))
		return "h"
	return printed_side_at(get_step(T, NORTH)) || printed_side_at(get_step(T, SOUTH)) ? "v" : "h"

/// Puts printed floor or wall path on turf T and keeps in mind what ground is under it. sill: a window or hatch brings this floor. Returns the turf.
/proc/printed_turf_set(turf/T, path, sill = FALSE)
	var/ground = T.type
	var/barren = T.barren_open_ground()
	var/on_floor = FALSE
	var/turf/floor/printed/F = T
	if (istype(F))
		ground = F.ground_type
		barren = F.barren
		on_floor = !F.sill
	T = T.ChangeTurf(path, TRUE, FALSE)
	F = T
	var/turf/wall/printed/W = T
	if (istype(F))
		F.ground_type = ground
		F.barren = barren
		F.sill = sill
	else if (istype(W))
		W.ground_type = ground
		W.barren = barren
		W.sill = !on_floor
	compartment_barrier_changed(T, 0) // the ground in mind decides whether it is vacuum
	printed_join_around(T)
	return T

/// Takes the printed floor or wall off turf T. A wall set over a printed floor leaves the floor, anything else the ground. Returns the turf.
/proc/printed_turf_clear(turf/T)
	var/turf/wall/printed/W = T
	var/turf/floor/printed/F = T
	if (istype(W))
		if (!W.sill)
			var/ground = W.ground_type
			var/barren = W.barren
			T = T.ChangeTurf(/turf/floor/printed, TRUE, FALSE)
			F = T
			F.ground_type = ground
			F.barren = barren
		else
			T = T.ChangeTurf(W.ground_type, TRUE, FALSE)
	else if (istype(F))
		T = T.ChangeTurf(F.ground_type, TRUE, FALSE)
	compartment_barrier_changed(T, 0)
	printed_join_around(T)
	return T

// ---------------------------------------------------------------- taking pieces up

/// Returns TRUE when W takes printed pieces up: a crowbar or a wrench.
/proc/printed_loosening_tool(obj/item/W)
	return is_tool(W, TOOL_CROWBAR) || is_tool(W, TOOL_WRENCH)

/// Seals the overhead roof on an interior printed hatch between two printed floor tiles so opening it joins the rooms instead of venting to vacuum.
/proc/printed_seal_interior_hatch(turf/T)
	if (!istype(T, /turf/floor/printed) || (locate(/obj/roof) in T))
		return FALSE
	if (!storey_locate_at(/obj/structure/simple_door/habitat_hatch/printed, T, 0))
		return FALSE
	var/turf/n = get_step(T, NORTH)
	var/turf/s = get_step(T, SOUTH)
	var/turf/e = get_step(T, EAST)
	var/turf/w = get_step(T, WEST)
	var/interior = (istype(n, /turf/floor/printed) && istype(s, /turf/floor/printed)) || (istype(e, /turf/floor/printed) && istype(w, /turf/floor/printed))
	if (!interior)
		return FALSE
	var/obj/roof/printed/R = new(T)
	R.auto_sill = TRUE
	return TRUE

/// Checks cardinal neighbours of newly laid printed floor T and seals any printed hatch that now joins two printed rooms.
/proc/printed_seal_interior_hatches(turf/T)
	if (!T)
		return
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N)
			printed_seal_interior_hatch(N)

/// Has user work printed piece A loose with tool W. Returns TRUE when it is loose and is still what it was.
/proc/printed_work_loose(atom/A, obj/item/W, mob/user)
	var/kind = A.type
	user.visible_message(SPAN_NOTICE("[user] starts taking \the [A] up."), SPAN_NOTICE("You start taking \the [A] up..."))
	playsound(get_turf(A), 'sound/items/Crowbar.ogg', 50, TRUE)
	return do_after(user, work_delay(user, PRINTED_LOOSE_TIME, WORK_SHIFT, W), A) && !QDELETED(A) && A.type == kind && !QDELETED(W) && user.get_active_hand() == W

// ---------------------------------------------------------------- floor

/turf/floor/printed
	name = "printed floor"
	desc = "Panels printed from local grit, with a teal edge and a tile number written on by hand."
	icon = PRINTED_ICON
	icon_state = "floor"
	map_storage_saved_vars = PRINTED_TURF_SAVED
	/// What it was laid on, and what is there again when it is taken up.
	var/ground_type = /turf/floor/dirt/dust/regolith
	/// TRUE where the world outside has no air.
	var/barren = TRUE
	/// TRUE under a window or hatch that brought this floor with it.
	var/sill = FALSE

/// Returns TRUE when nothing closes this tile overhead: no roof, and no window or shut door filling it.
/turf/floor/printed/proc/open_above()
	if (locate(/obj/roof) in src) // any storey: a roof covers its whole tile
		return FALSE
	for (var/obj/structure/S in storey_contents_at(src, 0))
		if (!QDELETED(S) && compartment_seals(S))
			return FALSE
	return TRUE

/turf/floor/printed/compartment_needs_roof()
	return barren

// With nothing over it, it is as open as the ground around it: compartment_vacuum() asks this too.
/turf/floor/printed/barren_open_ground()
	return barren && open_above()

/turf/floor/printed/outside_air_breathable(mob/breather = null)
	var/storey = breather ? storey_of(breather) : 0
	if (core_hooks().env_sim_enabled(z))
		var/datum/env_zone/Z = env_zone_at(src, storey, TRUE)
		if (Z)
			return Z.pressure_kpa() >= ENV_PRESSURE_LOW_KPA && Z.o2_kpa() >= ENV_O2_MIN_KPA && Z.co2_kpa() < ENV_CO2_TOX_KPA && Z.toxic_kpa() < ENV_TOXIC_WARN_KPA
		return !barren
	var/room = compartment_breathable(storey)
	return isnull(room) ? !barren : room

/turf/floor/printed/outside_ambient_c(mob/breather = null)
	var/storey = breather ? storey_of(breather) : 0
	if (core_hooks().env_sim_enabled(z))
		var/datum/env_zone/Z = env_zone_at(src, storey, TRUE)
		if (Z)
			return Z.temp_k - 273.15
		return barren ? barren_ambient_c() : 20
	var/room = compartment_temperature_c(storey)
	return isnull(room) && barren ? barren_ambient_c() : room

// The area under a roof has a base turf of its own; this ground is known.
/turf/floor/printed/destroyed_turf_type()
	return ground_type

/turf/floor/printed/plant()
	return

/turf/floor/printed/side_colour()
	return PRINTED_BONE

/// Returns why the floor or the roof over it cannot be taken up, or null.
/turf/floor/printed/proc/lift_refusal()
	if (printed_side_at(src))
		return "Take up what stands on it first."
	if (!(locate(/obj/roof/printed) in src) && storey_locate_at(/obj/structure/life_support/air_unit, src, 0)) // any storey: a roof covers its whole tile
		return "Take up what stands on it first."
	return null

/// Takes up the roof over this floor, or the floor itself when it has none. Returns the piece it became.
/turf/floor/printed/proc/lift_piece()
	var/obj/roof/printed/R = locate() in src // any storey: a roof covers its whole tile
	if (R)
		return R.lift_piece()
	return new /obj/item/stack/printed/floor(printed_turf_clear(src), 1)

/turf/floor/printed/attackby(obj/item/W, mob/user)
	if (!printed_loosening_tool(W))
		return ..()
	var/why = lift_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/obj/roof/printed/R = locate() in src // any storey: a roof covers its whole tile
	if (R)
		if (printed_work_loose(R, W, user))
			R.lift_piece()
	else if (printed_work_loose(src, W, user) && !lift_refusal())
		lift_piece()
	return TRUE

// ---------------------------------------------------------------- wall

/turf/wall/printed
	name = "printed wall"
	desc = "A hollow wall printed from local grit, bone white over an ochre foot."
	icon = PRINTED_ICON
	icon_state = "wall0"
	map_storage_saved_vars = PRINTED_TURF_SAVED
	/// What it stands on, and what is there again when it is taken up.
	var/ground_type = /turf/floor/dirt/dust/regolith
	/// TRUE where the world outside has no air.
	var/barren = TRUE
	/// TRUE when it was set on the ground itself and leaves no floor behind.
	var/sill = TRUE

// It keeps its own name and picture, whatever material it takes hits as.
/turf/wall/printed/update_material()
	if (!material)
		return
	explosion_resistance = material.explosion_resistance
	check_relatives(TRUE, TRUE)

/turf/wall/printed/set_wall_state(new_state)
	overlays.Cut()
	damage_overlay = FALSE
	if (new_state)
		icon_state = new_state

/turf/wall/printed/check_relatives(update_self = FALSE, update_others = FALSE)
	var/joined = 0
	for (var/d in cardinal)
		var/turf/N = get_step(src, d)
		if (!printed_side_at(N))
			continue
		joined |= d
		var/turf/wall/printed/W = N
		if (update_others && istype(W))
			W.check_relatives(TRUE, FALSE)
	if (update_self)
		set_wall_state("wall[joined]")

/turf/wall/printed/destroyed_turf_type()
	return ground_type

/turf/wall/printed/side_colour()
	return PRINTED_BONE

/turf/wall/printed/tilt_texture()
	return "printed"

/turf/wall/printed/Del()
	printed_support_lost(src)
	return ..()

/// Takes the wall up. Returns the piece it became.
/turf/wall/printed/proc/lift_piece()
	return new /obj/item/stack/printed/wall(printed_turf_clear(src), 1)

/turf/wall/printed/attackby(obj/item/W, mob/user)
	if (!printed_loosening_tool(W) || user.a_intent == I_HARM)
		return ..()
	if (printed_work_loose(src, W, user))
		lift_piece()
	return TRUE

// ---------------------------------------------------------------- window

/obj/structure/window/printed
	name = "printed window wall"
	desc = "A wall panel with a thick pane fused into it. It holds air until it breaks."
	icon = 'icons/obj/printed_pieces.dmi'
	icon_state = "window_h"
	dir = SOUTHWEST // a full window: it fills its tile
	maxhealth = 40
	reinf = TRUE // it cracks where it stands and is never knocked loose
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/window/printed/New()
	..()
	printed_join_around(get_turf(src))

/obj/structure/window/printed/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	printed_join_around(T)
	printed_support_lost(T)

/obj/structure/window/printed/after_load()
	..()
	update_icon()

/obj/structure/window/printed/update_icon()
	overlays.Cut()
	icon_state = "window_[printed_wall_run(get_turf(src))]"

/obj/structure/window/printed/side_colour()
	return PRINTED_BONE

/obj/structure/window/printed/tilt_texture()
	return "printed"

/obj/structure/window/printed/shatter(display_message = TRUE)
	if (QDELETED(src))
		return
	var/turf/T = get_turf(src)
	playsound(T, "shatter", 70, TRUE)
	if (display_message)
		visible_message(SPAN_DANGER("The pane of \the [src] breaks!"))
	qdel(src)
	if (T)
		new /obj/structure/window_frame/printed(T)

/// Takes the window up, with the sill it brought. Returns the piece it became.
/obj/structure/window/printed/proc/lift_piece()
	var/turf/T = get_turf(src)
	qdel(src)
	printed_sill_clear(T)
	return new /obj/item/stack/printed/window(T, 1)

/obj/structure/window/printed/attackby(obj/item/W, mob/user)
	if (printed_loosening_tool(W) && user.a_intent != I_HARM)
		if (printed_work_loose(src, W, user))
			lift_piece()
		return TRUE
	if ((istype(W, /obj/item/stack/material/glass) || istype(W, /obj/item/stack/ore/glass)) && user.a_intent != I_HARM)
		if (health >= maxhealth)
			to_chat(user, SPAN_NOTICE("\The [src] needs no repair."))
			return TRUE
		var/obj/item/stack/S = W
		to_chat(user, SPAN_NOTICE("You start fusing cracks in \the [src]..."))
		if (do_after(user, 20, src) && !QDELETED(src) && !QDELETED(S) && user.get_active_hand() == S && S.use(1))
			health = maxhealth
			to_chat(user, SPAN_NOTICE("You fuse the cracks in \the [src]."))
		return TRUE
	if (!istype(W) || istype(W, /obj/item/weapon/grab) || (W.flags & NOBLUDGEON))
		return ..()
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	hit(W.force)
	return TRUE

/// Takes away the floor a window or hatch on turf T brought with it, along with any automatic doorway sill roof.
/proc/printed_sill_clear(turf/T)
	var/turf/floor/printed/F = T
	if (istype(F) && !printed_side_at(F))
		var/obj/roof/printed/R = locate() in F
		if (R && R.auto_sill)
			qdel(R)
		if (F.sill)
			printed_turf_clear(F)

/obj/structure/window_frame/printed
	name = "broken window wall"
	desc = "The frame of a printed window wall with its pane gone. A new window piece goes straight in."
	icon = 'icons/obj/printed_pieces.dmi'
	icon_state = "frame_h"
	health = 100
	flammable = FALSE
	stucco_window = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/window_frame/printed/New()
	..()
	printed_join_around(get_turf(src))

/obj/structure/window_frame/printed/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	printed_join_around(T)
	printed_support_lost(T)

/obj/structure/window_frame/printed/after_load()
	..()
	update_icon()

/obj/structure/window_frame/printed/update_icon()
	icon_state = "frame_[printed_wall_run(get_turf(src))]"

/obj/structure/window_frame/printed/side_colour()
	return PRINTED_BONE

/obj/structure/window_frame/printed/tilt_texture()
	return "printed"

/obj/structure/window_frame/printed/attackby(obj/item/W, mob/user)
	if (!printed_loosening_tool(W))
		return ..()
	if (printed_work_loose(src, W, user))
		var/turf/T = get_turf(src)
		qdel(src)
		printed_sill_clear(T)
		if (T)
			new /obj/item/stack/ore/glass(T, 2, FALSE)
	return TRUE

// ---------------------------------------------------------------- hatch

/obj/structure/simple_door/habitat_hatch/printed
	name = "printed hatch"
	desc = "A pressure hatch with a round port and a hand wheel. It swings shut by itself after a few seconds."
	icon = 'icons/obj/printed_pieces.dmi'
	icon_state = "hatch"
	basic_icon = "hatch"
	door_closer = "hydraulic"
	health = 400
	initial_health = 400

/obj/structure/simple_door/habitat_hatch/printed/New()
	..()
	printed_join_around(get_turf(src))

/obj/structure/simple_door/habitat_hatch/printed/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	printed_join_around(T)
	printed_support_lost(T)

/// Takes the hatch up, with the sill it brought. Returns the piece it became.
/obj/structure/simple_door/habitat_hatch/printed/proc/lift_piece()
	var/turf/T = get_turf(src)
	qdel(src)
	printed_sill_clear(T)
	return new /obj/item/stack/printed/hatch(T, 1)

/obj/structure/simple_door/habitat_hatch/printed/attackby(obj/item/W, mob/user)
	if (!printed_loosening_tool(W) || user.a_intent == I_HARM || locked)
		return ..()
	if (printed_work_loose(src, W, user) && !locked)
		lift_piece()
	return TRUE

// ---------------------------------------------------------------- roof

/obj/roof/printed
	name = "printed roof"
	desc = "Light roof panels printed from local grit, with teal seams. A wall within three tiles holds them up."
	icon_state = "roof"
	overlay_state = "printed"
	flammable = FALSE
	wood = FALSE
	/// TRUE when placed automatically over an interior printed doorway sill (drops no free panel when removed).
	var/auto_sill = FALSE

/obj/roof/printed/New()
	..()
	roof_overlay.icon = PRINTED_ICON
	free_views_tile_changed(get_turf(src))

/obj/roof/printed/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	free_views_tile_changed(T)

/obj/roof/printed/side_colour()
	return PRINTED_BONE

/obj/roof/printed/tilt_texture()
	return "printed_roof"

/obj/roof/printed/is_supported()
	return printed_roof_held(get_turf(src)) || ..()

/// Returns TRUE when a wall, or a printed window or hatch, stands close enough to turf T to hold a roof there.
/proc/printed_roof_held(turf/T)
	if (!T)
		return FALSE
	for (var/turf/N in range(PRINTED_ROOF_REACH, T))
		if (istype(N, /turf/wall))
			return TRUE
		for (var/obj/structure/S in storey_contents_at(N, 0))
			if (istype(S, /obj/structure/window/printed) || istype(S, /obj/structure/window_frame/printed) || istype(S, /obj/structure/simple_door/habitat_hatch/printed))
				return TRUE
	return FALSE

/// Takes the roof down. Returns the piece it became, or null for an automatic doorway sill roof.
/obj/roof/printed/proc/lift_piece()
	var/turf/T = get_turf(src)
	var/free_sill = auto_sill
	qdel(src)
	return free_sill ? null : new /obj/item/stack/printed/roof(T, 1)

/obj/roof/printed/attackby(obj/item/weapon/W, mob/user)
	if (!printed_loosening_tool(W) && !is_tool(W, TOOL_HAMMER))
		return ..()
	if (printed_work_loose(src, W, user))
		lift_piece()
	return TRUE

// ---------------------------------------------------------------- colony beacon

/obj/structure/colony_beacon
	name = "colony beacon"
	desc = "An orbital relay beacon. Cable it inside a sealed, breathable room and switch it on to register a permanent outpost."
	icon = 'icons/obj/computers.dmi'
	icon_state = "comm_monitor"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	powerneeded = 10
	var/active = FALSE
	/// Owning Sol Zero squad id ("alpha", "bravo", "charlie") or null when unclaimed.
	var/crew_id = null

/obj/structure/colony_beacon/after_load()
	..()
	if (active)
		set_light(3, 1, "#7be0ff")

/// Restores saved activation and crew ownership state cleanly after outpost load.
/obj/structure/colony_beacon/proc/restore_state(is_active, saved_crew_id = null)
	active = is_active ? TRUE : FALSE
	crew_id = istext(saved_crew_id) ? saved_crew_id : null
	set_light(active ? 3 : 0, 1, "#7be0ff")

/obj/structure/colony_beacon/Destroy()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/colony_beacon/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE(active ? "It is transmitting on the orbital relay." : (powersource ? "It is cabled and standing by." : "Cable it to a live power grid to switch it on.")))

/obj/structure/colony_beacon/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return TRUE
		connect_cable(user, W)
		return TRUE
	if (printed_loosening_tool(W) && user.a_intent != I_HARM)
		if (printed_work_loose(src, W, user))
			var/turf/T = get_turf(src)
			qdel(src)
			if (T)
				new /obj/item/printed_kit/colony_beacon(T)
		return TRUE
	return ..()

/obj/structure/colony_beacon/attack_hand(mob/user)
	if (!ishuman(user) || user.incapacitated() || !within_reach(user, src))
		return
	if (active)
		to_chat(user, SPAN_NOTICE("\The [src] is already transmitting on the orbital relay."))
		return
	var/turf/T = get_turf(src)
	var/sealed = FALSE
	if (T && core_hooks().env_sim_enabled(T.z))
		var/datum/env_zone/Z = env_zone_at(T, storey_of(src), TRUE)
		sealed = Z && Z.sealed && T.outside_air_breathable()
	else
		var/datum/compartment/R = compartment_of(src)
		sealed = R ? (!R.breaches && R.air().breathable()) : (T && T.outside_air_breathable())
	if (!sealed)
		to_chat(user, SPAN_WARNING("Seal and pressurize the room before activating \the [src]."))
		return
	if (!draw_cable_power())
		to_chat(user, SPAN_WARNING("Cable \the [src] to live power first."))
		return
	active = TRUE
	set_light(3, 1, "#7be0ff")
	playsound(loc, 'sound/machines/ping.ogg', 50, TRUE)
	visible_message(SPAN_NOTICE("\The [src] locks onto the orbital relay and begins transmitting."))
	var/obj/map_metadata/nomads/barren/landing_party/LP = map
	if (istype(LP))
		if (!crew_id)
			crew_id = LP.crew_id_for(user)
		LP.sol_zero_milestone("beacon", crew_id || user)

#undef PRINTED_ICON
#undef PRINTED_BONE
#undef PRINTED_ROOF_REACH
#undef PRINTED_LOOSE_TIME
#undef PRINTED_TURF_SAVED
