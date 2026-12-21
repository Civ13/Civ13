// Cellars: storeys dug below the ground of a tile, with no z-level.
//
// Dig cellar steps with a shovel: they go down from where you stand toward
// where you face, and the earth ahead is hollowed out a storey down. Down in a
// cellar, dig it out wider tile by tile, or dig more steps down to a deeper
// storey. How deep is limited only by how many storeys can be drawn apart
// (storey_hide_level), never by a cap here.
//
// Tunnels to the levels below keep to these rules:
// - a tunnel is dug only from the lowest storey of its tile (the cellar floor
//   when there is a cellar);
// - no cellar is dug on a tile with a tunnel through it, deeper or not: fill
//   the tunnel in first;
// - a tunnel dug up from below breaks out at the lowest storey of the tile, so
//   it opens into the cellar when there is one.

/obj/structure/loft
	// Dug into the earth: everything off this storey's own tiles is solid ground to the people on it.
	var/earth_bound = FALSE

// The storey a cellar makes on its tile.
/obj/structure/loft/cellar
	name = "cellar"
	desc = "A room dug out of the earth under the ground."
	icon = 'icons/turf/floors.dmi'
	icon_state = "dirt"
	color = "#9a8f84"
	storey = -1
	wooden = FALSE
	earth_bound = TRUE
	shows_walkers = FALSE
	step_volume = 20
	label_text = "In the cellar - take the steps to climb out"
	climb_text = "You go down the steps into the cellar."
	leave_text = "You climb the steps."
	edge_text = "Solid earth. Dig the cellar out wider with a shovel."
	reach_out_text = "You can't reach up there from the cellar."
	reach_in_text = "You can't reach down into the cellar."

/obj/structure/loft/cellar/New()
	..()
	hide_level = storey_hide_level(storey)
	invisibility = hide_level

// The room never sees the cellar, not even faintly.
/obj/structure/loft/cellar/loft_ghost_show()
	return

// Steps cut down into the earth: from the storey they start on, down one
// storey to the tile they face. Walk onto them the way they go down.
/obj/structure/loft_stairs/cellar
	name = "cellar steps"
	desc = "Steps cut down into the earth. Walk onto them the way they go down."
	icon_state = "rampbottom"
	storey = -1
	from_storey = 0
	no_floor_text = "They lead down into solid earth."
	not_disassemblable = TRUE

/// Returns the lowest storey on T: 0 its ground, or the deepest cellar or crawlspace under it.
/proc/storey_lowest_at(turf/T)
	. = 0
	if (!T)
		return
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P.storey < .)
			. = P.storey

/// Returns the tunnel opening down or up through T, or null.
/proc/storey_tunnel_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/multiz/M in T) // any storey: a tunnel entrance holds the whole tile
		// A shelter hatch on a land with no level below goes down to the cellar itself (civil_defence.dm).
		if (!M.shelter_on_storeys())
			return M
	return null

/// Returns why a cellar on storey cannot be dug out on T, or null.
/proc/storey_cellar_dig_refusal(turf/T, storey)
	if (!T || storey >= 0)
		return "There is nothing to dig there."
	// Under the earth lies rock: a pickaxe cuts steps into it (storey_rock.dm).
	if (rock_storey(storey))
		return "Solid rock lies under the earth here. Cut steps down into it with a pickaxe (use it in hand)."
	if (!storey_hide_level(storey))
		return "The cellar can't go any deeper here."
	if (below_deck_hull_at(T))
		return "You can't dig into a ship."
	var/turf/floor/F = T
	if (!istype(F) || F.density || !F.is_diggable || istype(F, /turf/floor/beach/water) || istype(F, /turf/floor/lava))
		return "The ground there can't be dug."
	if (storey_tunnel_at(T))
		return "A tunnel goes down there. Fill it in before digging a cellar through it."
	if (loft_at(T, storey))
		return "That is already dug out."
	return null

/// Returns why user cannot dig cellar steps where they stand, facing the way they face, or null.
/proc/storey_cellar_steps_refusal(mob/living/human/user)
	if (!istype(user) || !isturf(user.loc))
		return "You can't dig here."
	var/from = storey_of(user)
	if (from > 0)
		return "Dig cellar steps from the ground, not from up here."
	if (user.loft_floor && !user.loft_floor.earth_bound)
		return "You can't dig down from here."
	var/turf/here = user.loc
	var/turf/ahead = get_step(here, user.dir)
	if (!ahead || !(user.dir in cardinal))
		return "Face the way the steps should go down."
	var/turf/floor/F = here
	if (!istype(F) || !F.is_diggable || istype(F, /turf/floor/beach/water))
		return "The ground here can't be dug."
	if (storey_tunnel_at(here))
		return "A tunnel goes down here. Fill it in first."
	for (var/obj/structure/loft_stairs/S in here) // any storey: the storey is checked below
		if (S.from_storey == from || S.storey == from)
			return "There are already steps here."
	if (loft_at(ahead, from - 1))
		return storey_tunnel_at(ahead) ? "A tunnel goes down there. Fill it in first." : null
	return storey_cellar_dig_refusal(ahead, from - 1)

/// Returns why user, in a cellar, cannot dig it out to the tile they face, or null.
/proc/storey_cellar_widen_refusal(mob/living/human/user)
	if (!istype(user) || !user.loft_floor || !user.loft_floor.earth_bound)
		return "Dig cellar steps down first; then dig the cellar out wider from inside it."
	if (rock_storey(user.loft_floor.storey))
		// A cellar dug this deep before the rock was there gets its faces now.
		rock_faces_around(get_turf(user), user.loft_floor.storey)
		return "This is solid rock. Break the rock face with a pickaxe."
	if (!(user.dir in cardinal))
		return "Face the earth you want to dig out."
	return storey_cellar_dig_refusal(get_step(user, user.dir), user.loft_floor.storey)

