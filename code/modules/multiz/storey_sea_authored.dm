// ============================================================
// Authored sea depths and rock ceilings (crew submarine plan, wave 4)
// ------------------------------------------------------------
// The bottom of the sea is worked out from how far a tile lies from land
// (storey_sea_columns.dm). A mapper who wants a set trench, a ridge or a cave
// under the rock places a sea depth marker instead: a map helper that covers
// a box of tiles (width east, height north from the marker) and sets, for
// every tile in it,
//
// - seabed: the storey of the bottom (negative). 0 keeps the worked-out
//   bottom.
// - ceiling: the lowest storey of rock overhead (negative). The water starts
//   under it, so storeys from -1 down to the ceiling stay rock: a cave under
//   the rock or under land, reached from open water beside it. 0: open to the
//   surface.
// - salt: TRUE for the sea (its life and zones), FALSE for fresh water. Read
//   only when the box sets a seabed.
//
// A box can lie under land: with a seabed set, the tiles get a water column
// whatever the surface is. Later markers win where boxes overlap. Markers are
// read when the map loads and never saved; the answers are cached per tile
// like the worked-out bottom.
// ============================================================

// Boxes from the map's markers: list(x1, y1, x2, y2, z, seabed, ceiling, salt). Made when the first marker loads.
var/global/list/sea_authored_columns

// Runtime only: 0 not yet worked out, 1 no rock ceiling, otherwise the ceiling storey (negative).
/turf/var/tmp/sea_ceiling_cache = 0

/obj/effect/sea_depth_marker
	name = "sea depth marker"
	desc = "A mapping helper: sets the bottom and the rock overhead of the sea over a box of tiles."
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	anchored = TRUE
	invisibility = 101
	simulated = FALSE
	should_save = FALSE
	var/seabed = 0
	var/ceiling = 0
	var/salt = TRUE
	var/width = 1
	var/height = 1

/obj/effect/sea_depth_marker/New()
	..()
	var/turf/T = get_turf(src)
	if (T)
		sea_author_box(T.x, T.y, T.x + max(1, width) - 1, T.y + max(1, height) - 1, T.z, seabed, ceiling, salt)

/// Records an authored box of sea and forgets the worked-out answers of its tiles.
/proc/sea_author_box(x1, y1, x2, y2, z, seabed, ceiling, salt = TRUE)
	x1 = clamp(x1, 1, world.maxx)
	x2 = clamp(x2, 1, world.maxx)
	y1 = clamp(y1, 1, world.maxy)
	y2 = clamp(y2, 1, world.maxy)
	seabed = min(0, round(seabed))
	ceiling = min(0, round(ceiling))
	if (seabed && ceiling && ceiling <= seabed)
		ceiling = 0
	LAZYADD(sea_authored_columns, list(list(x1, y1, x2, y2, z, seabed, ceiling, salt ? TRUE : FALSE)))
	for (var/turf/T in block(locate(x1, y1, z), locate(x2, y2, z)))
		T.sea_seabed_cache = 0
		T.sea_ceiling_cache = 0

/// Returns the authored box covering T, the last one recorded, or null.
/proc/sea_authored_at(turf/T)
	if (!T || !length(sea_authored_columns))
		return null
	for (var/i = sea_authored_columns.len, i >= 1, i--)
		var/list/A = sea_authored_columns[i]
		if (A[5] == T.z && T.x >= A[1] && T.x <= A[3] && T.y >= A[2] && T.y <= A[4])
			return A
	return null

/// Returns the lowest storey of rock overhead the water under T, or 0 when it is open to the surface.
/proc/sea_ceiling_storey(turf/T)
	if (!T)
		return 0
	if (T.sea_ceiling_cache)
		return T.sea_ceiling_cache == 1 ? 0 : T.sea_ceiling_cache
	var/list/A = sea_authored_at(T)
	var/ceiling = A ? A[7] : 0
	T.sea_ceiling_cache = ceiling || 1
	return ceiling

/// Returns the storey of her highest deck above her main deck: 0 with none.
/datum/hull_ledger/proc/sea_highest_deck()
	. = 0
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/turf/T in B.cells())
		for (var/obj/structure/loft/P in T)
			if (P.loc == T && !QDELETED(P) && P.storey > . && !istype(P, /obj/structure/loft/sea_water))
				. = P.storey
