// ============================================================
// The wizard's den (Station Crew)
// ------------------------------------------------------------
// A small furnished room built from storey pieces over empty space at the
// map's edge, on a storey far above every deck. It exists only while a wizard
// is in it: built once somebody has accepted the role, taken down when they
// have left. Nobody aboard or outside can see it or get to it, no wall of it
// has a door, and it holds air like any other room (compartments.dm).
//
// The circle on its floor takes the wizard to a department of their choice.
// After eight minutes the den warns them, and after ten it puts them down in
// a room aboard by itself, so a wizard never sits out the shift in it.
// ============================================================

#define DEN_WIDE 11
#define DEN_TALL 9
#define DEN_POLL (10 SECONDS)
#define DEN_WARN_AT (8 MINUTES)
#define DEN_CLOSE_AT (10 MINUTES)

// ---------------------------------------------------------------- pieces

/obj/structure/loft/wizard_den
	name = "old floorboards"
	desc = "Worn boards, swept clean."
	icon = 'icons/turf/flooring/wood.dmi'
	icon_state = "woodalt"
	storey = STATION_WIZARD_DEN_STOREY
	hide_level = 43 // storey_hide_level(STATION_WIZARD_DEN_STOREY)
	invisibility = 43
	shows_walkers = FALSE
	flammable = FALSE
	should_save = FALSE
	label_text = "In the den"
	climb_text = "You step into the den."
	leave_text = "You leave the den."
	edge_text = "The den has no way out but the circle."
	reach_out_text = "You can't reach out of the den."
	reach_in_text = "You can't reach that."

/obj/structure/loft/wizard_den/rug
	name = "blue rug"
	desc = "A thick rug with a pattern of small stars."
	icon = 'icons/turf/flooring/carpet.dmi'
	icon_state = "sblucarpet"

/obj/structure/loft/wall/wizard_den
	name = "stone wall"
	desc = "Old stones, fitted close."
	icon_state = "b_cobbled_stone_wall"
	storey = STATION_WIZARD_DEN_STOREY
	hide_level = 43
	invisibility = 43
	wooden = FALSE
	shows_walkers = FALSE
	flammable = FALSE
	should_save = FALSE

// Nobody under it sees a trace of it, and no blast opens it.
/obj/structure/loft/wizard_den/loft_ghost_show()
	return

/obj/structure/loft/wall/wizard_den/loft_ghost_show()
	return

/obj/structure/loft/wizard_den/ex_act(severity)
	return

/obj/structure/loft/wall/wizard_den/ex_act(severity)
	return

/obj/structure/loft/wizard_den/drops_items_when_gone()
	return FALSE

// ---------------------------------------------------------------- furniture

/obj/structure/bookcase/wizard_den
	name = "crowded bookcase"
	desc = "Star charts, almanacs and a cookery book."
	icon_state = "book-5"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE

/obj/structure/bookcase/wizard_den/initialize()
	return

/obj/structure/bookcase/wizard_den/update_icon()
	return

/obj/structure/bookcase/wizard_den/attack_hand(mob/user)
	to_chat(user, SPAN_NOTICE("You look along the shelves but find nothing of use."))

// The way out: anywhere aboard the wizard names, without a word.
/obj/structure/wizard_circle
	name = "travelling circle"
	desc = "Two rings of silver set in the floor with a star between them. Touch it to go aboard the station."
	icon = 'icons/effects/wizard_magic.dmi'
	icon_state = "circle"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE

/obj/structure/wizard_circle/ex_act(severity)
	return

/obj/structure/wizard_circle/attack_hand(mob/living/human/user)
	if (!istype(user))
		return
	var/anywhere = "A room anywhere"
	var/place = player_input(user, "Where to? The den closes behind you.", name, null, "anything", list(anywhere) + station_wizard_places(), TRUE)
	if (place)
		send(user, place == anywhere ? null : place)