/// Lays a cellar on storey on T. Returns it.
/proc/storey_cellar_lay(turf/T, storey)
	var/obj/structure/loft/cellar/C = new(T)
	C.storey = storey
	C.hide_level = storey_hide_level(storey)
	C.invisibility = C.hide_level
	shelter_hatch_floor_dug(T, storey) // civil_defence.dm: the ladder of a shelter hatch over it
	return C

/// Digs cellar steps down from where user stands, toward the way they face. Returns TRUE when dug.
/proc/storey_dig_cellar_steps(mob/living/human/user)
	var/why = storey_cellar_steps_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	var/turf/here = user.loc
	var/face = user.dir
	var/from = storey_of(user)
	user.visible_message(SPAN_NOTICE("[user] starts digging steps down into the earth."), SPAN_NOTICE("You start digging steps down into the earth."))
	if (!do_after(user, dug_underground_dig_time(user, 200), here) || user.loc != here || user.dir != face)
		return FALSE
	why = storey_cellar_steps_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	storey_cellar_steps_make(here, face, from)
	to_chat(user, SPAN_NOTICE("You finish the steps down. You heap the earth into dirt piles."))
	dug_underground_finish(user)
	return TRUE

/// Cuts cellar steps on here from storey from down toward face, hollowing out the storey under the tile ahead. Returns the steps.
/proc/storey_cellar_steps_make(turf/here, face, from)
	var/turf/ahead = get_step(here, face)
	if (!loft_at(ahead, from - 1))
		storey_cellar_lay(ahead, from - 1)
	var/obj/structure/loft_stairs/cellar/S = new(here)
	S.dir = face
	S.from_storey = from
	S.storey = from - 1
	// Steps from a cellar floor stand on it, out of sight of the ground.
	if (from < 0)
		S.storey_fitting_put(from)
	excavation_spoil(here, 2, from)
	return S

/// Digs the cellar user stands in out to the tile they face. Returns TRUE when dug.
/proc/storey_dig_cellar_wider(mob/living/human/user)
	var/why = storey_cellar_widen_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	var/turf/here = user.loc
	var/face = user.dir
	user.visible_message(SPAN_NOTICE("[user] starts digging."), SPAN_NOTICE("You start digging the cellar out."))
	if (!do_after(user, dug_underground_dig_time(user, 150), here) || user.loc != here || user.dir != face)
		return FALSE
	why = storey_cellar_widen_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	var/storey = user.loft_floor.storey
	storey_cellar_lay(get_step(here, face), storey)
	excavation_spoil(here, 2, storey)
	to_chat(user, SPAN_NOTICE("You dig the cellar out wider. You heap the earth into dirt piles."))
	dug_underground_finish(user)
	return TRUE

// Down in a cellar the tiles round it are solid earth, drawn as the ground
// they lie under. A click on one is not out of reach up on the ground: a
// shovel digs the cellar out to it, and anything else is told it is earth.
/// Answers user, down in the earth, clicking the solid earth or rock of tile A. Returns TRUE when it was such a click.
/proc/storey_earth_click(mob/living/human/user, atom/A)
	if (!istype(user) || !isturf(A) || !user.loft_floor || !user.loft_floor.earth_bound || !isturf(user.loc))
		return FALSE
	var/turf/T = A
	var/storey = user.loft_floor.storey
	if (loft_at(T, storey))
		return FALSE
	var/obj/item/W = user.get_active_hand()
	var/face = get_dir(user.loc, T)
	if (istype(W, /obj/item/weapon/material/shovel) && !rock_storey(storey) && get_dist(user, T) == 1 && (face in cardinal))
		user.set_dir(face)
		storey_dig_cellar_wider(user)
		return TRUE
	to_chat(user, SPAN_WARNING(user.loft_floor.edge_text))
	return TRUE

//////// Tunnels and cellars ////////

/// Returns why user may not dig a tunnel from where they stand on here, or null (dug_underground_tunnel).
/proc/storey_tunnel_refusal(mob/living/human/user, turf/here)
	var/lowest = storey_lowest_at(here)
	var/on = storey_of(user)
	if (on == lowest)
		return null
	if (lowest < 0)
		return "There is a cellar under you: dig the tunnel from the cellar floor."
	return "Dig the tunnel from the ground, not from up here."

/// Puts a tunnel mouth just dug on T at the lowest storey of T, so it opens into the cellar when there is one.
/proc/storey_tunnel_mouth_settle(obj/structure/multiz/M)
	if (!M || !isturf(M.loc))
		return
	var/lowest = storey_lowest_at(M.loc)
	if (lowest < 0)
		M.storey_fitting_put(lowest)

// Up or down a tunnel ladder: off the storey they climbed from, and onto the
// cellar a mouth opens into when they come up into one. Called from the
// ladder's attack_hand after the climb.
/// Puts H, who just climbed a ladder onto destination, on the storey the ladder there opens onto.
/proc/storey_ladder_arrived(mob/living/human/H, turf/destination)
	if (!istype(H) || !destination)
		return
	if (H.loft_floor && get_turf(H.loft_floor) != destination)
		H.loft_leave(null, "moved")
	if (H.loft_floor)
		return
	for (var/obj/structure/multiz/M in destination) // any storey: the storey is checked below
		if (M.storey_fitting >= 0)
			continue
		var/obj/structure/loft/L = loft_walkable(destination, H, M.storey_fitting) || loft_at(destination, M.storey_fitting)
		if (L)
			H.loft_board(L)
		return
