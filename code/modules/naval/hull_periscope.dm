// ============================================================
// A built submarine's periscope (phase 4 of the multi-storey submarine plan)
// ------------------------------------------------------------
// Built on her highest deck where it stands (nothing plated over it), it
// looks at the surface straight above her while she is dived. The picture is
// the squad camera's inset (squad_camera.dm), so it can be popped out into a
// window of its own like any other display; the arrow buttons train it ahead
// of her on each side, and back overhead. Stepping away, or her surfacing,
// lowers it.
//
// Every other station of hers (diving station, displays, tiller, pumps) is
// worked from whatever storey it is built on: it is a fitting of that storey
// (storey_fittings.dm), reached only from there.
// ============================================================

// Tiles ahead the periscope looks when trained to a side.
#define HULL_PERISCOPE_REACH 3

/obj/structure/hull_periscope
	name = "periscope"
	desc = "A steel periscope tube with its eyepiece and training handles. Built on a submarine's highest deck, it shows the surface over her while she is dived."
	icon = 'icons/obj/sub_fittings.dmi'
	icon_state = "periscope"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE

/// Returns the hull ledger of the craft this periscope is aboard, or null.
/obj/structure/hull_periscope/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft) ? L : null

/// Returns the storey this periscope stands on (0: her main deck).
/obj/structure/hull_periscope/proc/scope_storey()
	return storey_fitting || 0

/// Returns the surface turf the periscope sees, trained to look_dir (0: overhead), or null.
/obj/structure/hull_periscope/proc/scope_view(look_dir = 0)
	var/turf/T = get_turf(src)
	if (!T || !map || !map.sea_layer_surface_z)
		return null
	var/turf/up = locate(T.x, T.y, map.sea_layer_surface_z)
	if (!up || !look_dir)
		return up
	var/turf/far = up
	for (var/i = 1 to HULL_PERISCOPE_REACH)
		var/turf/N = get_step(far, look_dir)
		if (!N)
			break
		far = N
	return far

/// Returns why user cannot look through this periscope now, or null.
/obj/structure/hull_periscope/proc/scope_refusal(mob/living/human/user)
	var/datum/hull_ledger/L = ledger()
	if (!L)
		return "It serves no hull here. Build it on the deck of a commissioned submarine."
	if (user)
		if (user.stat != CONSCIOUS || !within_reach(user, src) || storey_of_own(user) != scope_storey())
			return "You are not at the eyepiece."
	if (storey_deck_piece(get_turf(src), scope_storey() + 1))
		return "There is a deck over it: build it on her highest deck."
	if (!L.dived)
		return "On the surface you can see well enough from her deck."
	if (!scope_view())
		return "There is nothing above her to see."
	return null

/obj/structure/hull_periscope/examine(mob/user)
	. = ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(user, SPAN_NOTICE("It serves no hull here. Build it on the deck of a commissioned submarine."))
		return
	if (storey_deck_piece(get_turf(src), scope_storey() + 1))
		to_chat(user, SPAN_WARNING("There is a deck over it, so it cannot be raised."))
	else
		to_chat(user, SPAN_NOTICE(L.dived ? "Use it to look at the surface over her." : "It is lowered while she is on the surface."))

/obj/structure/hull_periscope/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	if (H.squad_camera)
		if (istype(H.squad_camera, /datum/squad_camera/periscope))
			H.squad_camera.close("You lower the periscope.")
			return
		H.squad_camera.close()
	var/why = scope_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	if (!H.client)
		return
	new /datum/squad_camera/periscope(H, src)
	to_chat(H, SPAN_NOTICE("You put your eyes to the periscope. The arrows train it ahead on each side; step away or use it again to lower it."))

// The squad camera's picture and buttons, watching the surface over her.
/datum/squad_camera/periscope
	var/obj/structure/hull_periscope/scope = null
	// Where it is trained: 0 overhead, else a compass direction.
	var/look_dir = 0

/datum/squad_camera/periscope/New(mob/living/human/H, obj/structure/hull_periscope/P)
	scope = P
	..(H)
	if (scope && !QDELETED(scope))
		scope.icon_state = "periscope_up"

/datum/squad_camera/periscope/Destroy()
	if (scope && !QDELETED(scope))
		scope.icon_state = "periscope"
	scope = null
	return ..()

/datum/squad_camera/periscope/step_feed(turn = 1)
	var/list/turns = list(0, NORTH, EAST, SOUTH, WEST)
	var/at = turns.Find(look_dir) + (turn < 0 ? -1 : 1)
	if (at > turns.len)
		at = 1
	else if (at < 1)
		at = turns.len
	look_dir = turns[at]
	draw()
	return null

/datum/squad_camera/periscope/tick()
	if (QDELETED(src))
		return
	if (!viewer || QDELETED(viewer) || !viewer.squad_camera_connected())
		close()
		return
	if (!scope || QDELETED(scope) || scope.scope_refusal(viewer))
		close("The periscope is lowered.")
		return
	show()
	draw()

/datum/squad_camera/periscope/draw()
	var/turf/view = (scope && !QDELETED(scope)) ? scope.scope_view(look_dir) : null
	if (view)
		feed.overlays = squad_camera_picture(view)
		frame.icon_state = "frame"
	else
		feed.overlays = null
		frame.icon_state = "frame_static"
	var/label = "<span style='font-size:6pt;vertical-align:bottom'><span style='color:#d6e2d8'>PERISCOPE [look_dir ? uppertext(dir2text(look_dir)) : "OVERHEAD"]</span></span>"
	if (frame.maptext != label)
		frame.maptext = label

#undef HULL_PERISCOPE_REACH