/// Sends user to a room of place (any place when null). Returns TRUE when they went.
/obj/structure/wizard_circle/proc/send(mob/living/human/user, place)
	if (QDELETED(src) || user.incapacitated() || !isturf(user.loc) || !within_reach(user, src))
		return FALSE
	var/list/landing = station_wizard_landing(place, user) // wizard_places.dm
	if (!landing)
		to_chat(user, SPAN_WARNING("No room there has air and space for you."))
		return FALSE
	return wizard_travel(user, landing[1], landing[2]) // wizard_spells.dm

// ---------------------------------------------------------------- the room

/datum/station_wizard_den
	// Every tile of the den, walls included, and where someone arrives.
	var/list/tiles = list()
	var/turf/centre = null
	var/tmp/opened_at = 0
	var/tmp/poll_timer = null
	var/tmp/warned = FALSE

/datum/station_wizard_den/persistence_runtime_var(key)
	return (key in list("opened_at", "poll_timer", "warned")) || ..()

/// The south-west corner of a block of empty space the den fits over, in a corner of the station's level, or null.
/proc/station_wizard_den_spot()
	var/z = station_event_z() // station_events.dm
	var/east = world.maxx - DEN_WIDE
	var/north = world.maxy - DEN_TALL
	for (var/list/corner in list(list(2, north), list(2, 2), list(east, north), list(east, 2)))
		var/turf/T = locate(corner[1], corner[2], z)
		if (T && station_wizard_den_clear(T))
			return T
	return null

/// TRUE when nothing but open space lies where the den would stand.
/proc/station_wizard_den_clear(turf/corner)
	var/turf/far = locate(corner.x + DEN_WIDE - 1, corner.y + DEN_TALL - 1, corner.z)
	if (!far)
		return FALSE
	for (var/turf/T in block(corner, far))
		if (!istype(T, /turf/floor/space) || (locate(/obj/structure) in T)) // any storey: a den of its own storey would be in the way too
			return FALSE
	return TRUE

/// Builds a den and returns it, or null when there is no room for one.
/proc/station_wizard_den_build()
	var/turf/corner = station_wizard_den_spot()
	if (!corner)
		return null
	var/datum/station_wizard_den/D = new
	D.build(corner)
	compartment_flush() // compartments.dm: its room is found now, full of air
	if (station_cell_safe(D.centre, STATION_WIZARD_DEN_STOREY))
		return D
	log_game("The wizard's den at ([corner.x],[corner.y],[corner.z]) holds no air, so it was taken down.")
	qdel(D)
	return null

/// Lays the den's walls, floor and furniture with corner as its south-west tile.
/datum/station_wizard_den/proc/build(turf/corner)
	for (var/dy in 0 to DEN_TALL - 1)
		for (var/dx in 0 to DEN_WIDE - 1)
			var/turf/T = locate(corner.x + dx, corner.y + dy, corner.z)
			tiles += T
			if (!dx || !dy || dx == DEN_WIDE - 1 || dy == DEN_TALL - 1)
				new /obj/structure/loft/wall/wizard_den(T)
			else if ((dx in 5 to 7) && (dy in 3 to 5))
				new /obj/structure/loft/wizard_den/rug(T)
			else
				new /obj/structure/loft/wizard_den(T)
	centre = locate(corner.x + 3, corner.y + 4, corner.z)
	put(/obj/structure/wizard_circle, corner, 6, 4)
	for (var/dx in 1 to 3)
		put(/obj/structure/bookcase/wizard_den, corner, dx, 7)
	var/obj/structure/mirror/glass = put(/obj/structure/mirror, corner, 7, 7)
	glass.pixel_y = 28 // hung on the wall
	put(/obj/structure/table/wood, corner, 1, 4)
	put(/obj/structure/table/wood, corner, 1, 3)
	var/obj/structure/bed/chair/wood/chair = put(/obj/structure/bed/chair/wood, corner, 2, 3)
	chair.set_dir(WEST)
	put(/obj/structure/bed/wood, corner, 9, 1)
	// Clothes to pass for crew in.
	var/obj/structure/closet/cabinet/wardrobe = put(/obj/structure/closet/cabinet, corner, 9, 7)
	new /obj/item/clothing/under/mechanic_outfit(wardrobe)
	new /obj/item/clothing/shoes/black(wardrobe)
	for (var/list/spot in list(list(5, 7), list(1, 1), list(9, 4)))
		var/obj/structure/light_fixture/floor_candelabrum/C = put(/obj/structure/light_fixture/floor_candelabrum, corner, spot[1], spot[2])
		for (var/i in 1 to C.candle_slots)
			new /obj/item/weapon/flame/candle(C)
		C.light_up()

/// Stands a piece of furniture of type path on the den's floor, dx and dy from corner. Returns it.
/datum/station_wizard_den/proc/put(path, turf/corner, dx, dy)
	var/obj/structure/S = new path(locate(corner.x + dx, corner.y + dy, corner.z))
	S.storey_fitting_put(STATION_WIZARD_DEN_STOREY)
	return S

/// Puts H in the den and starts its clock.
/datum/station_wizard_den/proc/welcome(mob/living/human/H)
	station_put(H, centre, STATION_WIZARD_DEN_STOREY)
	opened_at = world.time
	if (!poll_timer)
		poll_timer = addtimer(CALLBACK(src, PROC_REF(poll)), DEN_POLL, TIMER_STOPPABLE|TIMER_LOOP)

/// TRUE when A is in the den.
/datum/station_wizard_den/proc/holds(atom/movable/A)
	return (get_turf(A) in tiles) && storey_of(A) == STATION_WIZARD_DEN_STOREY

/// Everyone in the den, alive or dead, down to someone shut in the wardrobe.
/datum/station_wizard_den/proc/people()
	. = list()
	for (var/turf/T in tiles)
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (storey_of(A) != STATION_WIZARD_DEN_STOREY)
				continue
			if (isliving(A))
				. += A
			else if (istype(A, /obj/structure))
				for (var/mob/living/M in A)
					. += M

/// Every ten seconds: closes the den once it is empty, and hurries a wizard who stays too long.
/datum/station_wizard_den/proc/poll()
	var/list/inside = people()
	var/age = world.time - opened_at
	if (age >= DEN_CLOSE_AT)
		for (var/mob/living/M in inside)
			var/list/landing = station_wizard_landing(null, M)
			if (landing && station_put(M, landing[1], landing[2]))
				wizard_flash(landing[1], landing[2], "puff")
				to_chat(M, SPAN_WARNING("The den closes and leaves you aboard the station."))
		inside = people()
	else if (age >= DEN_WARN_AT && !warned)
		warned = TRUE
		for (var/mob/living/M in inside)
			to_chat(M, SPAN_WARNING("The walls of the den are fading. In two minutes it will put you down somewhere aboard."))
	if (!inside.len)
		qdel(src)

/datum/station_wizard_den/Destroy()
	if (poll_timer)
		deltimer(poll_timer)
		poll_timer = null
	for (var/datum/antagonist/wizard/W in antagonist_roles())
		if (W.den == src)
			W.den = null
	// What stands on the floor goes before the floor, so nothing falls into space.
	var/list/pieces = list()
	for (var/turf/T in tiles)
		for (var/obj/O in T) // any storey: the storey is checked below
			if (istype(O, /obj/structure/loft))
				if (storey_of(O) == STATION_WIZARD_DEN_STOREY)
					pieces += O
			else if (istype(O, /obj/effect/decal) || storey_of(O) == STATION_WIZARD_DEN_STOREY)
				for (var/obj/item/I in O)
					qdel(I)
				qdel(O)
	for (var/obj/structure/loft/L in pieces)
		qdel(L)
	tiles.Cut()
	centre = null
	return ..()

#undef DEN_WIDE
#undef DEN_TALL
#undef DEN_POLL
#undef DEN_WARN_AT
#undef DEN_CLOSE_AT
